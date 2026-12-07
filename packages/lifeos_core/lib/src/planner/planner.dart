import 'dart:math' as math;

import '../calendar/availability.dart';
import '../time/date_utils.dart';
import '../time/time_interval.dart';
import 'planner_models.dart';

/// Motor determinístico de planejamento (sem IA).
///
/// Algoritmo (guloso, reproduzível):
/// 1. Calcula os horários livres = disponibilidade − ocupado (com margem
///    [PlannerPreferences.bufferMinutes]) − períodos de descanso.
/// 2. Calcula para cada item uma pontuação de prioridade (0–100):
///    * 40 × carga relativa (minutos restantes ÷ minutos livres até o prazo,
///      limitada a 1,5);
///    * 20 × prioridade (baixa=0 … urgente=1);
///    * 15 × peso da avaliação (0–1);
///    * 10 × dificuldade (1=0 … 5=1);
///    * 15 × proximidade do prazo (1 ÷ (1 + dias restantes)).
/// 3. Ordena por pontuação (desc), prazo (asc) e id (asc) — desempate estável.
/// 4. Para cada item, divide o tempo em sessões (mín./máx. configuráveis) e
///    escolhe, para cada sessão, o horário livre de MENOR custo:
///    * carga já planejada no dia (equilíbrio) × 100;
///    * dias a partir de hoje × 3 (prefere começar cedo, sem acumular);
///    * redução da sessão por falta de espaço × 40;
///    * sessões do mesmo item no mesmo dia × 30 (distribui);
///    * +15 se for o próprio dia do prazo (evita deixar para a véspera).
///    Empate → horário mais cedo.
/// 5. Respeita limite diário, limite de sessões por dia por item e margens.
/// Cada decisão é registrada em [PlanProposal.log] e em
/// [ProposedBlock.reasons].
class Planner {
  const Planner([this.prefs = const PlannerPreferences()]);

  final PlannerPreferences prefs;

  double priorityScore(PlanningItem item,
      {required int freeMinutesBeforeDeadline, required DateTime now}) {
    final load = item.remainingMinutes / math.max(1, freeMinutesBeforeDeadline);
    final daysLeft = math.max(0, calendarDaysBetween(now, _limit(item)));
    final proximity = 1 / (1 + daysLeft);
    final score = 40 * math.min(load, 1.5) / 1.5 +
        20 * (item.priority.weight - 1) / 3 +
        15 * item.weight +
        10 * (item.difficulty - 1) / 4 +
        15 * proximity;
    return (score * 100).roundToDouble() / 100;
  }

  DateTime _limit(PlanningItem item) =>
      item.deadline.subtract(Duration(minutes: prefs.deadlineMarginMinutes));

  PlanProposal plan({
    required List<PlanningItem> items,
    required Iterable<TimeInterval> busy,
    required WeeklyAvailability availability,
    required DateTime now,
    WeeklyAvailability? restPeriods,
    Map<DateTime, int> existingLoadByDay = const {},
  }) {
    final g = prefs.slotGranularityMinutes;
    final from = ceilToMinutes(now, g);
    final log = <String>[];
    final unplaced = <UnplacedItem>[];
    final blocks = <ProposedBlock>[];
    final scores = <String, double>{};

    final candidates = <PlanningItem>[];
    for (final item in items) {
      if (item.remainingMinutes <= 0) continue;
      if (!_limit(item).isAfter(from)) {
        unplaced.add(UnplacedItem(
            itemId: item.id,
            title: item.title,
            missingMinutes: item.remainingMinutes,
            reason: 'O prazo já passou ou está dentro da margem de segurança.'));
        continue;
      }
      candidates.add(item);
    }
    if (candidates.isEmpty) {
      return PlanProposal(
          blocks: blocks, unplaced: unplaced, scores: scores, log: log);
    }

    final horizon =
        candidates.map(_limit).reduce((a, b) => a.isAfter(b) ? a : b);
    final smallestSession = candidates
        .map((i) => math.min(_minSession(i), i.remainingMinutes))
        .reduce((a, b) => math.min(a, b));

    var free = FreeTimeCalculator.freeSlots(
      availability: availability,
      busy: busy,
      from: from,
      to: horizon,
      bufferAroundBusy: Duration(minutes: prefs.bufferMinutes),
      minSlot: Duration(minutes: math.max(g, smallestSession)),
      restPeriods: restPeriods,
    );
    log.add('Horários livres encontrados: ${free.length} '
        '(${totalMinutes(free)} min) entre ${_fmt(from)} e ${_fmt(horizon)}.');

    for (final item in candidates) {
      scores[item.id] = priorityScore(item,
          freeMinutesBeforeDeadline: _freeBefore(free, item, from),
          now: now);
    }
    candidates.sort((a, b) {
      final c = scores[b.id]!.compareTo(scores[a.id]!);
      if (c != 0) return c;
      final d = a.deadline.compareTo(b.deadline);
      return d != 0 ? d : a.id.compareTo(b.id);
    });
    log.add('Ordem de atendimento: ${candidates.map((i) => '${i.title} '
        '(${scores[i.id]!.toStringAsFixed(1)})').join(', ')}.');

    final load = <DateTime, int>{
      for (final e in existingLoadByDay.entries) dateOnly(e.key): e.value
    };
    final sessionsPerDay = <String, Map<DateTime, int>>{};

    for (final item in candidates) {
      var remaining = _roundUp(item.remainingMinutes, g);
      final minS = math.min(_minSession(item), remaining);
      final maxS = math.max(_maxSession(item), minS);
      final start = item.earliestStart != null && item.earliestStart!.isAfter(from)
          ? item.earliestStart!
          : from;
      final limit = _limit(item);
      final perDay = sessionsPerDay.putIfAbsent(item.id, () => {});
      var placedForItem = 0;

      while (remaining > 0) {
        final desired = _nextSessionLength(remaining, minS, maxS);
        final minAcceptable = math.min(desired, minS);
        _Candidate? best;

        for (final slot in free) {
          final clipped = slot.intersection(TimeInterval(start, limit));
          if (clipped == null) continue;
          final s = ceilToMinutes(clipped.start, g);
          if (!s.isBefore(clipped.end)) continue;
          if (item.allowedWeekdays.isNotEmpty &&
              !item.allowedWeekdays.contains(s.weekday)) {
            continue;
          }
          final day = dateOnly(s);
          final dayLoad = load[day] ?? 0;
          final capacity = prefs.maxPlannedMinutesPerDay - dayLoad;
          final sameDay = perDay[day] ?? 0;
          if (sameDay >= item.maxSessionsPerDay) continue;
          final available = clipped.end.difference(s).inMinutes;
          var len = math.min(desired, math.min(available, capacity));
          len = (len ~/ g) * g;
          if (len < minAcceptable || len <= 0) continue;

          final daysFromNow = calendarDaysBetween(now, s);
          final cost = dayLoad / prefs.maxPlannedMinutesPerDay * 100 +
              daysFromNow * 3 +
              (desired - len) / desired * 40 +
              sameDay * 30 +
              (isSameDay(s, limit) ? 15 : 0);
          final cand = _Candidate(s, len, day, dayLoad, cost);
          if (best == null ||
              cand.cost < best.cost - 1e-9 ||
              ((cand.cost - best.cost).abs() <= 1e-9 &&
                  cand.start.isBefore(best.start))) {
            best = cand;
          }
        }

        if (best == null) {
          final freeLeft = _freeBefore(free, item, from);
          unplaced.add(UnplacedItem(
            itemId: item.id,
            title: item.title,
            missingMinutes: remaining,
            reason: freeLeft < remaining
                ? 'Tempo livre insuficiente antes do prazo '
                    '(faltam $remaining min, há $freeLeft min livres).'
                : 'Limite diário (${prefs.maxPlannedMinutesPerDay} min) ou de '
                    'sessões por dia atingido nos dias disponíveis.',
          ));
          log.add('"${item.title}": não foi possível posicionar $remaining min.');
          break;
        }

        final interval =
            TimeInterval(best.start, best.start.add(Duration(minutes: best.len)));
        final daysToDeadline = calendarDaysBetween(best.start, limit);
        final reasons = <String>[
          'Pontuação de prioridade ${scores[item.id]!.toStringAsFixed(1)} '
              '(prioridade ${item.priority.label.toLowerCase()}, '
              'dificuldade ${item.difficulty}/5).',
          daysToDeadline <= 0
              ? 'Último dia antes do prazo.'
              : 'Faltam $daysToDeadline dia(s) para o prazo.',
          'Dia escolhido tinha ${best.dayLoad} min planejados '
              '(limite ${prefs.maxPlannedMinutesPerDay} min): menor carga '
              'compatível.',
          if (best.len < desired)
            'Sessão reduzida para ${best.len} min por falta de espaço contínuo.',
          if (prefs.bufferMinutes > 0)
            'Mantém ${prefs.bufferMinutes} min de intervalo para outros '
                'compromissos.',
        ];
        blocks.add(ProposedBlock(
            itemId: item.id,
            title: item.title,
            area: item.area,
            interval: interval,
            reasons: reasons));
        log.add('"${item.title}": ${best.len} min em ${_fmt(interval.start)} '
            '(custo ${best.cost.toStringAsFixed(1)}).');

        load[best.day] = best.dayLoad + best.len;
        perDay[best.day] = (perDay[best.day] ?? 0) + 1;
        free = subtractAll(
                free, [interval.expand(Duration(minutes: prefs.bufferMinutes))])
            .where((i) => i.minutes >= g)
            .toList();
        remaining -= best.len;
        placedForItem += best.len;
      }
      if (placedForItem > 0) {
        log.add('"${item.title}": total posicionado $placedForItem min.');
      }
    }

    blocks.sort((a, b) => a.interval.compareTo(b.interval));
    return PlanProposal(
        blocks: blocks, unplaced: unplaced, scores: scores, log: log);
  }

  int _minSession(PlanningItem i) =>
      i.minSessionMinutes ?? prefs.defaultMinSessionMinutes;
  int _maxSession(PlanningItem i) =>
      i.maxSessionMinutes ?? prefs.defaultMaxSessionMinutes;

  int _freeBefore(List<TimeInterval> free, PlanningItem item, DateTime from) {
    final s = item.earliestStart != null && item.earliestStart!.isAfter(from)
        ? item.earliestStart!
        : from;
    final limit = _limit(item);
    if (!limit.isAfter(s)) return 0;
    final window = TimeInterval(s, limit);
    return free.fold(0, (sum, f) => sum + (f.intersection(window)?.minutes ?? 0));
  }

  static int _roundUp(int minutes, int step) => ((minutes + step - 1) ~/ step) * step;

  static int _nextSessionLength(int remaining, int minS, int maxS) {
    if (remaining <= maxS) return remaining;
    final rest = remaining - maxS;
    if (rest >= minS) return maxS;
    final alt = remaining - minS;
    return alt >= minS ? alt : maxS;
  }

  static String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} '
      '${LocalTime.of(d).format()}';
}

class _Candidate {
  _Candidate(this.start, this.len, this.day, this.dayLoad, this.cost);
  final DateTime start;
  final int len;
  final DateTime day;
  final int dayLoad;
  final double cost;
}
