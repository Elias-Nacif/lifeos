import '../time/date_utils.dart';
import '../time/time_interval.dart';

/// Janela diária de disponibilidade (ex.: 07:00–12:00).
class DailyWindow {
  const DailyWindow(this.start, this.end);

  final LocalTime start;
  final LocalTime end;

  TimeInterval? on(DateTime date) {
    if (!(start < end)) return null;
    final s = start.on(date);
    final e = end.hour == 24 ? addDays(dateOnly(date), 1) : end.on(date);
    return TimeInterval(s, e);
  }

  Map<String, Object?> toJson() => {'start': start.format(), 'end': end.format()};

  factory DailyWindow.fromJson(Map<String, Object?> json) => DailyWindow(
      LocalTime.parse(json['start']! as String),
      LocalTime.parse(json['end']! as String));
}

/// Disponibilidade semanal configurada pelo usuário (por dia da semana).
class WeeklyAvailability {
  const WeeklyAvailability(this.byWeekday);

  /// Mesma janela em todos os dias da semana.
  factory WeeklyAvailability.uniform(LocalTime start, LocalTime end,
          {Set<int> weekdays = const {1, 2, 3, 4, 5, 6, 7}}) =>
      WeeklyAvailability({
        for (final d in weekdays) d: [DailyWindow(start, end)]
      });

  /// Padrão razoável: 07:00–22:00 todos os dias.
  static final defaults =
      WeeklyAvailability.uniform(const LocalTime(7), const LocalTime(22));

  final Map<int, List<DailyWindow>> byWeekday;

  /// Intervalos de disponibilidade entre [from] e [to], cortados à janela.
  List<TimeInterval> windowsBetween(DateTime from, DateTime to) {
    final result = <TimeInterval>[];
    final range = TimeInterval(from, to);
    for (var day = dateOnly(from); day.isBefore(to); day = addDays(day, 1)) {
      for (final w in byWeekday[day.weekday] ?? const <DailyWindow>[]) {
        final iv = w.on(day)?.intersection(range);
        if (iv != null) result.add(iv);
      }
    }
    result.sort();
    return result;
  }

  int weeklyMinutes() => byWeekday.values
      .expand((l) => l)
      .fold(0, (s, w) => s + (w.end.minutesOfDay - w.start.minutesOfDay));

  Map<String, Object?> toJson() => {
        for (final e in byWeekday.entries)
          '${e.key}': [for (final w in e.value) w.toJson()]
      };

  factory WeeklyAvailability.fromJson(Map<String, Object?> json) =>
      WeeklyAvailability({
        for (final e in json.entries)
          int.parse(e.key): [
            for (final w in (e.value! as List<Object?>))
              DailyWindow.fromJson(w! as Map<String, Object?>)
          ]
      });
}

/// Calcula horários livres (disponibilidade − ocupado − margens).
class FreeTimeCalculator {
  const FreeTimeCalculator._();

  static List<TimeInterval> freeSlots({
    required WeeklyAvailability availability,
    required Iterable<TimeInterval> busy,
    required DateTime from,
    required DateTime to,
    Duration bufferAroundBusy = Duration.zero,
    Duration minSlot = const Duration(minutes: 15),
    WeeklyAvailability? restPeriods,
  }) {
    if (!to.isAfter(from)) return const [];
    final windows = availability.windowsBetween(from, to);
    final blocked = <TimeInterval>[
      for (final b in busy) b.expand(bufferAroundBusy),
      if (restPeriods != null) ...restPeriods.windowsBetween(from, to),
    ];
    return subtractAll(windows, blocked)
        .where((i) => i.duration >= minSlot)
        .toList();
  }
}
