import '../model/enums.dart';
import '../time/time_interval.dart';

/// Algo que precisa de tempo na agenda: tarefa, sessão de estudo, etc.
class PlanningItem {
  const PlanningItem({
    required this.id,
    required this.title,
    required this.remainingMinutes,
    required this.deadline,
    this.area = LifeArea.pessoal,
    this.earliestStart,
    this.priority = Priority.normal,
    this.difficulty = 3,
    this.weight = 0,
    this.minSessionMinutes,
    this.maxSessionMinutes,
    this.maxSessionsPerDay = 2,
    this.allowedWeekdays = const {},
  })  : assert(difficulty >= 1 && difficulty <= 5),
        assert(weight >= 0 && weight <= 1);

  final String id;
  final String title;
  final LifeArea area;

  /// Tempo que ainda falta (estimado − realizado), em minutos.
  final int remainingMinutes;

  /// Momento até o qual o trabalho deve estar concluído.
  final DateTime deadline;
  final DateTime? earliestStart;
  final Priority priority;

  /// Dificuldade 1 (fácil) a 5 (muito difícil).
  final int difficulty;

  /// Peso da avaliação na nota final (0–1). 0 quando não se aplica.
  final double weight;
  final int? minSessionMinutes;
  final int? maxSessionMinutes;
  final int maxSessionsPerDay;

  /// Dias da semana permitidos para este item (1..7). Vazio = todos.
  /// Representa a "disponibilidade semanal" de um plano de estudos.
  final Set<int> allowedWeekdays;

  PlanningItem withRemaining(int minutes) => PlanningItem(
        id: id,
        title: title,
        area: area,
        remainingMinutes: minutes,
        deadline: deadline,
        earliestStart: earliestStart,
        priority: priority,
        difficulty: difficulty,
        weight: weight,
        minSessionMinutes: minSessionMinutes,
        maxSessionMinutes: maxSessionMinutes,
        maxSessionsPerDay: maxSessionsPerDay,
        allowedWeekdays: allowedWeekdays,
      );
}

/// Preferências do planejador (configuráveis pelo usuário).
class PlannerPreferences {
  const PlannerPreferences({
    this.bufferMinutes = 10,
    this.maxPlannedMinutesPerDay = 240,
    this.slotGranularityMinutes = 15,
    this.defaultMinSessionMinutes = 30,
    this.defaultMaxSessionMinutes = 90,
    this.deadlineMarginMinutes = 0,
  });

  /// Intervalo mínimo entre um bloco e qualquer outro compromisso.
  final int bufferMinutes;

  /// Teto de minutos planejados por dia (evita concentração excessiva).
  final int maxPlannedMinutesPerDay;
  final int slotGranularityMinutes;
  final int defaultMinSessionMinutes;
  final int defaultMaxSessionMinutes;

  /// Folga desejada antes do prazo (ex.: terminar 12h antes da prova).
  final int deadlineMarginMinutes;

  Map<String, Object?> toJson() => {
        'buffer': bufferMinutes,
        'maxPerDay': maxPlannedMinutesPerDay,
        'granularity': slotGranularityMinutes,
        'minSession': defaultMinSessionMinutes,
        'maxSession': defaultMaxSessionMinutes,
        'deadlineMargin': deadlineMarginMinutes,
      };

  factory PlannerPreferences.fromJson(Map<String, Object?> j) {
    int v(String k, int d) => (j[k] as num?)?.toInt() ?? d;
    return PlannerPreferences(
      bufferMinutes: v('buffer', 10),
      maxPlannedMinutesPerDay: v('maxPerDay', 240),
      slotGranularityMinutes: v('granularity', 15),
      defaultMinSessionMinutes: v('minSession', 30),
      defaultMaxSessionMinutes: v('maxSession', 90),
      deadlineMarginMinutes: v('deadlineMargin', 0),
    );
  }

  PlannerPreferences copyWith({
    int? bufferMinutes,
    int? maxPlannedMinutesPerDay,
    int? defaultMinSessionMinutes,
    int? defaultMaxSessionMinutes,
    int? deadlineMarginMinutes,
  }) =>
      PlannerPreferences(
        bufferMinutes: bufferMinutes ?? this.bufferMinutes,
        maxPlannedMinutesPerDay:
            maxPlannedMinutesPerDay ?? this.maxPlannedMinutesPerDay,
        slotGranularityMinutes: slotGranularityMinutes,
        defaultMinSessionMinutes:
            defaultMinSessionMinutes ?? this.defaultMinSessionMinutes,
        defaultMaxSessionMinutes:
            defaultMaxSessionMinutes ?? this.defaultMaxSessionMinutes,
        deadlineMarginMinutes:
            deadlineMarginMinutes ?? this.deadlineMarginMinutes,
      );
}

/// Bloco proposto pelo planejador, com as razões da escolha.
class ProposedBlock {
  const ProposedBlock({
    required this.itemId,
    required this.title,
    required this.area,
    required this.interval,
    required this.reasons,
  });

  final String itemId;
  final String title;
  final LifeArea area;
  final TimeInterval interval;
  final List<String> reasons;

  ProposedBlock moveTo(TimeInterval newInterval, {String? reason}) =>
      ProposedBlock(
        itemId: itemId,
        title: title,
        area: area,
        interval: newInterval,
        reasons: [...reasons, if (reason != null) reason],
      );
}

class UnplacedItem {
  const UnplacedItem({
    required this.itemId,
    required this.title,
    required this.missingMinutes,
    required this.reason,
  });

  final String itemId;
  final String title;
  final int missingMinutes;
  final String reason;
}

class PlanProposal {
  const PlanProposal({
    required this.blocks,
    required this.unplaced,
    required this.scores,
    required this.log,
  });

  final List<ProposedBlock> blocks;
  final List<UnplacedItem> unplaced;

  /// Pontuação de prioridade calculada para cada item (0–100).
  final Map<String, double> scores;

  /// Registro passo a passo das decisões do algoritmo.
  final List<String> log;

  int get plannedMinutes => blocks.fold(0, (s, b) => s + b.interval.minutes);
}
