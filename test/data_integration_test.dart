// Testes de integração entre banco, repositórios, planejador e calendário.
// Usam SQLite em memória (ver docs/INSTALACAO.md caso o Windows peça sqlite3.dll).
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lifeos/data/database.dart';
import 'package:lifeos/data/event_repository.dart';
import 'package:lifeos/data/planner_service.dart';
import 'package:lifeos/data/settings_repository.dart';
import 'package:lifeos/data/task_repository.dart';
import 'package:lifeos/services/notification_service.dart';
import 'package:lifeos/services/reminder_scheduler.dart';
import 'package:lifeos_core/lifeos_core.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() => initializeDateFormatting('pt_BR'));
  late AppDatabase db;
  late EventRepository events;
  late TaskRepository tasks;
  late PlannerService planner;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    events = EventRepository(db);
    tasks = TaskRepository(db);
    planner = PlannerService(db, events, tasks);
  });
  tearDown(() => db.close());

  // Segunda-feira, 02/03/2026.
  final mon = DateTime(2026, 3, 2);

  test('banco abre íntegro na versão atual do esquema', () async {
    expect(db.schemaVersion, 3);
    expect(await db.integrityCheck(), 'ok');
  });

  test('evento recorrente aparece no calendário central', () async {
    await events.create(EventDraft(
      title: 'Aula de Otimização',
      area: LifeArea.faculdade,
      start: DateTime(2026, 3, 2, 8),
      end: DateTime(2026, 3, 2, 10),
      rule: RecurrenceRule.weekly(
          weekdays: {DateTime.monday, DateTime.wednesday}),
    ));
    final week = await events.entriesBetween(mon, addDays(mon, 7));
    expect(week.length, 2);
    expect(week.every((e) => e.area == LifeArea.faculdade), isTrue);
  });

  test('editar somente uma ocorrência e excluir outra', () async {
    await events.create(EventDraft(
      title: 'Devocional',
      area: LifeArea.devocional,
      start: DateTime(2026, 3, 2, 6),
      end: DateTime(2026, 3, 2, 6, 30),
      rule: RecurrenceRule.daily(count: 5),
    ));
    var list = await events.entriesBetween(mon, addDays(mon, 7));
    expect(list.length, 5);

    await events.updateOccurrence(
      entry: list[1],
      draft: EventDraft(
          title: 'Devocional',
          area: LifeArea.devocional,
          start: DateTime(2026, 3, 3, 7),
          end: DateTime(2026, 3, 3, 7, 30)),
      scope: EditScope.onlyThis,
    );
    await events.deleteOccurrence(list[2], EditScope.onlyThis);

    list = await events.entriesBetween(mon, addDays(mon, 7));
    expect(list.length, 4);
    expect(list[1].interval.start, DateTime(2026, 3, 3, 7));
  });

  test('esta e as seguintes divide a série', () async {
    await events.create(EventDraft(
      title: 'Estudo',
      area: LifeArea.faculdade,
      start: DateTime(2026, 3, 2, 19),
      end: DateTime(2026, 3, 2, 20),
      rule: RecurrenceRule.daily(count: 6),
    ));
    final list = await events.entriesBetween(mon, addDays(mon, 7));
    final fourth = list[3];
    await events.updateOccurrence(
      entry: fourth,
      draft: EventDraft(
          title: 'Estudo (novo horário)',
          area: LifeArea.faculdade,
          start: DateTime(2026, 3, 5, 21),
          end: DateTime(2026, 3, 5, 22),
          rule: RecurrenceRule.daily(count: 6)),
      scope: EditScope.thisAndFollowing,
    );
    final after = await events.entriesBetween(mon, addDays(mon, 7));
    expect(after.length, 6);
    expect(after.where((e) => e.title == 'Estudo').length, 3);
    expect(after.where((e) => e.title == 'Estudo (novo horário)').length, 3);
  });

  test('conflitos são detectados antes de salvar', () async {
    await events.create(EventDraft(
      title: 'Reunião EBD',
      area: LifeArea.igreja,
      start: DateTime(2026, 3, 2, 19),
      end: DateTime(2026, 3, 2, 21),
    ));
    final c = await events.conflictsFor(EventDraft(
      title: 'Jantar',
      area: LifeArea.pessoal,
      start: DateTime(2026, 3, 2, 20),
      end: DateTime(2026, 3, 2, 22),
    ));
    expect(c.single.overlap.minutes, 60);
  });

  test('tarefa recorrente gera a próxima ao ser concluída', () async {
    final id = await tasks.create(TaskDraft(
      title: 'Lista semanal',
      area: LifeArea.faculdade,
      deadline: DateTime(2026, 3, 6, 23, 59),
      rule: RecurrenceRule.weekly(),
    ));
    await tasks.setStatus(id, TaskStatus.concluida);
    final all = await tasks.watchAll().first;
    expect(all.length, 2);
    expect(all.any((t) => t.deadline == DateTime(2026, 3, 13, 23, 59)), isTrue);
  });

  test('planejador: proposta só altera a agenda após aprovação', () async {
    final id = await tasks.create(TaskDraft(
      title: 'Trabalho de Otimização',
      area: LifeArea.faculdade,
      estimatedMinutes: 120,
      deadline: DateTime(2026, 3, 6, 18),
      priority: Priority.alta,
    ));
    final settings = AppSettingsData.defaults();
    final draft = await planner.propose(
        taskIds: [id], settings: settings, now: DateTime(2026, 3, 2, 7));
    expect(draft.of(ActionKind.adicionar), isNotEmpty);

    // Ainda nada na agenda.
    expect(await events.entriesBetween(mon, addDays(mon, 7)), isEmpty);

    await planner.approve(draft);
    final week = await events.entriesBetween(mon, addDays(mon, 7));
    expect(week, isNotEmpty);
    expect(week.every((e) => e.sourceType == 'planejador'), isTrue);
    expect(week.fold<int>(0, (s, e) => s + e.interval.minutes), 120);

    final blocks = await planner.watchBlocks().first;
    expect(blocks.length, week.length);
    final runs = await planner.watchRuns().first;
    expect(runs.single.decision, 'aprovado');
  });

  test('planejador: rejeitar não altera nada', () async {
    final id = await tasks.create(TaskDraft(
      title: 'Leitura',
      area: LifeArea.pessoal,
      estimatedMinutes: 60,
      deadline: DateTime(2026, 3, 4),
    ));
    final draft = await planner.propose(
        taskIds: [id],
        settings: AppSettingsData.defaults(),
        now: DateTime(2026, 3, 2, 7));
    await planner.reject(draft);
    expect(await events.entriesBetween(mon, addDays(mon, 7)), isEmpty);
    expect((await planner.watchRuns().first).single.decision, 'rejeitado');
  });

  test('bloco realizado soma tempo à tarefa', () async {
    final id = await tasks.create(TaskDraft(
      title: 'Projeto',
      area: LifeArea.trabalho,
      estimatedMinutes: 60,
      deadline: DateTime(2026, 3, 4),
    ));
    final draft = await planner.propose(
        taskIds: [id],
        settings: AppSettingsData.defaults(),
        now: DateTime(2026, 3, 2, 7));
    await planner.approve(draft);
    final block = (await planner.watchBlocks().first).first;
    await planner.markDone(block);
    final t = await tasks.byId(id);
    expect(t!.spentMinutes, 60);
  });

  test('configurações persistem', () async {
    final repo = SettingsRepository(db);
    await repo.setFirstWeekday(DateTime.sunday);
    await repo.setPlanner(const PlannerPreferences(bufferMinutes: 20));
    final s = await repo.load();
    expect(s.firstWeekday, DateTime.sunday);
    expect(s.planner.bufferMinutes, 20);
  });

  test('lembretes disparam uma única vez (sem duplicatas)', () async {
    final start = DateTime(2026, 3, 2, 19);
    await events.create(EventDraft(
      title: 'Culto',
      area: LifeArea.igreja,
      start: start,
      end: start.add(const Duration(hours: 2)),
      reminders: const [15],
    ));
    final log = LoggingNotificationService();
    final scheduler = ReminderScheduler(
        db: db,
        events: events,
        settings: SettingsRepository(db),
        notifications: log);
    final at = start.subtract(const Duration(minutes: 14));
    expect(await scheduler.tick(at), 1);
    expect(await scheduler.tick(at.add(const Duration(minutes: 1))), 0);
    expect(log.shown.single, contains('Culto'));
  });

  test('celular: lembretes futuros são agendados no sistema, sem repetir', () async {
    final start = DateTime(2026, 3, 4, 19);
    await events.create(EventDraft(
      title: 'Culto',
      area: LifeArea.igreja,
      start: start,
      end: start.add(const Duration(hours: 2)),
      reminders: const [30],
    ));
    final log = LoggingNotificationService(scheduling: true);
    final scheduler = ReminderScheduler(
        db: db,
        events: events,
        settings: SettingsRepository(db),
        notifications: log);
    final now = DateTime(2026, 3, 2, 8);
    final plan = await scheduler.planAhead(now);
    final culto = plan.where((r) => r.title == 'Culto').toList();
    expect(culto, hasLength(1));
    expect(culto.single.at, start.subtract(const Duration(minutes: 30)));
    // Recalcular gera as mesmas chaves/ids: o sistema substitui, não duplica.
    final again = await scheduler.planAhead(now);
    expect(again.map((r) => r.id).toSet(), plan.map((r) => r.id).toSet());
    expect(await scheduler.reschedule(now), plan.length);
    expect(log.scheduled, hasLength(plan.length));
    // Passado o horário, o lembrete não é mais agendado.
    final later = await scheduler.planAhead(start.subtract(const Duration(minutes: 10)));
    expect(later.where((r) => r.title == 'Culto'), isEmpty);
  });
}
