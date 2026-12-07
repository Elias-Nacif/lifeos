import '../time/time_interval.dart';

/// Item posicionado no tempo, usado para detecção de conflitos.
class ScheduledItem {
  const ScheduledItem({
    required this.id,
    required this.title,
    required this.interval,
    this.tentative = false,
  });

  final String id;
  final String title;
  final TimeInterval interval;

  /// Itens tentativos (ex.: convites pendentes) geram apenas alertas.
  final bool tentative;
}

class Conflict {
  const Conflict(this.a, this.b, this.overlap);
  final ScheduledItem a;
  final ScheduledItem b;
  final TimeInterval overlap;

  bool get involvesTentative => a.tentative || b.tentative;

  String describe() =>
      '"${a.title}" e "${b.title}" se sobrepõem por ${overlap.minutes} min';
}

class ConflictDetector {
  const ConflictDetector._();

  /// Conflitos de um candidato contra itens existentes (ignora o próprio id).
  static List<Conflict> against(
      ScheduledItem candidate, Iterable<ScheduledItem> existing) {
    final result = <Conflict>[];
    for (final e in existing) {
      if (e.id == candidate.id) continue;
      final ov = candidate.interval.intersection(e.interval);
      if (ov != null) result.add(Conflict(candidate, e, ov));
    }
    result.sort((x, y) => x.overlap.compareTo(y.overlap));
    return result;
  }

  /// Todos os pares sobrepostos (varredura ordenada, O(n log n + k)).
  static List<Conflict> allPairs(Iterable<ScheduledItem> items) {
    final sorted = items.toList()
      ..sort((x, y) {
        final c = x.interval.compareTo(y.interval);
        return c != 0 ? c : x.id.compareTo(y.id);
      });
    final active = <ScheduledItem>[];
    final result = <Conflict>[];
    for (final item in sorted) {
      active.removeWhere((a) => !a.interval.end.isAfter(item.interval.start));
      for (final a in active) {
        final ov = a.interval.intersection(item.interval);
        if (ov != null) result.add(Conflict(a, item, ov));
      }
      active.add(item);
    }
    return result;
  }
}
