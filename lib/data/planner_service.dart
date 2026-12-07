import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'academic_repository.dart';
import 'event_repository.dart';
import 'settings_repository.dart';
import 'task_repository.dart';

const _uuid = Uuid();

enum ActionKind { adicionar, mover, manter, remover }

/// Ação de uma proposta, editável pelo usuário antes da aprovação
/// ("ajustar manualmente": incluir/excluir e alterar o horário).
class ProposalAction {
  ProposalAction({
    required this.kind,
    required this.itemId,
    required this.title,
    required this.area,
    this.interval,
    this.previous,
    this.reasons = const [],
    this.include = true,
  });

  final ActionKind kind;
  final String itemId;
  final String title;
  final LifeArea area;

  /// Novo horário (adicionar/mover) ou horário mantido (manter).
  TimeInterval? interval;

  /// Bloco existente afetado (mover/manter/remover).
  final ExistingBlock? previous;
  final List<String> reasons;
  bool include;
  bool adjustedManually = false;
}

class PlanDraft {
  PlanDraft({
    required this.runId,
    required this.actions,
    required this.unplaced,
    required this.justification,
    required this.log,
    required this.fixedBusy,
    required this.createdAt,
    this.studyIds = const {},
  });

  /// Itens que são planos de estudo (os demais são tarefas).
  final Set<String> studyIds;
  final String runId;
  final List<ProposalAction> actions;
  final List<UnplacedItem> unplaced;
  final List<String> justification;
  final List<String> log;

  /// Compromissos fixos considerados (para detectar conflitos de ajustes).
  final List<ScheduledItem> fixedBusy;
  final DateTime createdAt;

  Iterable<ProposalAction> of(ActionKind k) => actions.where((a) => a.kind == k);

  bool get hasChanges =>
      actions.any((a) => a.include && a.kind != ActionKind.manter);

  /// Conflitos entre as ações incluídas e a agenda / entre si.
  List<Conflict> conflicts() {
    final proposed = [
      for (final a in actions)
        if (a.include && a.kind != ActionKind.remover && a.interval != null)
          ScheduledItem(
              id: '${a.itemId}@${a.interval!.start.toIso8601String()}',
              title: a.title,
              interval: a.interval!)
    ];
    return [
      for (final p in proposed) ...ConflictDetector.against(p, fixedBusy),
      ...ConflictDetector.allPairs(proposed),
    ];
  }
}

/// Integra o motor de planejamento (núcleo) com o banco e o calendário.
class PlannerService {
  PlannerService(this._db, this._events, this._tasks, [AcademicRepository? academic])
      : _academic = academic ?? AcademicRepository(_db, _events, _tasks);
  final AppDatabase _db;
  final EventRepository _events;
  final TaskRepository _tasks;
  final AcademicRepository _academic;

  static const defaultHorizonDays = 14;

  /// Converte tarefas em itens planejáveis.
  /// * restante = estimado − realizado;
  /// * sem prazo → horizonte padrão de 14 dias (registrado na justificativa).
  List<PlanningItem> itemsFromTasks(List<Task> tasks, DateTime now) => [
        for (final t in tasks)
          if ((t.estimatedMinutes ?? 0) > t.spentMinutes)
            PlanningItem(
              id: t.id,
              title: t.title,
              area: LifeArea.fromName(t.area),
              remainingMinutes: t.estimatedMinutes! - t.spentMinutes,
              deadline: t.deadline ??
                  dateOnly(now).add(const Duration(days: defaultHorizonDays)),
              earliestStart: t.startDate,
              priority: Priority.fromName(t.priority),
              difficulty: t.difficulty.clamp(1, 5),
            )
      ];

  Stream<List<PlannerBlockRow>> watchBlocks() => (_db.select(_db.plannerBlocks)
        ..orderBy([(b) => OrderingTerm(expression: b.startAt)]))
      .watch();

  /// Gera uma proposta (planejamento novo ou reorganização) para as tarefas.
  /// Nada é gravado aqui.
  /// Planos de estudo → itens planejáveis (Etapa 5).
  /// Prioridade acadêmica (seção 14.4): proximidade da avaliação (prazo),
  /// peso da avaliação, dificuldade, quantidade de conteúdo e horas
  /// necessárias (carga restante) e tempo já estudado (abate do restante).
  Future<List<PlanningItem>> itemsFromPlans(List<StudyPlan> plans) async {
    final studied = await _academic.studiedByPlan();
    final discs = {
      for (final d in await _db.select(_db.disciplines).get()) d.id: d.name
    };
    return [
      for (final p in plans)
        if (p.status == 'ativo' && p.requiredMinutes > (studied[p.id] ?? 0))
          PlanningItem(
            id: p.id,
            title: 'Estudo: ${p.content}${discs[p.disciplineId] == null ? '' : ' — ${discs[p.disciplineId]}'}',
            area: LifeArea.faculdade,
            remainingMinutes: p.requiredMinutes - (studied[p.id] ?? 0),
            deadline: p.deadline,
            priority: Priority.fromName(p.priority),
            difficulty: p.difficulty.clamp(1, 5),
            weight: p.weight.clamp(0.0, 1.0),
            minSessionMinutes: p.minSessionMinutes,
            maxSessionMinutes: p.maxSessionMinutes,
            allowedWeekdays: planWeekdays(p),
          )
    ];
  }

  Future<PlanDraft> propose({
    required List<String> taskIds,
    List<String> planIds = const [],
    required AppSettingsData settings,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final tasks = await _tasks.byIds(taskIds);
    final plans = await _academic.plansByIds(planIds);
    final items = [...itemsFromTasks(tasks, at), ...await itemsFromPlans(plans)];
    final ids = {...taskIds, ...planIds};
    final allIds = ids.toList();
    LifeArea areaOf(String id) => planIds.contains(id)
        ? LifeArea.faculdade
        : LifeArea.fromName(tasks.where((t) => t.id == id).map((t) => t.area).firstOrNull);

    final blockRows = await (_db.select(_db.plannerBlocks)
          ..where((b) => b.itemId.isIn(allIds)))
        .get();
    final existing = [
      for (final b in blockRows)
        ExistingBlock(
          id: b.id,
          itemId: b.itemId,
          title: b.title,
          interval: TimeInterval(b.startAt, b.endAt),
          state: BlockState.values.byName(b.state),
        )
    ];

    final horizon = items.isEmpty
        ? at.add(const Duration(days: 1))
        : items.map((i) => i.deadline).reduce((a, b) => a.isAfter(b) ? a : b);
    final entries = await _events.entriesBetween(at, horizon);
    final fixed = entries
        .where((e) =>
            e.blocksTime &&
            !(e.sourceType == 'planejador' && ids.contains(e.sourceId)))
        .toList();

    final replan = Replanner(settings.planner).replan(
      items: items,
      existing: existing,
      fixedBusy: fixed.map((e) => e.interval),
      availability: settings.availability,
      restPeriods: settings.restPeriods,
      now: at,
    );

    final justification = [
      ...replan.justification,
      for (final t in tasks)
        if (t.deadline == null && (t.estimatedMinutes ?? 0) > t.spentMinutes)
          '"${t.title}" não tem prazo: considerado o horizonte padrão de '
              '$defaultHorizonDays dias.',
      for (final t in tasks)
        if ((t.estimatedMinutes ?? 0) <= t.spentMinutes)
          '"${t.title}" não tem tempo restante estimado e foi ignorada.',
    ];

    for (final p in plans) {
      if (!items.any((i) => i.id == p.id)) {
        justification.add('Plano "${p.content}" já tem todas as horas estudadas.');
      }
    }

    return PlanDraft(
      runId: _uuid.v4(),
      studyIds: planIds.toSet(),
      createdAt: at,
      unplaced: replan.unplaced,
      justification: justification,
      log: replan.log,
      fixedBusy: [for (final e in fixed) e.toScheduled()],
      actions: [
        for (final b in replan.added)
          ProposalAction(
              kind: ActionKind.adicionar,
              itemId: b.itemId,
              title: b.title,
              area: b.area,
              interval: b.interval,
              reasons: b.reasons),
        for (final m in replan.moved)
          ProposalAction(
              kind: ActionKind.mover,
              itemId: m.to.itemId,
              title: m.to.title,
              area: m.to.area,
              interval: m.to.interval,
              previous: m.from,
              reasons: m.to.reasons),
        for (final k in replan.unchanged)
          ProposalAction(
              kind: ActionKind.manter,
              itemId: k.itemId,
              title: k.title,
              area: areaOf(k.itemId),
              interval: k.interval,
              previous: k),
        for (final r in replan.removed)
          ProposalAction(
              kind: ActionKind.remover,
              itemId: r.itemId,
              title: r.title,
              area: areaOf(r.itemId),
              interval: r.interval,
              previous: r),
      ],
    );
  }

  /// Aplica as ações incluídas da proposta (após aprovação explícita).
  Future<void> approve(PlanDraft draft, {int reminderMinutes = 10}) async {
    final now = DateTime.now();
    final tasks = {
      for (final t in await _tasks.byIds(draft.actions.map((a) => a.itemId)))
        t.id: t
    };
    final applied = <Map<String, Object?>>[];

    await _db.transaction(() async {
      for (final a in draft.actions.where((a) => a.include)) {
        switch (a.kind) {
          case ActionKind.adicionar:
            final iv = a.interval!;
            final task = tasks[a.itemId];
            final area = task == null ? a.area : LifeArea.fromName(task.area);
            final eventId = await _events.create(EventDraft(
              title: a.title,
              area: area,
              start: iv.start,
              end: iv.end,
              description: 'Bloco criado pelo planejador.',
              reminders: [reminderMinutes],
              sourceType: 'planejador',
              sourceId: a.itemId,
            ));
            await _db.into(_db.plannerBlocks).insert(PlannerBlocksCompanion.insert(
                  id: _uuid.v4(),
                  itemType: Value(draft.studyIds.contains(a.itemId) ? 'estudo' : 'tarefa'),
                  itemId: a.itemId,
                  eventId: Value(eventId),
                  title: a.title,
                  area: area.name,
                  startAt: iv.start,
                  endAt: iv.end,
                  reasons: Value(jsonEncode([
                    ...a.reasons,
                    if (a.adjustedManually) 'Horário ajustado manualmente.'
                  ])),
                  runId: Value(draft.runId),
                  createdAt: now,
                  updatedAt: now,
                ));
          case ActionKind.mover:
            final iv = a.interval!;
            final row = await (_db.select(_db.plannerBlocks)
                  ..where((b) => b.id.equals(a.previous!.id)))
                .getSingleOrNull();
            if (row == null) break;
            if (row.eventId != null) await _events.moveSingle(row.eventId!, iv);
            await (_db.update(_db.plannerBlocks)
                  ..where((b) => b.id.equals(row.id)))
                .write(PlannerBlocksCompanion(
              startAt: Value(iv.start),
              endAt: Value(iv.end),
              state: const Value('planejado'),
              reasons: Value(jsonEncode([
                ...a.reasons,
                if (a.adjustedManually) 'Horário ajustado manualmente.'
              ])),
              runId: Value(draft.runId),
              updatedAt: Value(now),
            ));
          case ActionKind.remover:
            final row = await (_db.select(_db.plannerBlocks)
                  ..where((b) => b.id.equals(a.previous!.id)))
                .getSingleOrNull();
            if (row == null) break;
            if (row.eventId != null) await _events.deleteSeries(row.eventId!);
            await (_db.delete(_db.plannerBlocks)
                  ..where((b) => b.id.equals(row.id)))
                .go();
          case ActionKind.manter:
            break;
        }
        applied.add({
          'acao': a.kind.name,
          'item': a.title,
          if (a.interval != null) 'inicio': a.interval!.start.toIso8601String(),
          if (a.interval != null) 'fim': a.interval!.end.toIso8601String(),
          'ajustado': a.adjustedManually,
        });
      }
      await _recordRun(draft, 'aprovado', applied);
    });
  }

  Future<void> reject(PlanDraft draft) =>
      _recordRun(draft, 'rejeitado', const []);

  Future<void> _recordRun(
      PlanDraft draft, String decision, List<Map<String, Object?>> applied) =>
      _db.into(_db.plannerRuns).insert(PlannerRunsCompanion.insert(
            id: draft.runId,
            createdAt: DateTime.now(),
            kind: draft.actions.any((a) => a.previous != null)
                ? 'reorganizacao'
                : 'planejamento',
            decision: decision,
            summary: jsonEncode({
              'justificativa': draft.justification,
              'registro': draft.log,
              'semEspaco': [
                for (final u in draft.unplaced)
                  {'item': u.title, 'faltam': u.missingMinutes, 'motivo': u.reason}
              ],
              'acoes': applied,
            }),
          ));

  /// Marca um bloco passado como realizado: soma o tempo à tarefa ou, se
  /// for um bloco de estudo, registra a sessão de estudo do plano.
  Future<void> markDone(PlannerBlockRow block) async {
    await _db.transaction(() async {
      await (_db.update(_db.plannerBlocks)..where((b) => b.id.equals(block.id)))
          .write(PlannerBlocksCompanion(
              state: const Value('concluido'), updatedAt: Value(DateTime.now())));
      if (block.eventId != null) {
        await _events.setStatus(block.eventId!, EventStatus.realizado);
      }
      if (block.itemType == 'estudo') {
        final plan = (await _academic.plansByIds([block.itemId])).firstOrNull;
        await _academic.addStudySession(
          disciplineId: plan?.disciplineId,
          planId: block.itemId,
          start: block.startAt,
          end: block.endAt,
          content: plan?.content ?? block.title,
          notes: 'Sessão planejada pelo Planejador.',
        );
      } else {
        await _tasks.addSpentMinutes(
            block.itemId, block.endAt.difference(block.startAt).inMinutes);
      }
    });
  }

  /// Itens (tarefas e planos) que têm blocos e ainda precisam de tempo —
  /// usados pela reorganização automática da semana.
  Future<({List<String> taskIds, List<String> planIds})> reorganizableItems() async {
    final blocks = await _db.select(_db.plannerBlocks).get();
    final plans = <String>{}, tasks = <String>{};
    for (final b in blocks) {
      (b.itemType == 'estudo' ? plans : tasks).add(b.itemId);
    }
    final activePlans = await _academic.plansByIds(plans);
    return (
      taskIds: tasks.toList(),
      planIds: [for (final p in activePlans) if (p.deletedAt == null && p.status == 'ativo') p.id],
    );
  }

  /// Marca um bloco como não realizado (libera o horário na agenda).
  Future<void> markMissed(PlannerBlockRow block) async {
    await _db.transaction(() async {
      await (_db.update(_db.plannerBlocks)..where((b) => b.id.equals(block.id)))
          .write(PlannerBlocksCompanion(
              state: const Value('perdido'), updatedAt: Value(DateTime.now())));
      if (block.eventId != null) {
        await _events.setStatus(block.eventId!, EventStatus.cancelado);
      }
    });
  }

  Stream<List<PlannerRun>> watchRuns() => (_db.select(_db.plannerRuns)
        ..orderBy([
          (r) => OrderingTerm(expression: r.createdAt, mode: OrderingMode.desc)
        ])
        ..limit(30))
      .watch();
}
