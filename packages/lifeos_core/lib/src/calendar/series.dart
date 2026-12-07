import '../time/time_interval.dart';
import 'recurrence.dart';

/// Exceção aplicada a uma ocorrência específica de uma série
/// ("editar somente esta ocorrência" ou "excluir somente esta").
class OccurrenceException {
  const OccurrenceException({
    required this.originalStart,
    this.cancelled = false,
    this.newStart,
    this.newEnd,
    this.title,
  });

  /// Início original da ocorrência (chave estável dentro da série).
  final DateTime originalStart;
  final bool cancelled;
  final DateTime? newStart;
  final DateTime? newEnd;
  final String? title;
}

/// Ocorrência concreta, pronta para exibição no calendário.
class OccurrenceInstance {
  const OccurrenceInstance({
    required this.originalStart,
    required this.interval,
    this.isException = false,
    this.titleOverride,
  });

  final DateTime originalStart;
  final TimeInterval interval;
  final bool isException;
  final String? titleOverride;
}

/// Expande uma série (evento único ou recorrente) dentro de uma janela,
/// aplicando as exceções.
class SeriesExpander {
  const SeriesExpander._();

  static List<OccurrenceInstance> expand({
    required DateTime start,
    required DateTime end,
    RecurrenceRule? rule,
    Iterable<OccurrenceException> exceptions = const [],
    required DateTime from,
    required DateTime to,
  }) {
    final duration = end.difference(start);
    final window = TimeInterval(from, to);
    final byOriginal = {for (final e in exceptions) e.originalStart: e};
    final handled = <DateTime>{};
    final result = <OccurrenceInstance>[];

    final originals = rule == null
        ? (TimeInterval(start, end).overlaps(window) ||
                (duration == Duration.zero && window.contains(start))
            ? [start]
            : <DateTime>[])
        : rule.occurrencesOverlapping(start, duration, from, to);

    for (final o in originals) {
      handled.add(o);
      final ex = byOriginal[o];
      if (ex == null) {
        result.add(OccurrenceInstance(
            originalStart: o, interval: TimeInterval(o, o.add(duration))));
        continue;
      }
      if (ex.cancelled) continue;
      final s = ex.newStart ?? o;
      final e = ex.newEnd ?? s.add(duration);
      final iv = TimeInterval(s, e);
      if (iv.overlaps(window) || window.contains(s)) {
        result.add(OccurrenceInstance(
            originalStart: o,
            interval: iv,
            isException: true,
            titleOverride: ex.title));
      }
    }

    // Ocorrências movidas para dentro da janela a partir de fora dela.
    for (final ex in byOriginal.values) {
      if (handled.contains(ex.originalStart) || ex.cancelled) continue;
      if (ex.newStart == null) continue;
      final s = ex.newStart!;
      final e = ex.newEnd ?? s.add(duration);
      final iv = TimeInterval(s, e);
      if (!iv.overlaps(window)) continue;
      final valid = rule == null
          ? ex.originalStart == start
          : rule.isOccurrence(start, ex.originalStart);
      if (!valid) continue;
      result.add(OccurrenceInstance(
          originalStart: ex.originalStart,
          interval: iv,
          isException: true,
          titleOverride: ex.title));
    }

    result.sort((a, b) => a.interval.compareTo(b.interval));
    return result;
  }
}
