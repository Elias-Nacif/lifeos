import '../time/date_utils.dart';

enum PunchType {
  entrada('Entrada'),
  saidaIntervalo('Saída para intervalo'),
  retornoIntervalo('Retorno do intervalo'),
  saida('Saída final');

  const PunchType(this.label);
  final String label;

  bool get startsWork => this == entrada || this == retornoIntervalo;
}

class Punch {
  const Punch({required this.id, required this.at, required this.type});
  final String id;
  final DateTime at;
  final PunchType type;
}

class DayWork {
  const DayWork({
    required this.date,
    required this.workedMinutes,
    required this.breakMinutes,
    required this.firstIn,
    required this.lastOut,
    required this.issues,
    required this.openSince,
  });

  final DateTime date;
  final int workedMinutes;
  final int breakMinutes;
  final DateTime? firstIn;
  final DateTime? lastOut;
  final List<String> issues;

  /// Se o expediente está aberto (sem saída), o início do trecho aberto.
  final DateTime? openSince;
}

class TimeClock {
  const TimeClock._();

  /// Calcula a jornada de um dia a partir das batidas.
  /// [now] permite contar o trecho em aberto até agora (para o painel).
  static DayWork computeDay(DateTime date, List<Punch> punches,
      {DateTime? now}) {
    final sorted = [...punches]..sort((a, b) => a.at.compareTo(b.at));
    var worked = 0, breaks = 0;
    DateTime? openAt, breakAt, firstIn, lastOut;
    final issues = <String>[];

    for (final p in sorted) {
      if (p.type.startsWork) {
        if (openAt != null) {
          issues.add('${p.type.label} às ${LocalTime.of(p.at)} sem saída '
              'anterior.');
        } else {
          final pendingBreak = breakAt;
          if (p.type == PunchType.retornoIntervalo) {
            if (pendingBreak != null) {
              breaks += p.at.difference(pendingBreak).inMinutes;
            } else {
              issues.add('Retorno às ${LocalTime.of(p.at)} sem saída para '
                  'intervalo.');
            }
          }
          breakAt = null;
          openAt = p.at;
          firstIn ??= p.at;
        }
      } else {
        final start = openAt;
        if (start == null) {
          issues.add('${p.type.label} às ${LocalTime.of(p.at)} sem entrada '
              'anterior.');
        } else {
          worked += p.at.difference(start).inMinutes;
          openAt = null;
          lastOut = p.at;
          if (p.type == PunchType.saidaIntervalo) breakAt = p.at;
        }
      }
    }
    DateTime? openSince;
    final stillOpen = openAt;
    if (stillOpen != null) {
      openSince = stillOpen;
      if (now != null && isSameDay(now, date) && now.isAfter(stillOpen)) {
        worked += now.difference(stillOpen).inMinutes;
      } else {
        issues.add('Expediente sem registro de saída.');
      }
    }
    return DayWork(
      date: dateOnly(date),
      workedMinutes: worked,
      breakMinutes: breaks,
      firstIn: firstIn,
      lastOut: lastOut,
      issues: issues,
      openSince: openSince,
    );
  }

  /// Próxima batida esperada, para destacar o botão correto no painel.
  static PunchType nextExpected(List<Punch> todayPunches) {
    if (todayPunches.isEmpty) return PunchType.entrada;
    final last = ([...todayPunches]..sort((a, b) => a.at.compareTo(b.at))).last;
    return switch (last.type) {
      PunchType.entrada => PunchType.saidaIntervalo,
      PunchType.saidaIntervalo => PunchType.retornoIntervalo,
      PunchType.retornoIntervalo => PunchType.saida,
      PunchType.saida => PunchType.entrada,
    };
  }
}

/// Contrato de trabalho/estágio. Contratos nunca são editados para trás:
/// um novo contrato começa numa data e o anterior termina na véspera.
class WorkContract {
  const WorkContract({
    required this.id,
    required this.name,
    required this.type,
    required this.startDate,
    this.endDate,
    required this.weeklyMinutes,
    required this.dailyExpectedMinutes,
  });

  final String id;
  final String name;
  final String type;
  final DateTime startDate;
  final DateTime? endDate;
  final int weeklyMinutes;

  /// Minutos previstos por dia da semana (1=segunda … 7=domingo).
  final Map<int, int> dailyExpectedMinutes;

  bool isActiveOn(DateTime date) {
    final d = dateOnly(date);
    return !d.isBefore(dateOnly(startDate)) &&
        (endDate == null || !d.isAfter(dateOnly(endDate!)));
  }
}

enum WorkExceptionKind {
  ferias('Férias', zeroesExpected: true),
  feriado('Feriado', zeroesExpected: true),
  folga('Folga', zeroesExpected: true),
  atestado('Atestado', zeroesExpected: true),
  ausencia('Ausência', zeroesExpected: false),
  remoto('Trabalho remoto', zeroesExpected: false),
  excepcional('Horário excepcional', zeroesExpected: false);

  const WorkExceptionKind(this.label, {required this.zeroesExpected});
  final String label;
  final bool zeroesExpected;
}

class WorkException {
  const WorkException({
    required this.date,
    required this.kind,
    this.expectedMinutesOverride,
  });
  final DateTime date;
  final WorkExceptionKind kind;
  final int? expectedMinutesOverride;
}

class LedgerDay {
  const LedgerDay(this.date, this.contractId, this.expected, this.work, this.exception);
  final DateTime date;
  final String? contractId;
  final int expected;
  final DayWork work;
  final WorkException? exception;
  int get balance => work.workedMinutes - expected;
}

class WorkLedgerSummary {
  const WorkLedgerSummary({
    required this.days,
    required this.expectedMinutes,
    required this.workedMinutes,
    required this.overtimeMinutes,
    required this.missingMinutes,
    required this.averageDailyMinutes,
    required this.averageEntry,
    required this.averageExit,
  });

  final List<LedgerDay> days;
  final int expectedMinutes;
  final int workedMinutes;
  final int overtimeMinutes;
  final int missingMinutes;
  int get balanceMinutes => workedMinutes - expectedMinutes;
  final double averageDailyMinutes;
  final LocalTime? averageEntry;
  final LocalTime? averageExit;
}

class WorkLedger {
  const WorkLedger._();

  /// Contrato vigente na data (o de início mais recente, se houver sobreposição).
  static WorkContract? contractOn(List<WorkContract> contracts, DateTime date) {
    WorkContract? best;
    for (final c in contracts) {
      if (!c.isActiveOn(date)) continue;
      if (best == null || c.startDate.isAfter(best.startDate)) best = c;
    }
    return best;
  }

  static int expectedOn(List<WorkContract> contracts, DateTime date,
      WorkException? exception) {
    final c = contractOn(contracts, date);
    final base = c?.dailyExpectedMinutes[date.weekday] ?? 0;
    if (exception == null) return base;
    if (exception.expectedMinutesOverride != null) {
      return exception.expectedMinutesOverride!;
    }
    return exception.kind.zeroesExpected ? 0 : base;
  }

  /// Resumo do período `[from, to]` (datas inclusivas).
  static WorkLedgerSummary summarize({
    required List<WorkContract> contracts,
    required List<Punch> punches,
    required List<WorkException> exceptions,
    required DateTime from,
    required DateTime to,
    DateTime? now,
  }) {
    final byDay = <DateTime, List<Punch>>{};
    for (final p in punches) {
      byDay.putIfAbsent(dateOnly(p.at), () => []).add(p);
    }
    final exByDay = {for (final e in exceptions) dateOnly(e.date): e};
    final days = <LedgerDay>[];
    var expected = 0, worked = 0, over = 0, missing = 0, daysWorked = 0;
    var entrySum = 0, entryN = 0, exitSum = 0, exitN = 0;

    for (var d = dateOnly(from); !d.isAfter(dateOnly(to)); d = addDays(d, 1)) {
      final ex = exByDay[d];
      final exp = expectedOn(contracts, d, ex);
      final work = TimeClock.computeDay(d, byDay[d] ?? const [], now: now);
      days.add(LedgerDay(d, contractOn(contracts, d)?.id, exp, work, ex));
      expected += exp;
      worked += work.workedMinutes;
      final diff = work.workedMinutes - exp;
      if (diff > 0) over += diff;
      if (diff < 0) missing += -diff;
      if (work.workedMinutes > 0) daysWorked++;
      if (work.firstIn != null) {
        entrySum += LocalTime.of(work.firstIn!).minutesOfDay;
        entryN++;
      }
      if (work.lastOut != null) {
        exitSum += LocalTime.of(work.lastOut!).minutesOfDay;
        exitN++;
      }
    }

    return WorkLedgerSummary(
      days: days,
      expectedMinutes: expected,
      workedMinutes: worked,
      overtimeMinutes: over,
      missingMinutes: missing,
      averageDailyMinutes: daysWorked == 0 ? 0 : worked / daysWorked,
      averageEntry:
          entryN == 0 ? null : LocalTime.fromMinutes((entrySum / entryN).round()),
      averageExit:
          exitN == 0 ? null : LocalTime.fromMinutes((exitSum / exitN).round()),
    );
  }
}
