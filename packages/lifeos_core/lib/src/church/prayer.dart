/// Pessoa ou grupo pelo qual o usuário deseja orar.
class PrayerSubject {
  const PrayerSubject({
    required this.id,
    required this.name,
    this.timesPerWeek = 1,
    this.fixedWeekdays = const {},
  }) : assert(timesPerWeek >= 1 && timesPerWeek <= 7);

  final String id;
  final String name;

  /// Frequência semanal desejada (ignorada se [fixedWeekdays] não for vazio).
  final int timesPerWeek;

  /// Dias fixos escolhidos manualmente (1=segunda … 7=domingo).
  final Set<int> fixedWeekdays;
}

/// Distribuição semanal determinística e equilibrada.
class PrayerDistributor {
  const PrayerDistributor._();

  /// Devolve, para cada dia da semana (1..7), os ids na ordem de exibição.
  ///
  /// 1. Pessoas com dias fixos são colocadas primeiro (distribuição manual).
  /// 2. As demais, em ordem de frequência (desc), nome e id, recebem dias
  ///    igualmente espaçados (ex.: 2×/semana → intervalo de 3–4 dias),
  ///    escolhendo o deslocamento cujos dias tenham a menor carga.
  static Map<int, List<String>> distribute(List<PrayerSubject> subjects) {
    final result = {for (var d = 1; d <= 7; d++) d: <String>[]};
    for (final s in subjects.where((s) => s.fixedWeekdays.isNotEmpty)) {
      for (final d in (s.fixedWeekdays.toList()..sort())) {
        result[d]!.add(s.id);
      }
    }
    final auto = subjects.where((s) => s.fixedWeekdays.isEmpty).toList()
      ..sort((a, b) {
        final c = b.timesPerWeek.compareTo(a.timesPerWeek);
        if (c != 0) return c;
        final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return n != 0 ? n : a.id.compareTo(b.id);
      });

    for (final s in auto) {
      final n = s.timesPerWeek;
      List<int>? bestDays;
      var bestCost = 1 << 30;
      for (var offset = 0; offset < 7; offset++) {
        final days = <int>{
          for (var i = 0; i < n; i++) ((offset + (i * 7 / n).round()) % 7) + 1
        }.toList()
          ..sort();
        if (days.length != n) continue;
        final cost = days.fold<int>(0, (sum, d) => sum + result[d]!.length);
        // Desempate secundário: carga máxima entre os dias escolhidos.
        final peak = days.map((d) => result[d]!.length).reduce((a, b) => a > b ? a : b);
        final total = cost * 100 + peak;
        if (total < bestCost) {
          bestCost = total;
          bestDays = days;
        }
      }
      for (final d in bestDays!) {
        result[d]!.add(s.id);
      }
    }
    return result;
  }
}
