import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';

const _uuid = Uuid();

class TaskDraft {
  const TaskDraft({
    required this.title,
    required this.area,
    this.description = '',
    this.category = '',
    this.priority = Priority.normal,
    this.deadline,
    this.startDate,
    this.estimatedMinutes,
    this.spentMinutes = 0,
    this.difficulty = 3,
    this.status = TaskStatus.naoIniciada,
    this.projectId,
    this.parentId,
    this.assignee = '',
    this.attachments = const [],
    this.notes = '',
    this.rule,
  });

  factory TaskDraft.fromRow(Task t) => TaskDraft(
        title: t.title,
        area: LifeArea.fromName(t.area),
        description: t.description,
        category: t.category,
        priority: Priority.fromName(t.priority),
        deadline: t.deadline,
        startDate: t.startDate,
        estimatedMinutes: t.estimatedMinutes,
        spentMinutes: t.spentMinutes,
        difficulty: t.difficulty,
        status: TaskStatus.fromName(t.status),
        projectId: t.projectId,
        parentId: t.parentId,
        assignee: t.assignee,
        attachments: decodeStringList(t.attachments),
        notes: t.notes,
        rule: t.recurrence == null
            ? null
            : RecurrenceRule.fromJson(
                jsonDecode(t.recurrence!) as Map<String, dynamic>),
      );

  final String title;
  final LifeArea area;
  final String description;
  final String category;
  final Priority priority;
  final DateTime? deadline;
  final DateTime? startDate;
  final int? estimatedMinutes;
  final int spentMinutes;
  final int difficulty;
  final TaskStatus status;
  final String? projectId;
  final String? parentId;
  final String assignee;
  final List<String> attachments;
  final String notes;
  final RecurrenceRule? rule;

  String? validate() {
    if (title.trim().isEmpty) return 'Informe um nome para a tarefa.';
    if (estimatedMinutes != null && estimatedMinutes! < 0) {
      return 'Tempo estimado inválido.';
    }
    if (startDate != null && deadline != null && deadline!.isBefore(startDate!)) {
      return 'O prazo não pode ser anterior à data de início.';
    }
    return null;
  }
}

List<String> decodeStringList(String raw) {
  try {
    return (jsonDecode(raw) as List<dynamic>).map((e) => e.toString()).toList();
  } catch (_) {
    return const [];
  }
}

class ProjectDraft {
  const ProjectDraft({
    required this.name,
    required this.area,
    this.description = '',
    this.startDate,
    this.deadline,
    this.owners = '',
    this.notes = '',
  });

  factory ProjectDraft.fromRow(Project p) => ProjectDraft(
        name: p.name,
        area: LifeArea.fromName(p.area),
        description: p.description,
        startDate: p.startDate,
        deadline: p.deadline,
        owners: p.owners,
        notes: p.notes,
      );

  final String name;
  final LifeArea area;
  final String description;
  final DateTime? startDate;
  final DateTime? deadline;
  final String owners;
  final String notes;
}

class TaskRepository {
  TaskRepository(this._db);
  final AppDatabase _db;

  Stream<List<Task>> watchAll() => (_db.select(_db.tasks)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([
          (t) => OrderingTerm(expression: t.deadline, nulls: NullsOrder.last),
          (t) => OrderingTerm(expression: t.createdAt),
        ]))
      .watch();

  Future<List<Task>> byIds(Iterable<String> ids) =>
      (_db.select(_db.tasks)..where((t) => t.id.isIn(ids.toList()))).get();

  Future<Task?> byId(String id) =>
      (_db.select(_db.tasks)..where((t) => t.id.equals(id))).getSingleOrNull();

  TasksCompanion _companion(TaskDraft d, DateTime now) => TasksCompanion(
        title: Value(d.title.trim()),
        area: Value(d.area.name),
        description: Value(d.description),
        category: Value(d.category),
        priority: Value(d.priority.name),
        deadline: Value(d.deadline),
        startDate: Value(d.startDate),
        estimatedMinutes: Value(d.estimatedMinutes),
        spentMinutes: Value(d.spentMinutes),
        difficulty: Value(d.difficulty.clamp(1, 5)),
        status: Value(d.status == TaskStatus.atrasada
            ? TaskStatus.naoIniciada.name // "atrasada" é derivado, não gravado
            : d.status.name),
        projectId: Value(d.projectId),
        parentId: Value(d.parentId),
        assignee: Value(d.assignee.trim()),
        attachments: Value(jsonEncode(d.attachments)),
        notes: Value(d.notes),
        recurrence: Value(d.rule == null ? null : jsonEncode(d.rule!.toJson())),
        completedAt: Value(d.status == TaskStatus.concluida ? now : null),
        updatedAt: Value(now),
      );

  Future<String> create(TaskDraft d) async {
    final error = d.validate();
    if (error != null) throw ArgumentError(error);
    final id = _uuid.v4();
    final now = DateTime.now();
    await _db.into(_db.tasks).insert(
        _companion(d, now).copyWith(id: Value(id), createdAt: Value(now)));
    await _db.logChange('task', id, 'insert');
    return id;
  }

  Future<void> update(String id, TaskDraft d) async {
    final error = d.validate();
    if (error != null) throw ArgumentError(error);
    await (_db.update(_db.tasks)..where((t) => t.id.equals(id)))
        .write(_companion(d, DateTime.now()));
    await _db.logChange('task', id, 'update');
  }

  /// Altera o status. Ao concluir uma tarefa recorrente, cria a próxima
  /// ocorrência (com o próximo prazo da regra).
  Future<void> setStatus(String id, TaskStatus status) async {
    final now = DateTime.now();
    await _db.transaction(() async {
      final task = await byId(id);
      if (task == null) return;
      await (_db.update(_db.tasks)..where((t) => t.id.equals(id))).write(
        TasksCompanion(
          status: Value(status.name),
          completedAt: Value(status == TaskStatus.concluida ? now : null),
          updatedAt: Value(now),
        ),
      );
      await _db.logChange('task', id, 'update');
      if (status == TaskStatus.concluida &&
          task.recurrence != null &&
          task.deadline != null) {
        final draft = TaskDraft.fromRow(task);
        final next = draft.rule!
            .occurrences(task.deadline!)
            .skip(1)
            .cast<DateTime?>()
            .firstWhere((_) => true, orElse: () => null);
        if (next != null) {
          await create(TaskDraft(
            title: draft.title,
            area: draft.area,
            description: draft.description,
            category: draft.category,
            priority: draft.priority,
            deadline: next,
            estimatedMinutes: draft.estimatedMinutes,
            difficulty: draft.difficulty,
            projectId: draft.projectId,
            notes: draft.notes,
            rule: draft.rule!.count == null
                ? draft.rule
                : draft.rule!.remainderFrom(task.deadline!, next),
          ));
        }
      }
    });
  }

  Future<void> addSpentMinutes(String id, int minutes) async {
    await _db.customUpdate(
      'UPDATE tasks SET spent_minutes = spent_minutes + ?, updated_at = ? '
      'WHERE id = ?',
      variables: [
        Variable.withInt(minutes),
        Variable.withDateTime(DateTime.now()),
        Variable.withString(id),
      ],
      updates: {_db.tasks},
    );
    await _db.logChange('task', id, 'update');
  }

  Future<void> delete(String id) async {
    final now = DateTime.now();
    await _db.transaction(() async {
      await (_db.update(_db.tasks)
            ..where((t) => t.id.equals(id) | t.parentId.equals(id)))
          .write(TasksCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await _db.logChange('task', id, 'delete');
    });
  }

  // ----------------------------------------------------------- projetos

  Stream<List<Project>> watchProjects() => (_db.select(_db.projects)
        ..where((p) => p.deletedAt.isNull())
        ..orderBy([(p) => OrderingTerm(expression: p.name)]))
      .watch();

  Future<String> createProject(ProjectDraft d) async {
    if (d.name.trim().isEmpty) throw ArgumentError('Informe o nome do projeto.');
    final id = _uuid.v4();
    final now = DateTime.now();
    await _db.into(_db.projects).insert(ProjectsCompanion.insert(
          id: id,
          name: d.name.trim(),
          area: d.area.name,
          description: Value(d.description),
          startDate: Value(d.startDate),
          deadline: Value(d.deadline),
          owners: Value(d.owners),
          notes: Value(d.notes),
          createdAt: now,
          updatedAt: now,
        ));
    await _db.logChange('project', id, 'insert');
    return id;
  }

  Future<void> updateProject(String id, ProjectDraft d) async {
    if (d.name.trim().isEmpty) throw ArgumentError('Informe o nome do projeto.');
    await (_db.update(_db.projects)..where((p) => p.id.equals(id))).write(
      ProjectsCompanion(
        name: Value(d.name.trim()),
        area: Value(d.area.name),
        description: Value(d.description),
        startDate: Value(d.startDate),
        deadline: Value(d.deadline),
        owners: Value(d.owners),
        notes: Value(d.notes),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await _db.logChange('project', id, 'update');
  }

  /// Exclui o projeto; as tarefas permanecem, desvinculadas.
  Future<void> deleteProject(String id) async {
    final now = DateTime.now();
    await _db.transaction(() async {
      await (_db.update(_db.projects)..where((p) => p.id.equals(id))).write(
          ProjectsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await (_db.update(_db.tasks)..where((t) => t.projectId.equals(id)))
          .write(const TasksCompanion(projectId: Value(null)));
      await _db.logChange('project', id, 'delete');
    });
  }
}

/// Progresso de um projeto (fração de tarefas principais concluídas).
double projectProgress(String projectId, List<Task> tasks) {
  final own = tasks.where((t) =>
      t.projectId == projectId &&
      t.parentId == null &&
      t.status != TaskStatus.cancelada.name);
  if (own.isEmpty) return 0;
  final done = own.where((t) => t.status == TaskStatus.concluida.name).length;
  return done / own.length;
}
