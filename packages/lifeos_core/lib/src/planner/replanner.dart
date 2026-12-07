import '../calendar/availability.dart';
import '../time/date_utils.dart';
import '../time/time_interval.dart';
import 'planner.dart';
import 'planner_models.dart';

enum BlockState { planejado, concluido, perdido, fixado }

/// Bloco já existente na agenda (gerado antes pelo planejador).
class ExistingBlock {
  const ExistingBlock({
    required this.id,
    required this.itemId,
    required this.title,
    required this.interval,
    this.state = BlockState.planejado,
  });

  final String id;
  final String itemId;
  final String title;
  final TimeInterval interval;
  final BlockState state;
}

class MovedBlock {
  const MovedBlock(this.from, this.to);
  final ExistingBlock from;
  final ProposedBlock to;
}

/// Proposta de reorganização. NADA é aplicado sem aprovação do usuário.
class ReplanProposal {
  const ReplanProposal({
    required this.unchanged,
    required this.moved,
    required this.added,
    required this.removed,
    required this.unplaced,
    required this.justification,
    required this.log,
  });

  final List<ExistingBlock> unchanged;
  final List<MovedBlock> moved;
  final List<ProposedBlock> added;
  final List<ExistingBlock> removed;
  final List<UnplacedItem> unplaced;
  final List<String> justification;
  final List<String> log;

  bool get hasChanges => moved.isNotEmpty || added.isNotEmpty || removed.isNotEmpty;
}

/// Reorganização mínima quando atividades não são realizadas:
/// 1. Mantém blocos concluídos, fixados, passados e futuros ainda válidos.
/// 2. Libera blocos futuros que agora conflitam com compromissos fixos
///    ou que ficaram após o prazo.
/// 3. Calcula o déficit de cada item (restante − já coberto por blocos
///    futuros mantidos) e planeja apenas o déficit.
/// 4. Pareia blocos liberados com novos blocos do mesmo item → "movidos".
class Replanner {
  const Replanner([this.prefs = const PlannerPreferences()]);

  final PlannerPreferences prefs;

  ReplanProposal replan({
    required List<PlanningItem> items,
    required List<ExistingBlock> existing,
    required Iterable<TimeInterval> fixedBusy,
    required WeeklyAvailability availability,
    required DateTime now,
    WeeklyAvailability? restPeriods,
  }) {
    final fixed = fixedBusy.toList();
    final itemsById = {for (final i in items) i.id: i};
    final kept = <ExistingBlock>[];
    final released = <ExistingBlock>[];
    final justification = <String>[];

    for (final b in existing) {
      final isFuture = b.interval.start.isAfter(now) ||
          b.interval.start.isAtSameMomentAs(now);
      if (b.state == BlockState.concluido ||
          b.state == BlockState.fixado ||
          b.state == BlockState.perdido ||
          !isFuture) {
        continue; // passado/registrado: não é tocado nem ocupa o futuro
      }
      final item = itemsById[b.itemId];
      final conflict = fixed.any((f) => f.overlaps(b.interval));
      final afterDeadline = item != null &&
          b.interval.end.isAfter(item.deadline
              .subtract(Duration(minutes: prefs.deadlineMarginMinutes)));
      if (item == null || item.remainingMinutes <= 0) {
        released.add(b);
        justification.add('"${b.title}" já não precisa de tempo: bloco removido.');
      } else if (conflict) {
        released.add(b);
        justification.add('"${b.title}" em ${_fmt(b.interval.start)} conflita '
            'com um compromisso fixo e precisa ser movido.');
      } else if (afterDeadline) {
        released.add(b);
        justification.add('"${b.title}" em ${_fmt(b.interval.start)} ficou '
            'depois do prazo.');
      } else {
        kept.add(b);
      }
    }

    // Blocos fixados no futuro também ocupam a agenda.
    final lockedFuture = existing.where((b) =>
        b.state == BlockState.fixado && b.interval.end.isAfter(now));

    final coveredByItem = <String, int>{};
    for (final b in [...kept, ...lockedFuture]) {
      coveredByItem[b.itemId] = (coveredByItem[b.itemId] ?? 0) + b.interval.minutes;
    }

    final deficitItems = <PlanningItem>[];
    for (final item in items) {
      final deficit = item.remainingMinutes - (coveredByItem[item.id] ?? 0);
      if (deficit > 0) {
        deficitItems.add(item.withRemaining(deficit));
        justification.add('"${item.title}": faltam $deficit min sem horário '
            'definido; serão redistribuídos.');
      }
    }

    final load = <DateTime, int>{};
    for (final b in [...kept, ...lockedFuture]) {
      final d = dateOnly(b.interval.start);
      load[d] = (load[d] ?? 0) + b.interval.minutes;
    }

    final proposal = Planner(prefs).plan(
      items: deficitItems,
      busy: [...fixed, for (final b in kept) b.interval, for (final b in lockedFuture) b.interval],
      availability: availability,
      now: now,
      restPeriods: restPeriods,
      existingLoadByDay: load,
    );

    final moved = <MovedBlock>[];
    final added = <ProposedBlock>[];
    final releasedQueue = [...released]..sort((a, b) => a.interval.compareTo(b.interval));
    for (final nb in proposal.blocks) {
      final idx = releasedQueue.indexWhere((r) => r.itemId == nb.itemId);
      if (idx >= 0) {
        moved.add(MovedBlock(releasedQueue.removeAt(idx), nb));
      } else {
        added.add(nb);
      }
    }

    return ReplanProposal(
      unchanged: kept..sort((a, b) => a.interval.compareTo(b.interval)),
      moved: moved,
      added: added,
      removed: releasedQueue,
      unplaced: proposal.unplaced,
      justification: justification,
      log: proposal.log,
    );
  }

  static String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} '
      '${LocalTime.of(d).format()}';
}
