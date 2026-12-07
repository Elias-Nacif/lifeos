import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import 'module_tables.dart';


part 'database.g.dart';

// ---------------------------------------------------------------------------
// Convenções
// * Identificadores TEXT estáveis (UUID v4) — necessários para sincronização.
// * Enums gravados pelo `name` (texto), nunca pelo índice.
// * Exclusão lógica (`deletedAt`) em entidades sincronizáveis.
// * `createdAt`/`updatedAt` em todas as entidades do usuário.
// * Toda alteração de esquema = novo `schemaVersion` + passo em `_migrateStep`.
// ---------------------------------------------------------------------------

@DataClassName('SettingRow')
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key};
}

@DataClassName('CalendarEvent')
@TableIndex(name: 'idx_events_start', columns: {#startAt})
@TableIndex(name: 'idx_events_source', columns: {#sourceType, #sourceId})
class CalendarEvents extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get area => text()();
  TextColumn get location => text().withDefault(const Constant(''))();
  TextColumn get participants => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get startAt => dateTime()();
  DateTimeColumn get endAt => dateTime()();
  BoolColumn get allDay => boolean().withDefault(const Constant(false))();

  /// Regra de recorrência em JSON (`RecurrenceRule.toJson`), ou nulo.
  TextColumn get recurrence => text().nullable()();

  /// Lembretes em minutos antes do início, JSON (ex.: "[15, 60]").
  TextColumn get reminders => text().withDefault(const Constant('[15]'))();
  TextColumn get status => text().withDefault(const Constant('confirmado'))();

  /// Origem: manual, planejador, aula, trabalho, convite, treino…
  TextColumn get sourceType => text().withDefault(const Constant('manual'))();
  TextColumn get sourceId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('EventExceptionRow')
class EventExceptions extends Table {
  TextColumn get id => text()();
  TextColumn get eventId => text()();
  DateTimeColumn get originalStart => dateTime()();
  BoolColumn get cancelled => boolean().withDefault(const Constant(false))();
  DateTimeColumn get newStart => dateTime().nullable()();
  DateTimeColumn get newEnd => dateTime().nullable()();
  TextColumn get title => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {eventId, originalStart}
      ];
}

@DataClassName('Project')
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get area => text()();
  DateTimeColumn get startDate => dateTime().nullable()();
  DateTimeColumn get deadline => dateTime().nullable()();
  TextColumn get owners => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Task')
@TableIndex(name: 'idx_tasks_deadline', columns: {#deadline})
class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withLength(min: 1, max: 300)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get area => text()();
  TextColumn get category => text().withDefault(const Constant(''))();
  TextColumn get priority => text().withDefault(const Constant('normal'))();
  DateTimeColumn get deadline => dateTime().nullable()();
  DateTimeColumn get startDate => dateTime().nullable()();
  IntColumn get estimatedMinutes => integer().nullable()();
  IntColumn get spentMinutes => integer().withDefault(const Constant(0))();
  IntColumn get difficulty => integer().withDefault(const Constant(3))();
  TextColumn get status => text().withDefault(const Constant('naoIniciada'))();
  TextColumn get projectId => text().nullable()();

  /// Responsável (ex.: tarefas de projetos da EBD). Schema v2.
  TextColumn get assignee => text().withDefault(const Constant(''))();

  /// Subtarefas são tarefas com `parentId`.
  TextColumn get parentId => text().nullable()();

  /// Caminhos de arquivos anexos (JSON).
  TextColumn get attachments => text().withDefault(const Constant('[]'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get recurrence => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Blocos de tempo criados pelo planejador (após aprovação).
@DataClassName('PlannerBlockRow')
class PlannerBlocks extends Table {
  TextColumn get id => text()();
  TextColumn get itemType => text().withDefault(const Constant('tarefa'))();
  TextColumn get itemId => text()();
  TextColumn get eventId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get area => text()();
  DateTimeColumn get startAt => dateTime()();
  DateTimeColumn get endAt => dateTime()();

  /// `BlockState.name`: planejado, concluido, perdido, fixado.
  TextColumn get state => text().withDefault(const Constant('planejado'))();

  /// Justificativas do algoritmo (JSON, lista de textos).
  TextColumn get reasons => text().withDefault(const Constant('[]'))();
  TextColumn get runId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Histórico de execuções do planejador (transparência e auditoria).
@DataClassName('PlannerRun')
class PlannerRuns extends Table {
  TextColumn get id => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get kind => text()();
  TextColumn get decision => text()();

  /// JSON com justificativas, registro do algoritmo e ações aplicadas.
  TextColumn get summary => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Notificações já disparadas (garante que não haja duplicatas).
@DataClassName('SentNotification')
class SentNotifications extends Table {
  TextColumn get key => text()();
  DateTimeColumn get sentAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Registro de alterações para a futura sincronização incremental.
@DataClassName('ChangeLogEntry')
class ChangeLog extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get entity => text()();
  TextColumn get entityId => text()();
  TextColumn get op => text()();
  DateTimeColumn get at => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();
}

@DriftDatabase(tables: [
  AppSettings,
  CalendarEvents,
  EventExceptions,
  Projects,
  Tasks,
  PlannerBlocks,
  PlannerRuns,
  SentNotifications,
  ChangeLog,
  // v2 — Etapa 4
  Terms,
  Disciplines,
  ClassSlots,
  Assessments,
  AttendanceRecords,
  StudySessions,
  WorkContracts,
  Punches,
  PunchRevisions,
  WorkExceptions,
  PrayerSubjects,
  PrayerLog,
  DevotionalLog,
  EbdPeople,
  Meetings,
  Invites,
  WorkoutRoutines,
  WorkoutLogs,
  FinTransactions,
  FinRecurrings,
  FinGoals,
  // v3 — Etapa 5
  StudyPlans,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  static const currentSchemaVersion = 3;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          // Migrações incrementais: cada versão sobe um degrau por vez,
          // preservando os dados existentes.
          for (var v = from; v < to; v++) {
            await _migrateStep(m, v);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Future<void> _migrateStep(Migrator m, int fromVersion) async {
    switch (fromVersion) {
      case 1:
        // v1 → v2 (Etapa 4): novas tabelas dos módulos + responsável em tarefas.
        await m.addColumn(tasks, tasks.assignee);
        for (final t in <TableInfo<Table, dynamic>>[
          terms, disciplines, classSlots, assessments, attendanceRecords,
          studySessions, workContracts, punches, punchRevisions,
          workExceptions, prayerSubjects, prayerLog, devotionalLog, ebdPeople,
          meetings, invites, workoutRoutines, workoutLogs, finTransactions,
          finRecurrings, finGoals,
        ]) {
          await m.createTable(t);
        }
        await m.createIndex(Index('idx_punches_at',
            'CREATE INDEX IF NOT EXISTS idx_punches_at ON punches (at)'));
      case 2:
        // v2 → v3 (Etapa 5): planos de estudo e vínculo sessão → plano.
        await m.createTable(studyPlans);
        // Quem veio da v1 já criou study_sessions com a definição atual.
        if (!await _hasColumn('study_sessions', 'plan_id')) {
          await m.addColumn(studySessions, studySessions.planId);
        }
      default:
        break;
    }
  }

  Future<bool> _hasColumn(String table, String column) async {
    final rows = await customSelect('PRAGMA table_info($table)').get();
    return rows.any((r) => r.data['name'] == column);
  }

  /// Registra uma alteração para a sincronização futura.
  Future<void> logChange(String entity, String entityId, String op) =>
      into(changeLog).insert(ChangeLogCompanion.insert(
          entity: entity, entityId: entityId, op: op, at: DateTime.now()));

  /// Alterações ainda não sincronizadas (base para a sincronização futura).
  Future<int> pendingChangesCount() async {
    final r = await customSelect('SELECT count(*) AS n FROM change_log WHERE synced = 0').getSingle();
    return r.data['n'] as int;
  }

  /// Verificação de integridade do SQLite ("ok" quando íntegro).
  Future<String> integrityCheck() async {
    final rows = await customSelect('PRAGMA integrity_check').get();
    return rows.map((r) => r.data.values.first.toString()).join('; ');
  }

  /// Cópia consistente do banco aberto para [path] (SQLite `VACUUM INTO`).
  Future<void> backupTo(String path) =>
      customStatement('VACUUM INTO ?', [path]);

  static QueryExecutor _openConnection() => driftDatabase(
        name: 'lifeos',
        native: const DriftNativeOptions(
          databaseDirectory: getApplicationSupportDirectory,
        ),
      );
}
