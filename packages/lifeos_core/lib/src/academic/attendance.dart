enum AttendanceStatus {
  presente('Presença'),
  ausente('Falta'),
  justificada('Falta justificada');

  const AttendanceStatus(this.label);
  final String label;
}

class AttendanceRecord {
  const AttendanceRecord(this.status, {this.units = 1});
  final AttendanceStatus status;

  /// Unidades da aula (horas-aula ou aulas). Ex.: aula dupla = 2.
  final double units;
}

class AttendanceSummary {
  const AttendanceSummary({
    required this.totalUnits,
    required this.recordedUnits,
    required this.presentUnits,
    required this.absentUnits,
    required this.justifiedUnits,
    required this.countedAbsences,
    required this.attendanceRate,
    required this.maxAllowedAbsences,
    required this.remainingAllowedAbsences,
    required this.minRate,
  });

  final double totalUnits;
  final double recordedUnits;
  final double presentUnits;
  final double absentUnits;
  final double justifiedUnits;
  final double countedAbsences;

  /// Frequência sobre a carga horária TOTAL da disciplina (0–1).
  final double attendanceRate;
  final double maxAllowedAbsences;
  final double remainingAllowedAbsences;
  final double minRate;

  bool get exceeded => remainingAllowedAbsences < 0;
  bool get atRisk =>
      !exceeded && remainingAllowedAbsences <= maxAllowedAbsences * 0.25;
}

class AttendanceCalculator {
  const AttendanceCalculator._();

  /// [totalUnits] é a carga horária da disciplina; [minRate] a frequência
  /// mínima (UFMG: 75%). Se [justifiedCountsAsPresence] for falso, faltas
  /// justificadas contam como falta (padrão na maioria das instituições).
  static AttendanceSummary summarize({
    required List<AttendanceRecord> records,
    required double totalUnits,
    double minRate = 0.75,
    bool justifiedCountsAsPresence = false,
  }) {
    double present = 0, absent = 0, justified = 0;
    for (final r in records) {
      switch (r.status) {
        case AttendanceStatus.presente:
          present += r.units;
        case AttendanceStatus.ausente:
          absent += r.units;
        case AttendanceStatus.justificada:
          justified += r.units;
      }
    }
    final counted = absent + (justifiedCountsAsPresence ? 0 : justified);
    final maxAllowed = (totalUnits * (1 - minRate) + 1e-9).floorToDouble();
    final rate = totalUnits <= 0 ? 1.0 : (totalUnits - counted) / totalUnits;
    return AttendanceSummary(
      totalUnits: totalUnits,
      recordedUnits: present + absent + justified,
      presentUnits: present,
      absentUnits: absent,
      justifiedUnits: justified,
      countedAbsences: counted,
      attendanceRate: rate.clamp(0.0, 1.0),
      maxAllowedAbsences: maxAllowed,
      remainingAllowedAbsences: maxAllowed - counted,
      minRate: minRate,
    );
  }
}
