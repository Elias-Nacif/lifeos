import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'event_repository.dart';
import 'task_repository.dart';

const _uuid = Uuid();

const assessmentKinds = <String, String>{
  'prova': 'Prova',
  'trabalho': 'Trabalho',
  'lista': 'Lista',
  'seminario': 'Seminário',
  'projeto': 'Projeto',
  'leitura': 'Leitura',
  'complementar': 'Atividade complementar',
};

class DisciplineDraft {
  const DisciplineDraft({
    required this.termId,
    required this.name,
    this.code = '',
    this.professor = '',
    this.room = '',
    this.method = GradingMethod.sumOfPoints,
    this.passingGrade = 60,
    this.scaleMax = 100,
    this.workloadUnits = 60,
    this.minAttendance = 0.75,
    this.justifiedCountsAsPresence = false,
    this.notes = '',
  });

  factory DisciplineDraft.fromRow(Discipline d) => DisciplineDraft(
        termId: d.termId,
        name: d.name,
        code: d.code,
        professor: d.professor,
        room: d.room,
        method: GradingMethod.values.firstWhere((m) => m.name == d.gradingMethod,
            orElse: () => GradingMethod.sumOfPoints),
        passingGrade: d.passingGrade,
        scaleMax: d.scaleMax,
        workloadUnits: d.workloadUnits,
        minAttendance: d.minAttendance,
        justifiedCountsAsPresence: d.justifiedCountsAsPresence,
        notes: d.notes,
      );

  final String termId;
  final String name;
  final String code;
  final String professor;
  final String room;
  final GradingMethod method;
  final double passingGrade;
  final double scaleMax;
  final double workloadUnits;
  final double minAttendance;
  final bool justifiedCountsAsPresence;
  final String notes;
}

class AssessmentDraft {
  const AssessmentDraft({
    required this.disciplineId,
    required this.title,
    this.kind = 'prova',
    this.description = '',
    this.dueDate,
    this.weight = 1,
    this.maxScore = 10,
    this.score,
    this.priority = Priority.normal,
    this.difficulty = 3,
    this.estimatedMinutes,
  });

  factory AssessmentDraft.fromRow(AssessmentRow a) => AssessmentDraft(
        disciplineId: a.disciplineId,
        title: a.title,
        kind: a.kind,
        description: a.description,
        dueDate: a.dueDate,
        weight: a.weight,
        maxScore: a.maxScore,
        score: a.score,
        priority: Priority.fromName(a.priority),
        difficulty: a.difficulty,
        estimatedMinutes: a.estimatedMinutes,
      );

  final String disciplineId;
  final String title;
  final String kind;
  final String description;
  final DateTime? dueDate;
  final double weight;
  final double maxScore;
  final double? score;
  final Priority priority;
  final int difficulty;
  final int? estimatedMinutes;
}

/// Módulo acadêmico: períodos, disciplinas, grade (→ calendário),
/// avaliações (→ tarefas), notas, frequência e registro de estudos.
class AcademicRepository {
  AcademicRepository(this._db, this._events, this._tasks);
  final AppDatabase _db;
  final EventRepository _events;
  final TaskRepository _tasks;

  // ------------------------------------------------------------- períodos

  Stream<List<Term>> watchTerms() => (_db.select(_db.terms)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm(expression: t.startDate, mode: OrderingMode.desc)]))
      .watch();

  Future<String> saveTerm({
    String? id,
    required String name,
    required String course,
    required DateTime start,
    required DateTime end,
  }) async {
    if (name.trim().isEmpty) throw ArgumentError('Informe o nome do período.');
    if (!end.isAfter(start)) throw ArgumentError('O fim deve ser depois do início.');
    final now = DateTime.now();
    final termId = id ?? _uuid.v4();
    await _db.into(_db.terms).insertOnConflictUpdate(TermsCompanion.insert(
          id: termId,
          name: name.trim(),
          course: Value(course.trim()),
          startDate: dateOnly(start),
          endDate: dateOnly(end),
          createdAt: now,
          updatedAt: now,
        ));
    await _db.logChange('term', termId, id == null ? 'insert' : 'update');
    if (id != null) {
      // Datas do período mudaram: refaz as séries de aulas.
      final discs = await (_db.select(_db.disciplines)
            ..where((d) => d.termId.equals(termId) & d.deletedAt.isNull()))
          .get();
      for (final d in discs) {
        await _syncDisciplineSlots(d.id);
      }
    }
    return termId;
  }

  Future<void> deleteTerm(String id) async {
    final discs = await (_db.select(_db.disciplines)
          ..where((d) => d.termId.equals(id) & d.deletedAt.isNull()))
        .get();
    for (final d in discs) {
      await deleteDiscipline(d.id);
    }
    await (_db.update(_db.terms)..where((t) => t.id.equals(id)))
        .write(TermsCompanion(deletedAt: Value(DateTime.now())));
    await _db.logChange('term', id, 'delete');
  }

  // ------------------------------------------------------------- disciplinas

  Stream<List<Discipline>> watchDisciplines() => (_db.select(_db.disciplines)
        ..where((d) => d.deletedAt.isNull())
        ..orderBy([(d) => OrderingTerm(expression: d.name)]))
      .watch();

  Future<Discipline?> disciplineById(String id) =>
      (_db.select(_db.disciplines)..where((d) => d.id.equals(id))).getSingleOrNull();

  Future<String> saveDiscipline(DisciplineDraft d, {String? id}) async {
    if (d.name.trim().isEmpty) throw ArgumentError('Informe o nome da disciplina.');
    if (d.passingGrade <= 0 || d.scaleMax <= 0) {
      throw ArgumentError('Nota mínima e escala devem ser positivas.');
    }
    final now = DateTime.now();
    final discId = id ?? _uuid.v4();
    final companion = DisciplinesCompanion(
      termId: Value(d.termId),
      name: Value(d.name.trim()),
      code: Value(d.code.trim()),
      professor: Value(d.professor.trim()),
      room: Value(d.room.trim()),
      gradingMethod: Value(d.method.name),
      passingGrade: Value(d.passingGrade),
      scaleMax: Value(d.scaleMax),
      workloadUnits: Value(d.workloadUnits),
      minAttendance: Value(d.minAttendance.clamp(0.0, 1.0)),
      justifiedCountsAsPresence: Value(d.justifiedCountsAsPresence),
      notes: Value(d.notes),
      updatedAt: Value(now),
    );
    if (id == null) {
      await _db.into(_db.disciplines).insert(
          companion.copyWith(id: Value(discId), createdAt: Value(now)));
    } else {
      await (_db.update(_db.disciplines)..where((x) => x.id.equals(id)))
          .write(companion);
      await _syncDisciplineSlots(id);
    }
    await _db.logChange('discipline', discId, id == null ? 'insert' : 'update');
    return discId;
  }

  Future<void> deleteDiscipline(String id) async {
    final slots = await (_db.select(_db.classSlots)
          ..where((s) => s.disciplineId.equals(id)))
        .get();
    for (final s in slots) {
      await _events.deleteBySource('aula', s.id);
    }
    final assessments = await (_db.select(_db.assessments)
          ..where((a) => a.disciplineId.equals(id) & a.deletedAt.isNull()))
        .get();
    for (final a in assessments) {
      await deleteAssessment(a.id);
    }
    await (_db.update(_db.disciplines)..where((d) => d.id.equals(id)))
        .write(DisciplinesCompanion(deletedAt: Value(DateTime.now())));
    await _db.logChange('discipline', id, 'delete');
  }

  // ------------------------------------------------------------- grade

  Stream<List<ClassSlot>> watchSlots() => (_db.select(_db.classSlots)
        ..orderBy([
          (s) => OrderingTerm(expression: s.weekday),
          (s) => OrderingTerm(expression: s.startTime),
        ]))
      .watch();

  Future<void> saveSlot({
    String? id,
    required String disciplineId,
    required int weekday,
    required LocalTime start,
    required LocalTime end,
    String room = '',
    double units = 2,
  }) async {
    if (!(start < end)) throw ArgumentError('O fim da aula deve ser depois do início.');
    final slotId = id ?? _uuid.v4();
    await _db.into(_db.classSlots).insertOnConflictUpdate(ClassSlotsCompanion.insert(
          id: slotId,
          disciplineId: disciplineId,
          weekday: weekday,
          startTime: start.format(),
          endTime: end.format(),
          room: Value(room.trim()),
          units: Value(units),
          createdAt: DateTime.now(),
        ));
    await _syncSlot(slotId);
  }

  Future<void> deleteSlot(String id) async {
    await _events.deleteBySource('aula', id);
    await (_db.delete(_db.classSlots)..where((s) => s.id.equals(id))).go();
  }

  Future<void> _syncDisciplineSlots(String disciplineId) async {
    final slots = await (_db.select(_db.classSlots)
          ..where((s) => s.disciplineId.equals(disciplineId)))
        .get();
    for (final s in slots) {
      await _syncSlot(s.id);
    }
  }

  /// Aula recorrente → série semanal no calendário, do início ao fim do período.
  Future<void> _syncSlot(String slotId) async {
    final slot = await (_db.select(_db.classSlots)..where((s) => s.id.equals(slotId)))
        .getSingleOrNull();
    if (slot == null) return;
    final disc = await disciplineById(slot.disciplineId);
    if (disc == null) return;
    final term = await (_db.select(_db.terms)..where((t) => t.id.equals(disc.termId)))
        .getSingleOrNull();
    if (term == null) return;
    var first = dateOnly(term.startDate);
    while (first.weekday != slot.weekday) {
      first = addDays(first, 1);
    }
    final s = LocalTime.parse(slot.startTime).on(first);
    final e = LocalTime.parse(slot.endTime).on(first);
    await _events.upsertBySource(EventDraft(
      title: 'Aula — ${disc.name}',
      area: LifeArea.faculdade,
      start: s,
      end: e,
      location: slot.room.isNotEmpty ? slot.room : disc.room,
      description: [
        if (disc.code.isNotEmpty) disc.code,
        if (disc.professor.isNotEmpty) 'Prof. ${disc.professor}',
      ].join(' · '),
      rule: RecurrenceRule.weekly(weekdays: {slot.weekday}, until: term.endDate),
      reminders: const [15],
      sourceType: 'aula',
      sourceId: slot.id,
    ));
  }

  // ------------------------------------------------------------- avaliações

  Stream<List<AssessmentRow>> watchAssessments() => (_db.select(_db.assessments)
        ..where((a) => a.deletedAt.isNull())
        ..orderBy([
          (a) => OrderingTerm(expression: a.dueDate, nulls: NullsOrder.last)
        ]))
      .watch();

  Future<String> saveAssessment(AssessmentDraft a, {String? id}) async {
    if (a.title.trim().isEmpty) throw ArgumentError('Informe o título da avaliação.');
    if (a.maxScore <= 0) throw ArgumentError('O valor máximo deve ser positivo.');
    if (a.score != null && (a.score! < 0 || a.score! > a.maxScore)) {
      throw ArgumentError('A nota deve estar entre 0 e ${a.maxScore}.');
    }
    final disc = await disciplineById(a.disciplineId);
    final now = DateTime.now();
    final assessmentId = id ?? _uuid.v4();
    final existing = id == null
        ? null
        : await (_db.select(_db.assessments)..where((x) => x.id.equals(id)))
            .getSingleOrNull();

    // Tarefa vinculada: aparece em Tarefas, nos prazos da Agenda e no Planejador.
    String? taskId = existing?.taskId;
    final taskDraft = TaskDraft(
      title: '${assessmentKinds[a.kind] ?? a.kind}: ${a.title.trim()}'
          '${disc == null ? '' : ' — ${disc.name}'}',
      area: LifeArea.faculdade,
      category: assessmentKinds[a.kind] ?? a.kind,
      description: a.description,
      priority: a.priority,
      deadline: a.dueDate,
      estimatedMinutes: a.estimatedMinutes,
      difficulty: a.difficulty,
      status: a.score != null ? TaskStatus.concluida : TaskStatus.naoIniciada,
    );
    if (a.dueDate != null) {
      if (taskId == null) {
        taskId = await _tasks.create(taskDraft);
      } else {
        final t = await _tasks.byId(taskId);
        await _tasks.update(
            taskId,
            TaskDraft(
              title: taskDraft.title,
              area: taskDraft.area,
              category: taskDraft.category,
              description: taskDraft.description,
              priority: taskDraft.priority,
              deadline: taskDraft.deadline,
              estimatedMinutes: taskDraft.estimatedMinutes,
              spentMinutes: t?.spentMinutes ?? 0,
              difficulty: taskDraft.difficulty,
              status: a.score != null
                  ? TaskStatus.concluida
                  : TaskStatus.fromName(t?.status),
            ));
      }
    } else if (taskId != null) {
      await _tasks.delete(taskId);
      taskId = null;
    }

    final companion = AssessmentsCompanion(
      disciplineId: Value(a.disciplineId),
      title: Value(a.title.trim()),
      kind: Value(a.kind),
      description: Value(a.description),
      dueDate: Value(a.dueDate),
      weight: Value(a.weight),
      maxScore: Value(a.maxScore),
      score: Value(a.score),
      priority: Value(a.priority.name),
      difficulty: Value(a.difficulty.clamp(1, 5)),
      estimatedMinutes: Value(a.estimatedMinutes),
      taskId: Value(taskId),
      updatedAt: Value(now),
    );
    if (id == null) {
      await _db.into(_db.assessments).insert(
          companion.copyWith(id: Value(assessmentId), createdAt: Value(now)));
    } else {
      await (_db.update(_db.assessments)..where((x) => x.id.equals(id)))
          .write(companion);
    }
    await _db.logChange('assessment', assessmentId, id == null ? 'insert' : 'update');
    return assessmentId;
  }

  Future<void> deleteAssessment(String id) async {
    final a = await (_db.select(_db.assessments)..where((x) => x.id.equals(id)))
        .getSingleOrNull();
    if (a?.taskId != null) await _tasks.delete(a!.taskId!);
    await (_db.update(_db.assessments)..where((x) => x.id.equals(id)))
        .write(AssessmentsCompanion(deletedAt: Value(DateTime.now())));
    await _db.logChange('assessment', id, 'delete');
  }

  // ------------------------------------------------------------- frequência

  Stream<List<AttendanceRow>> watchAttendance() => (_db.select(_db.attendanceRecords)
        ..orderBy([(r) => OrderingTerm(expression: r.date, mode: OrderingMode.desc)]))
      .watch();

  Future<void> addAttendance(String disciplineId, DateTime date,
      AttendanceStatus status, double units) async {
    if (units <= 0) throw ArgumentError('Quantidade de aulas inválida.');
    await _db.into(_db.attendanceRecords).insert(AttendanceRecordsCompanion.insert(
          id: _uuid.v4(),
          disciplineId: disciplineId,
          date: dateOnly(date),
          status: status.name,
          units: Value(units),
          createdAt: DateTime.now(),
        ));
  }

  Future<void> deleteAttendance(String id) =>
      (_db.delete(_db.attendanceRecords)..where((r) => r.id.equals(id))).go();

  // ------------------------------------------------------------- estudos

  Stream<List<StudySession>> watchStudySessions() => (_db.select(_db.studySessions)
        ..orderBy([(s) => OrderingTerm(expression: s.startAt, mode: OrderingMode.desc)]))
      .watch();

  Future<void> addStudySession({
    String? disciplineId,
    String? planId,
    required DateTime start,
    required DateTime end,
    String content = '',
    String notes = '',
    String status = 'realizada',
  }) async {
    if (!end.isAfter(start)) throw ArgumentError('O fim deve ser depois do início.');
    final id = _uuid.v4();
    await _db.into(_db.studySessions).insert(StudySessionsCompanion.insert(
          id: id,
          disciplineId: Value(disciplineId),
          planId: Value(planId),
          startAt: start,
          endAt: end,
          content: Value(content.trim()),
          notes: Value(notes.trim()),
          status: Value(status),
          createdAt: DateTime.now(),
        ));
    await _db.logChange('study', id, 'insert');
  }

  // ------------------------------------------------------------- planos (Etapa 5)

  Stream<List<StudyPlan>> watchPlans() => (_db.select(_db.studyPlans)
        ..where((p) => p.deletedAt.isNull())
        ..orderBy([(p) => OrderingTerm(expression: p.deadline)]))
      .watch();

  Future<List<StudyPlan>> plansByIds(Iterable<String> ids) =>
      (_db.select(_db.studyPlans)..where((p) => p.id.isIn(ids.toList()))).get();

  /// Minutos já estudados para um plano (sessões realizadas ou parciais).
  Future<Map<String, int>> studiedByPlan() async {
    final sessions = await (_db.select(_db.studySessions)
          ..where((s) => s.planId.isNotNull() & s.status.isNotIn(['nao_realizada'])))
        .get();
    final out = <String, int>{};
    for (final x in sessions) {
      out[x.planId!] = (out[x.planId!] ?? 0) + x.endAt.difference(x.startAt).inMinutes;
    }
    return out;
  }

  Future<String> savePlan(StudyPlanDraft d, {String? id}) async {
    final error = d.validate();
    if (error != null) throw ArgumentError(error);
    final now = DateTime.now();
    final planId = id ?? _uuid.v4();
    final c = StudyPlansCompanion(
      disciplineId: Value(d.disciplineId),
      assessmentId: Value(d.assessmentId),
      content: Value(d.content.trim()),
      requiredMinutes: Value(d.requiredMinutes),
      deadline: Value(d.deadline),
      priority: Value(d.priority.name),
      difficulty: Value(d.difficulty.clamp(1, 5)),
      weight: Value(d.weight.clamp(0.0, 1.0)),
      weekdays: Value(jsonEncode(d.weekdays.toList()..sort())),
      minSessionMinutes: Value(d.minSessionMinutes),
      maxSessionMinutes: Value(d.maxSessionMinutes),
      status: Value(d.status),
      updatedAt: Value(now),
    );
    if (id == null) {
      await _db.into(_db.studyPlans).insert(c.copyWith(id: Value(planId), createdAt: Value(now)));
    } else {
      await (_db.update(_db.studyPlans)..where((p) => p.id.equals(id))).write(c);
    }
    await _db.logChange('studyPlan', planId, id == null ? 'insert' : 'update');
    return planId;
  }

  Future<void> deletePlan(String id) async {
    await (_db.update(_db.studyPlans)..where((p) => p.id.equals(id)))
        .write(StudyPlansCompanion(deletedAt: Value(DateTime.now())));
    await _db.logChange('studyPlan', id, 'delete');
  }

  Future<void> deleteStudySession(String id) =>
      (_db.delete(_db.studySessions)..where((s) => s.id.equals(id))).go();
}

// ------------------------------------------------------------- cálculos

GradingScheme schemeOf(Discipline d) => GradingScheme(
      method: GradingMethod.values.firstWhere((m) => m.name == d.gradingMethod,
          orElse: () => GradingMethod.sumOfPoints),
      passingGrade: d.passingGrade,
      scaleMax: d.scaleMax,
    );

GradeSummary gradeSummaryOf(Discipline d, List<AssessmentRow> all) =>
    GradeCalculator.summarize(schemeOf(d), [
      for (final a in all.where((a) => a.disciplineId == d.id))
        Assessment(
            id: a.id,
            title: a.title,
            maxScore: a.maxScore,
            weight: a.weight,
            score: a.score),
    ]);

AttendanceSummary attendanceSummaryOf(Discipline d, List<AttendanceRow> all) =>
    AttendanceCalculator.summarize(
      totalUnits: d.workloadUnits,
      minRate: d.minAttendance,
      justifiedCountsAsPresence: d.justifiedCountsAsPresence,
      records: [
        for (final r in all.where((r) => r.disciplineId == d.id))
          AttendanceRecord(
              AttendanceStatus.values.firstWhere((s) => s.name == r.status,
                  orElse: () => AttendanceStatus.presente),
              units: r.units),
      ],
    );


class StudyPlanDraft {
  const StudyPlanDraft({
    required this.disciplineId,
    required this.content,
    required this.requiredMinutes,
    required this.deadline,
    this.assessmentId,
    this.priority = Priority.normal,
    this.difficulty = 3,
    this.weight = 0,
    this.weekdays = const {},
    this.minSessionMinutes = 30,
    this.maxSessionMinutes = 90,
    this.status = 'ativo',
  });

  factory StudyPlanDraft.fromRow(StudyPlan p) => StudyPlanDraft(
        disciplineId: p.disciplineId,
        assessmentId: p.assessmentId,
        content: p.content,
        requiredMinutes: p.requiredMinutes,
        deadline: p.deadline,
        priority: Priority.fromName(p.priority),
        difficulty: p.difficulty,
        weight: p.weight,
        weekdays: _decodeDays(p.weekdays),
        minSessionMinutes: p.minSessionMinutes,
        maxSessionMinutes: p.maxSessionMinutes,
        status: p.status,
      );

  final String disciplineId;
  final String? assessmentId;
  final String content;
  final int requiredMinutes;
  final DateTime deadline;
  final Priority priority;
  final int difficulty;
  final double weight;
  final Set<int> weekdays;
  final int minSessionMinutes;
  final int maxSessionMinutes;
  final String status;

  String? validate() {
    if (content.trim().isEmpty) return 'Informe o conteúdo a estudar.';
    if (requiredMinutes <= 0) return 'Informe as horas necessárias.';
    if (minSessionMinutes <= 0 || maxSessionMinutes < minSessionMinutes) {
      return 'Sessão mínima/máxima inválida.';
    }
    return null;
  }
}

Set<int> _decodeDays(String raw) {
  try {
    return (jsonDecode(raw) as List<dynamic>).map((e) => (e as num).toInt()).toSet();
  } catch (_) {
    return const {};
  }
}

Set<int> planWeekdays(StudyPlan p) => _decodeDays(p.weekdays);

/// Peso de uma avaliação na nota final da disciplina (0–1).
double assessmentWeight(Discipline d, AssessmentRow a, List<AssessmentRow> all) {
  final same = all.where((x) => x.disciplineId == d.id).toList();
  double w(AssessmentRow x) => switch (d.gradingMethod) {
        'weightedAverage' => x.weight,
        'arithmeticMean' => 1,
        _ => x.maxScore,
      };
  final total = same.fold<double>(0, (s, x) => s + w(x));
  return total <= 0 ? 0 : (w(a) / total).clamp(0.0, 1.0);
}
