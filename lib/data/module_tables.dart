import 'package:drift/drift.dart';

// ===========================================================================
// Tabelas da Etapa 4 (schema v2). Mesmas convenções de database.dart:
// IDs TEXT (UUID), enums pelo nome, exclusão lógica, created/updated.
// ===========================================================================

// ------------------------------------------------------------- Faculdade

@DataClassName('Term')
class Terms extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()(); // "2026/2"
  TextColumn get course => text().withDefault(const Constant(''))();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Discipline')
class Disciplines extends Table {
  TextColumn get id => text()();
  TextColumn get termId => text()();
  TextColumn get name => text()();
  TextColumn get code => text().withDefault(const Constant(''))();
  TextColumn get professor => text().withDefault(const Constant(''))();
  TextColumn get room => text().withDefault(const Constant(''))();

  /// `GradingMethod.name` — cada disciplina tem sua fórmula.
  TextColumn get gradingMethod =>
      text().withDefault(const Constant('sumOfPoints'))();
  RealColumn get passingGrade => real().withDefault(const Constant(60))();
  RealColumn get scaleMax => real().withDefault(const Constant(100))();

  /// Carga horária total (horas-aula) e frequência mínima.
  RealColumn get workloadUnits => real().withDefault(const Constant(60))();
  RealColumn get minAttendance => real().withDefault(const Constant(0.75))();
  BoolColumn get justifiedCountsAsPresence =>
      boolean().withDefault(const Constant(false))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Aula recorrente → gera uma série no calendário (source_type = 'aula').
@DataClassName('ClassSlot')
class ClassSlots extends Table {
  TextColumn get id => text()();
  TextColumn get disciplineId => text()();
  IntColumn get weekday => integer()(); // 1..7
  TextColumn get startTime => text()(); // HH:mm
  TextColumn get endTime => text()();
  TextColumn get room => text().withDefault(const Constant(''))();
  RealColumn get units => real().withDefault(const Constant(2))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AssessmentRow')
class Assessments extends Table {
  TextColumn get id => text()();
  TextColumn get disciplineId => text()();
  TextColumn get title => text()();

  /// prova, trabalho, lista, seminario, projeto, leitura, complementar
  TextColumn get kind => text().withDefault(const Constant('prova'))();
  TextColumn get description => text().withDefault(const Constant(''))();
  DateTimeColumn get dueDate => dateTime().nullable()();
  RealColumn get weight => real().withDefault(const Constant(1))();
  RealColumn get maxScore => real().withDefault(const Constant(10))();
  RealColumn get score => real().nullable()();
  TextColumn get priority => text().withDefault(const Constant('normal'))();
  IntColumn get difficulty => integer().withDefault(const Constant(3))();
  IntColumn get estimatedMinutes => integer().nullable()();

  /// Tarefa vinculada (aparece em Tarefas, na Agenda e no Planejador).
  TextColumn get taskId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AttendanceRow')
class AttendanceRecords extends Table {
  TextColumn get id => text()();
  TextColumn get disciplineId => text()();
  DateTimeColumn get date => dateTime()();
  TextColumn get status => text()(); // AttendanceStatus.name
  RealColumn get units => real().withDefault(const Constant(2))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('StudySession')
class StudySessions extends Table {
  TextColumn get id => text()();
  TextColumn get disciplineId => text().nullable()();

  /// Plano de estudos de origem (schema v3).
  TextColumn get planId => text().nullable()();
  DateTimeColumn get startAt => dateTime()();
  DateTimeColumn get endAt => dateTime()();
  TextColumn get content => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('realizada'))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Plano de estudos (Etapa 5, schema v3): conteúdo, horas necessárias,
/// prazo, prioridade, dificuldade e disponibilidade semanal. O planejador
/// distribui as sessões; as horas estudadas vêm das sessões registradas.
@DataClassName('StudyPlan')
class StudyPlans extends Table {
  TextColumn get id => text()();
  TextColumn get disciplineId => text()();
  TextColumn get assessmentId => text().nullable()();
  TextColumn get content => text()();
  IntColumn get requiredMinutes => integer()();
  DateTimeColumn get deadline => dateTime()();
  TextColumn get priority => text().withDefault(const Constant('normal'))();
  IntColumn get difficulty => integer().withDefault(const Constant(3))();

  /// Peso da avaliação na nota final (0–1), calculado ao vincular.
  RealColumn get weight => real().withDefault(const Constant(0))();

  /// Dias permitidos (JSON [1..7]); vazio = qualquer dia disponível.
  TextColumn get weekdays => text().withDefault(const Constant('[]'))();
  IntColumn get minSessionMinutes => integer().withDefault(const Constant(30))();
  IntColumn get maxSessionMinutes => integer().withDefault(const Constant(90))();
  TextColumn get status => text().withDefault(const Constant('ativo'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// ------------------------------------------------------------- Trabalho

@DataClassName('WorkContractRow')
class WorkContracts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => text().withDefault(const Constant('Estágio'))();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime().nullable()();
  IntColumn get weeklyMinutes => integer()();

  /// Dias de trabalho (JSON [1..7]) e horário previsto (HH:mm).
  TextColumn get workdays => text().withDefault(const Constant('[1,2,3,4,5]'))();
  TextColumn get startTime => text().withDefault(const Constant('08:00'))();
  TextColumn get endTime => text().withDefault(const Constant('14:00'))();
  IntColumn get breakMinutes => integer().withDefault(const Constant(0))();
  TextColumn get compensationRules => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PunchRow')
@TableIndex(name: 'idx_punches_at', columns: {#at})
class Punches extends Table {
  TextColumn get id => text()();
  DateTimeColumn get at => dateTime()();
  TextColumn get type => text()(); // PunchType.name
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Histórico de correções manuais (o registro original nunca se perde).
@DataClassName('PunchRevision')
class PunchRevisions extends Table {
  TextColumn get id => text()();
  TextColumn get punchId => text()();
  DateTimeColumn get oldAt => dateTime().nullable()();
  DateTimeColumn get newAt => dateTime().nullable()();
  TextColumn get oldType => text().nullable()();
  TextColumn get newType => text().nullable()();
  TextColumn get reason => text().withDefault(const Constant(''))();
  DateTimeColumn get changedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('WorkExceptionRow')
class WorkExceptions extends Table {
  TextColumn get id => text()();
  DateTimeColumn get date => dateTime()();
  TextColumn get kind => text()(); // WorkExceptionKind.name
  IntColumn get expectedOverride => integer().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ------------------------------------------------------------- Igreja

@DataClassName('PrayerSubjectRow')
class PrayerSubjects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get category => text().withDefault(const Constant('Família'))();
  TextColumn get groupName => text().withDefault(const Constant(''))();
  TextColumn get requests => text().withDefault(const Constant(''))();
  IntColumn get timesPerWeek => integer().withDefault(const Constant(1))();

  /// Dias fixos (JSON). Vazio = distribuição automática.
  TextColumn get fixedWeekdays => text().withDefault(const Constant('[]'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PrayerLogRow')
class PrayerLog extends Table {
  TextColumn get id => text()();
  DateTimeColumn get date => dateTime()();
  TextColumn get subjectId => text()();
  DateTimeColumn get doneAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {date, subjectId}
      ];
}

/// Acompanhamento de momentos devocionais (ocorrência realizada).
@DataClassName('DevotionalLogRow')
class DevotionalLog extends Table {
  TextColumn get id => text()();
  TextColumn get eventId => text()();
  DateTimeColumn get occurrenceStart => dateTime()();
  DateTimeColumn get doneAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {eventId, occurrenceStart}
      ];
}

/// Pessoas da EBD (professores, colaboradores) e turmas.
@DataClassName('EbdPerson')
class EbdPeople extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get role => text().withDefault(const Constant('Professor'))();
  TextColumn get classGroup => text().withDefault(const Constant(''))();
  TextColumn get contact => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Reuniões (EBD ou outras) com decisões e observações.
@DataClassName('Meeting')
class Meetings extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().nullable()();
  TextColumn get title => text()();
  DateTimeColumn get startAt => dateTime()();
  DateTimeColumn get endAt => dateTime()();
  TextColumn get location => text().withDefault(const Constant(''))();
  TextColumn get decisions => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get eventId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// ------------------------------------------------------------- Convites

@DataClassName('Invite')
class Invites extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get location => text().withDefault(const Constant(''))();
  TextColumn get participants => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get area => text().withDefault(const Constant('pessoal'))();
  DateTimeColumn get startAt => dateTime()();
  DateTimeColumn get endAt => dateTime()();
  TextColumn get status => text().withDefault(const Constant('recebido'))();
  DateTimeColumn get receivedAt => dateTime()();
  IntColumn get remindersSent => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastReminderAt => dateTime().nullable()();
  TextColumn get eventId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// ------------------------------------------------------------- Exercícios

@DataClassName('WorkoutRoutine')
class WorkoutRoutines extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get modality => text()(); // Musculação, Corrida, Jiu-jitsu…
  TextColumn get exerciseType => text().withDefault(const Constant(''))();
  TextColumn get weekdays => text().withDefault(const Constant('[]'))();
  TextColumn get startTime => text().withDefault(const Constant('18:00'))();
  IntColumn get durationMinutes => integer().withDefault(const Constant(60))();
  TextColumn get goal => text().withDefault(const Constant(''))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('WorkoutLog')
class WorkoutLogs extends Table {
  TextColumn get id => text()();
  TextColumn get routineId => text().nullable()();
  DateTimeColumn get date => dateTime()();
  TextColumn get modality => text()();
  IntColumn get durationMinutes => integer()();
  TextColumn get exercises => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('realizado'))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ------------------------------------------------------------- Finanças

@DataClassName('FinTransaction')
class FinTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get kind => text()(); // receita | despesa
  TextColumn get description => text()();
  IntColumn get amountCents => integer()();
  TextColumn get category => text().withDefault(const Constant('Outros'))();
  DateTimeColumn get date => dateTime()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  BoolColumn get paid => boolean().withDefault(const Constant(true))();
  TextColumn get recurringId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('FinRecurring')
class FinRecurrings extends Table {
  TextColumn get id => text()();
  TextColumn get kind => text()();
  TextColumn get description => text()();
  IntColumn get amountCents => integer()();
  TextColumn get category => text().withDefault(const Constant('Contas'))();
  IntColumn get dayOfMonth => integer().withDefault(const Constant(10))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('FinGoal')
class FinGoals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get targetCents => integer()();
  IntColumn get savedCents => integer().withDefault(const Constant(0))();
  DateTimeColumn get deadline => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
