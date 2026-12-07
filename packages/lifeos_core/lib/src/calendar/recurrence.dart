import '../time/date_utils.dart';

enum RecurrenceFrequency { daily, weekly, monthly, yearly }

/// Regra de recorrência (subconjunto prático da RFC 5545).
///
/// * Quinzenal = semanal com `interval: 2`.
/// * "Dias específicos da semana" = semanal com [weekdays].
/// * Mensal repete no mesmo dia do mês; meses sem esse dia são pulados
///   (ex.: dia 31 não ocorre em abril), como no padrão RFC 5545.
/// * Anual em 29/02 ocorre apenas em anos bissextos.
/// * [until] é inclusivo e comparado com a DATA de início da ocorrência.
/// * [count] conta ocorrências a partir do início da série.
class RecurrenceRule {
  const RecurrenceRule({
    required this.frequency,
    this.interval = 1,
    this.weekdays = const {},
    this.until,
    this.count,
  })  : assert(interval >= 1),
        assert(count == null || count >= 1);

  factory RecurrenceRule.daily({int interval = 1, DateTime? until, int? count}) =>
      RecurrenceRule(
          frequency: RecurrenceFrequency.daily,
          interval: interval,
          until: until,
          count: count);

  factory RecurrenceRule.weekly(
          {Set<int> weekdays = const {},
          int interval = 1,
          DateTime? until,
          int? count}) =>
      RecurrenceRule(
          frequency: RecurrenceFrequency.weekly,
          weekdays: weekdays,
          interval: interval,
          until: until,
          count: count);

  factory RecurrenceRule.biweekly(
          {Set<int> weekdays = const {}, DateTime? until, int? count}) =>
      RecurrenceRule.weekly(
          weekdays: weekdays, interval: 2, until: until, count: count);

  factory RecurrenceRule.monthly({int interval = 1, DateTime? until, int? count}) =>
      RecurrenceRule(
          frequency: RecurrenceFrequency.monthly,
          interval: interval,
          until: until,
          count: count);

  factory RecurrenceRule.yearly({int interval = 1, DateTime? until, int? count}) =>
      RecurrenceRule(
          frequency: RecurrenceFrequency.yearly,
          interval: interval,
          until: until,
          count: count);

  final RecurrenceFrequency frequency;
  final int interval;
  final Set<int> weekdays;
  final DateTime? until;
  final int? count;

  /// Limite de segurança contra laços infinitos em regras degeneradas.
  static const _maxIterations = 200000;

  RecurrenceRule copyWith({
    RecurrenceFrequency? frequency,
    int? interval,
    Set<int>? weekdays,
    DateTime? until,
    bool clearUntil = false,
    int? count,
    bool clearCount = false,
  }) =>
      RecurrenceRule(
        frequency: frequency ?? this.frequency,
        interval: interval ?? this.interval,
        weekdays: weekdays ?? this.weekdays,
        until: clearUntil ? null : (until ?? this.until),
        count: clearCount ? null : (count ?? this.count),
      );

  /// Gera os inícios das ocorrências em ordem crescente (lazy).
  Iterable<DateTime> occurrences(DateTime dtStart) sync* {
    var emitted = 0;
    final untilDate = until == null ? null : dateOnly(until!);

    bool stop(DateTime d) =>
        (count != null && emitted >= count!) ||
        (untilDate != null && dateOnly(d).isAfter(untilDate));

    switch (frequency) {
      case RecurrenceFrequency.daily:
        for (var i = 0; i < _maxIterations; i++) {
          final d = addDays(dtStart, i * interval);
          if (stop(d)) return;
          emitted++;
          yield d;
        }
      case RecurrenceFrequency.weekly:
        final days = (weekdays.isEmpty ? {dtStart.weekday} : weekdays).toList()
          ..sort();
        final weekStart = addDays(dateOnly(dtStart), -(dtStart.weekday - 1));
        for (var w = 0; w < _maxIterations; w++) {
          final base = addDays(weekStart, w * 7 * interval);
          for (final wd in days) {
            final day = addDays(base, wd - 1);
            final d = DateTime(day.year, day.month, day.day, dtStart.hour,
                dtStart.minute, dtStart.second);
            if (d.isBefore(dtStart)) continue;
            if (stop(d)) return;
            emitted++;
            yield d;
          }
        }
      case RecurrenceFrequency.monthly:
        for (var k = 0; k < _maxIterations; k++) {
          final monthIndex = dtStart.month - 1 + k * interval;
          final y = dtStart.year + monthIndex ~/ 12;
          final m = monthIndex % 12 + 1;
          if (dtStart.day > daysInMonth(y, m)) {
            // Mês sem o dia: pula, mas respeita o limite "until".
            if (untilDate != null && DateTime(y, m).isAfter(untilDate)) return;
            continue;
          }
          final d = DateTime(
              y, m, dtStart.day, dtStart.hour, dtStart.minute, dtStart.second);
          if (stop(d)) return;
          emitted++;
          yield d;
        }
      case RecurrenceFrequency.yearly:
        for (var k = 0; k < _maxIterations; k++) {
          final y = dtStart.year + k * interval;
          if (dtStart.month == 2 && dtStart.day == 29 && !isLeapYear(y)) {
            if (untilDate != null && DateTime(y).isAfter(untilDate)) return;
            continue;
          }
          final d = DateTime(y, dtStart.month, dtStart.day, dtStart.hour,
              dtStart.minute, dtStart.second);
          if (stop(d)) return;
          emitted++;
          yield d;
        }
    }
  }

  /// Inícios das ocorrências cuja janela `[início, início+duração)`
  /// intersecta `[from, to)`.
  List<DateTime> occurrencesOverlapping(
      DateTime dtStart, Duration duration, DateTime from, DateTime to) {
    final result = <DateTime>[];
    for (final s in occurrences(dtStart)) {
      if (!s.isBefore(to)) break;
      if (s.add(duration).isAfter(from)) result.add(s);
    }
    return result;
  }

  /// Verifica se [candidate] é um início válido de ocorrência.
  bool isOccurrence(DateTime dtStart, DateTime candidate) {
    for (final s in occurrences(dtStart)) {
      if (s == candidate) return true;
      if (s.isAfter(candidate)) return false;
    }
    return false;
  }

  /// Regra truncada para terminar ANTES de [splitAt] ("editar esta e as
  /// seguintes": a série original passa a terminar na véspera).
  /// Devolve `null` se não sobrar nenhuma ocorrência antes de [splitAt].
  RecurrenceRule? truncatedBefore(DateTime dtStart, DateTime splitAt) {
    var before = 0;
    DateTime? lastBefore;
    for (final s in occurrences(dtStart)) {
      if (!s.isBefore(splitAt)) break;
      before++;
      lastBefore = s;
    }
    if (before == 0 || lastBefore == null) return null;
    return copyWith(until: dateOnly(lastBefore), clearCount: true);
  }

  /// Regra para a nova série que começa em [splitAt]. Se a regra original
  /// usava [count], a nova série recebe apenas as ocorrências restantes.
  RecurrenceRule remainderFrom(DateTime dtStart, DateTime splitAt) {
    if (count == null) return this;
    var before = 0;
    for (final s in occurrences(dtStart)) {
      if (!s.isBefore(splitAt)) break;
      before++;
    }
    final remaining = count! - before;
    return copyWith(count: remaining < 1 ? 1 : remaining);
  }

  Map<String, Object?> toJson() => {
        'freq': frequency.name,
        'interval': interval,
        if (weekdays.isNotEmpty) 'weekdays': (weekdays.toList()..sort()),
        if (until != null) 'until': dateOnly(until!).toIso8601String(),
        if (count != null) 'count': count,
      };

  factory RecurrenceRule.fromJson(Map<String, Object?> json) => RecurrenceRule(
        frequency: RecurrenceFrequency.values.byName(json['freq']! as String),
        interval: (json['interval'] as num?)?.toInt() ?? 1,
        weekdays: ((json['weekdays'] as List<Object?>?) ?? const [])
            .map((e) => (e! as num).toInt())
            .toSet(),
        until: json['until'] == null
            ? null
            : DateTime.parse(json['until']! as String),
        count: (json['count'] as num?)?.toInt(),
      );

  /// Descrição legível em português.
  String describe() {
    final buffer = StringBuffer();
    switch (frequency) {
      case RecurrenceFrequency.daily:
        buffer.write(interval == 1 ? 'Todos os dias' : 'A cada $interval dias');
      case RecurrenceFrequency.weekly:
        final days = (weekdays.toList()..sort())
            .map((d) => weekdayShortPt[d]!)
            .join(', ');
        if (interval == 1) {
          buffer.write('Semanal');
        } else if (interval == 2) {
          buffer.write('Quinzenal');
        } else {
          buffer.write('A cada $interval semanas');
        }
        if (days.isNotEmpty) buffer.write(' ($days)');
      case RecurrenceFrequency.monthly:
        buffer.write(interval == 1 ? 'Mensal' : 'A cada $interval meses');
      case RecurrenceFrequency.yearly:
        buffer.write(interval == 1 ? 'Anual' : 'A cada $interval anos');
    }
    if (until != null) {
      final u = until!;
      buffer.write(', até ${u.day.toString().padLeft(2, '0')}/'
          '${u.month.toString().padLeft(2, '0')}/${u.year}');
    }
    if (count != null) buffer.write(', $count vez(es)');
    return buffer.toString();
  }

  @override
  bool operator ==(Object other) =>
      other is RecurrenceRule &&
      other.frequency == frequency &&
      other.interval == interval &&
      other.until == until &&
      other.count == count &&
      other.weekdays.length == weekdays.length &&
      other.weekdays.containsAll(weekdays);

  @override
  int get hashCode => Object.hash(frequency, interval, until, count,
      Object.hashAllUnordered(weekdays));
}
