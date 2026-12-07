/// Intervalo de tempo semiaberto `[start, end)`.
///
/// Todo o núcleo trabalha com horário local de parede (wall-clock). Dois
/// intervalos que apenas se tocam (um termina às 10h e o outro começa às 10h)
/// NÃO se sobrepõem.
class TimeInterval implements Comparable<TimeInterval> {
  TimeInterval(this.start, this.end) {
    if (end.isBefore(start)) {
      throw ArgumentError('Fim ($end) anterior ao início ($start).');
    }
  }

  /// Cria um intervalo a partir de um início e uma duração.
  factory TimeInterval.fromDuration(DateTime start, Duration duration) =>
      TimeInterval(start, start.add(duration));

  final DateTime start;
  final DateTime end;

  Duration get duration => end.difference(start);
  int get minutes => duration.inMinutes;
  bool get isEmpty => !end.isAfter(start);

  bool overlaps(TimeInterval other) =>
      start.isBefore(other.end) && other.start.isBefore(end);

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);

  bool covers(TimeInterval other) =>
      !other.start.isBefore(start) && !other.end.isAfter(end);

  TimeInterval? intersection(TimeInterval other) {
    final s = start.isAfter(other.start) ? start : other.start;
    final e = end.isBefore(other.end) ? end : other.end;
    if (!e.isAfter(s)) return null;
    return TimeInterval(s, e);
  }

  /// Remove [other] deste intervalo, devolvendo 0, 1 ou 2 pedaços.
  List<TimeInterval> subtract(TimeInterval other) {
    if (!overlaps(other)) return [this];
    final result = <TimeInterval>[];
    if (other.start.isAfter(start)) result.add(TimeInterval(start, other.start));
    if (other.end.isBefore(end)) result.add(TimeInterval(other.end, end));
    return result;
  }

  /// Expande o intervalo para os dois lados (usado para margens/intervalos).
  TimeInterval expand(Duration margin) =>
      TimeInterval(start.subtract(margin), end.add(margin));

  @override
  int compareTo(TimeInterval other) {
    final c = start.compareTo(other.start);
    return c != 0 ? c : end.compareTo(other.end);
  }

  @override
  bool operator ==(Object other) =>
      other is TimeInterval && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'TimeInterval($start → $end)';
}

/// Une intervalos que se sobrepõem ou se tocam. Resultado ordenado.
List<TimeInterval> mergeIntervals(Iterable<TimeInterval> intervals) {
  final sorted = intervals.where((i) => !i.isEmpty).toList()..sort();
  final result = <TimeInterval>[];
  for (final i in sorted) {
    if (result.isNotEmpty && !i.start.isAfter(result.last.end)) {
      final last = result.removeLast();
      result.add(TimeInterval(
          last.start, i.end.isAfter(last.end) ? i.end : last.end));
    } else {
      result.add(i);
    }
  }
  return result;
}

/// Remove de cada intervalo de [base] todos os intervalos de [remove].
/// Os intervalos de [base] NÃO são unidos entre si (preserva fronteiras de dia).
List<TimeInterval> subtractAll(
    Iterable<TimeInterval> base, Iterable<TimeInterval> remove) {
  final removeMerged = mergeIntervals(remove);
  final result = <TimeInterval>[];
  for (final b in base) {
    var pieces = <TimeInterval>[b];
    for (final r in removeMerged) {
      if (!r.start.isBefore(b.end)) break;
      if (!r.end.isAfter(b.start)) continue;
      pieces = [for (final p in pieces) ...p.subtract(r)];
      if (pieces.isEmpty) break;
    }
    result.addAll(pieces);
  }
  result.sort();
  return result;
}

int totalMinutes(Iterable<TimeInterval> intervals) =>
    intervals.fold(0, (sum, i) => sum + i.minutes);
