import 'dart:math' as math;

/// Fórmulas suportadas. Cada disciplina escolhe a sua.
enum GradingMethod {
  /// Média ponderada pelos pesos das avaliações (notas normalizadas na escala).
  weightedAverage('Média ponderada'),

  /// Média aritmética simples das avaliações (normalizadas na escala).
  arithmeticMean('Média aritmética'),

  /// Soma de pontos (ex.: UFMG — avaliações somam 100, aprovação com 60).
  sumOfPoints('Soma de pontos');

  const GradingMethod(this.label);
  final String label;
}

class GradingScheme {
  const GradingScheme({
    required this.method,
    required this.passingGrade,
    required this.scaleMax,
  });

  /// Padrão UFMG: soma de pontos, 100 pontos, aprovação com 60.
  static const ufmg = GradingScheme(
      method: GradingMethod.sumOfPoints, passingGrade: 60, scaleMax: 100);

  final GradingMethod method;
  final double passingGrade;

  /// Valor máximo da nota final (10, 100…).
  final double scaleMax;
}

class Assessment {
  const Assessment({
    required this.id,
    required this.title,
    required this.maxScore,
    this.weight = 1,
    this.score,
  });

  final String id;
  final String title;
  final double maxScore;
  final double weight;

  /// `null` enquanto a avaliação não foi corrigida.
  final double? score;

  bool get isGraded => score != null;
}

class GradeSummary {
  const GradeSummary({
    required this.currentAverage,
    required this.accumulated,
    required this.maxReachable,
    required this.neededFractionOnRemaining,
    required this.neededScoreOnRemainingScale,
    required this.guaranteedPass,
    required this.impossibleToPass,
    required this.projectedFinal,
    required this.gradedCount,
    required this.totalCount,
  });

  /// Desempenho nas avaliações já corrigidas, na escala final (`null` se
  /// nenhuma foi corrigida).
  final double? currentAverage;

  /// Nota final garantida até agora (avaliações pendentes contam como zero).
  final double accumulated;

  /// Nota final máxima ainda alcançável.
  final double maxReachable;

  /// Fração (0–1) do valor das avaliações restantes necessária para aprovação.
  final double? neededFractionOnRemaining;

  /// A mesma necessidade expressa na escala (ex.: "7,5 de 10").
  final double? neededScoreOnRemainingScale;
  final bool guaranteedPass;
  final bool impossibleToPass;

  /// Projeção mantendo o desempenho atual nas restantes.
  final double? projectedFinal;
  final int gradedCount;
  final int totalCount;
}

class GradeCalculator {
  const GradeCalculator._();

  static double _effectiveWeight(GradingMethod m, Assessment a) => switch (m) {
        GradingMethod.weightedAverage => a.weight,
        GradingMethod.arithmeticMean => 1,
        GradingMethod.sumOfPoints => a.maxScore,
      };

  static GradeSummary summarize(
      GradingScheme scheme, List<Assessment> assessments) {
    final s = scheme.scaleMax;
    double wTotal = 0, wGraded = 0, earned = 0;
    for (final a in assessments) {
      final w = _effectiveWeight(scheme.method, a);
      if (w <= 0 || a.maxScore <= 0) continue;
      wTotal += w;
      if (a.isGraded) {
        wGraded += w;
        final normalized = (a.score!.clamp(0, a.maxScore) / a.maxScore) * s;
        earned += w * normalized;
      }
    }
    if (wTotal == 0) {
      return GradeSummary(
        currentAverage: null,
        accumulated: 0,
        maxReachable: 0,
        neededFractionOnRemaining: null,
        neededScoreOnRemainingScale: null,
        guaranteedPass: false,
        impossibleToPass: false,
        projectedFinal: null,
        gradedCount: 0,
        totalCount: assessments.length,
      );
    }
    final wRemaining = wTotal - wGraded;
    final accumulated = earned / wTotal;
    final maxReachable = (earned + wRemaining * s) / wTotal;
    final current = wGraded > 0 ? earned / wGraded : null;

    double? neededFraction;
    if (wRemaining > 0) {
      neededFraction =
          (scheme.passingGrade * wTotal - earned) / (wRemaining * s);
    }
    const eps = 1e-9;
    final guaranteed = accumulated + eps >= scheme.passingGrade;
    final impossible = maxReachable + eps < scheme.passingGrade;
    final projected = current == null
        ? null
        : (wRemaining > 0 ? (earned + wRemaining * current) / wTotal : accumulated);

    return GradeSummary(
      currentAverage: current,
      accumulated: accumulated,
      maxReachable: maxReachable,
      neededFractionOnRemaining:
          neededFraction == null ? null : math.max(0.0, neededFraction),
      neededScoreOnRemainingScale:
          neededFraction == null ? null : math.max(0.0, neededFraction) * s,
      guaranteedPass: guaranteed,
      impossibleToPass: impossible,
      projectedFinal: projected,
      gradedCount: assessments.where((a) => a.isGraded).length,
      totalCount: assessments.length,
    );
  }
}
