// Testes de integração da Etapa 4: cada módulo grava no banco e aparece
// corretamente no calendário central.
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lifeos/data/academic_repository.dart';
import 'package:lifeos/data/church_repository.dart';
import 'package:lifeos/data/database.dart';
import 'package:lifeos/data/event_repository.dart';
import 'package:lifeos/data/finance_repository.dart';
import 'package:lifeos/data/fitness_repository.dart';
import 'package:lifeos/data/invite_repository.dart';
import 'package:lifeos/data/planner_service.dart';
import 'package:lifeos/data/settings_repository.dart';
import 'package:lifeos/data/task_repository.dart';
import 'package:lifeos/data/work_repository.dart';
import 'package:lifeos_core/lifeos_core.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() => initializeDateFormatting('pt_BR'));

  late AppDatabase db;
  late EventRepository events;
  late TaskRepository tasks;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    events = EventRepository(db);
    tasks = TaskRepository(db);
  });
  tearDown(() => db.close());

  final mon = DateTime(2026, 3, 2); // segunda-feira

  group('Faculdade', () {
    test('aulas da grade aparecem no calendário durante o período', () async {
      final repo = AcademicRepository(db, events, tasks);
      final term = await repo.saveTerm(
          name: '2026/1', course: 'Eng. Elétrica', start: mon, end: DateTime(2026, 3, 31));
      final disc = await repo.saveDiscipline(DisciplineDraft(termId: term, name: 'Otimização'));
      final d = (await repo.disciplineById(disc))!;
      await repo.saveSlot(
          disciplineId: d.id,
          weekday: DateTime.wednesday,
          start: const LocalTime(14, 55),
          end: const LocalTime(16, 35));
      final march = await events.entriesBetween(mon, DateTime(2026, 4, 30));
      final aulas = march.where((e) => e.sourceType == 'aula').toList();
      expect(aulas.length, 4); // quartas: 04, 11, 18 e 25/03
      expect(aulas.every((e) => e.interval.start.weekday == DateTime.wednesday), isTrue);
      expect(aulas.last.interval.start.isBefore(DateTime(2026, 4, 1)), isTrue);
      expect(aulas.first.title, 'Aula — Otimização');
    });

    test('avaliação com data vira tarefa e entra no cálculo de notas', () async {
      final repo = AcademicRepository(db, events, tasks);
      final term = await repo.saveTerm(name: 't', course: '', start: mon, end: DateTime(2026, 6, 30));
      final discId = await repo.saveDiscipline(DisciplineDraft(termId: term, name: 'MIP'));
      await repo.saveAssessment(AssessmentDraft(
          disciplineId: discId,
          title: 'Prova 1',
          maxScore: 30,
          score: 24,
          dueDate: DateTime(2026, 3, 20, 10)));
      await repo.saveAssessment(AssessmentDraft(
          disciplineId: discId,
          title: 'Trabalho',
          kind: 'trabalho',
          maxScore: 70,
          estimatedMinutes: 300,
          dueDate: DateTime(2026, 4, 20, 23, 59)));
      final all = await tasks.watchAll().first;
      expect(all.length, 2);
      expect(all.any((t) => t.title.startsWith('Trabalho: Trabalho') && t.estimatedMinutes == 300), isTrue);
      final d = (await repo.disciplineById(discId))!;
      final g = gradeSummaryOf(d, await repo.watchAssessments().first);
      expect(g.accumulated, closeTo(24, 1e-9));
      // Faltam 36 pontos de 70 → 51,4%.
      expect(g.neededFractionOnRemaining, closeTo(36 / 70, 1e-9));
    });

    test('frequência por disciplina', () async {
      final repo = AcademicRepository(db, events, tasks);
      final term = await repo.saveTerm(name: 't', course: '', start: mon, end: DateTime(2026, 6, 30));
      final discId = await repo.saveDiscipline(
          DisciplineDraft(termId: term, name: 'Física', workloadUnits: 60));
      await repo.addAttendance(discId, mon, AttendanceStatus.ausente, 2);
      await repo.addAttendance(discId, addDays(mon, 2), AttendanceStatus.presente, 2);
      final d = (await repo.disciplineById(discId))!;
      final s = attendanceSummaryOf(d, await repo.watchAttendance().first);
      expect(s.countedAbsences, 2);
      expect(s.remainingAllowedAbsences, 13);
    });
  });

  group('Trabalho', () {
    test('ponto, correção com histórico e saldo', () async {
      final repo = WorkRepository(db, events);
      await repo.saveContract(ContractDraft(
        name: 'Estágio',
        type: 'Estágio',
        startDate: DateTime(2026, 1, 1),
        weeklyMinutes: 1800,
        workdays: const {1, 2, 3, 4, 5},
        start: const LocalTime(8),
        end: const LocalTime(15),
      ));
      await repo.punch(PunchType.entrada, at: DateTime(2026, 3, 2, 7, 58));
      await repo.punch(PunchType.saidaIntervalo, at: DateTime(2026, 3, 2, 12, 1));
      final ret = await repo.punch(PunchType.retornoIntervalo, at: DateTime(2026, 3, 2, 13, 2));
      await repo.punch(PunchType.saida, at: DateTime(2026, 3, 2, 15, 1));
      await repo.correctPunch(ret,
          newAt: DateTime(2026, 3, 2, 13, 0),
          newType: PunchType.retornoIntervalo,
          reason: 'Esqueci de bater');
      final s = await repo.summary(mon, mon);
      expect(s.workedMinutes, 364);
      expect(s.expectedMinutes, 360);
      expect(s.balanceMinutes, 4);
      final revs = await repo.watchRevisions().first;
      expect(revs.single.oldAt, DateTime(2026, 3, 2, 13, 2));
    });

    test('novo contrato encerra o anterior e preserva o histórico', () async {
      final repo = WorkRepository(db, events);
      await repo.saveContract(ContractDraft(
        name: 'Estágio',
        type: 'Estágio',
        startDate: DateTime(2026, 1, 1),
        weeklyMinutes: 1800,
        workdays: const {1, 2, 3, 4, 5},
        start: const LocalTime(8),
        end: const LocalTime(15),
      ));
      await repo.saveContract(ContractDraft(
        name: 'Efetivação',
        type: 'CLT',
        startDate: DateTime(2026, 3, 16),
        weeklyMinutes: 2400,
        workdays: const {1, 2, 3, 4, 5},
        start: const LocalTime(8),
        end: const LocalTime(17),
      ));
      final all = await repo.contracts();
      final estagio = all.firstWhere((c) => c.name == 'Estágio');
      expect(estagio.endDate, DateTime(2026, 3, 15));
      final core = all.map(toCoreContract).toList();
      expect(WorkLedger.expectedOn(core, DateTime(2026, 3, 13), null), 360);
      expect(WorkLedger.expectedOn(core, DateTime(2026, 3, 16), null), 480);
      // Expediente no calendário: o do estágio termina em 13/03 (sexta).
      final week = await events.entriesBetween(DateTime(2026, 3, 9), DateTime(2026, 3, 23));
      final exp = week.where((e) => e.sourceType == 'trabalho').toList();
      expect(exp.length, 10);
      expect(exp.where((e) => e.title.contains('Estágio')).length, 5);
    });

    test('feriado cancela o expediente daquele dia na agenda', () async {
      final repo = WorkRepository(db, events);
      await repo.saveContract(ContractDraft(
        name: 'Estágio',
        type: 'Estágio',
        startDate: DateTime(2026, 1, 1),
        weeklyMinutes: 1800,
        workdays: const {1, 2, 3, 4, 5},
        start: const LocalTime(8),
        end: const LocalTime(15),
      ));
      await repo.addException(DateTime(2026, 3, 3), WorkExceptionKind.feriado);
      final week = await events.entriesBetween(mon, addDays(mon, 7));
      expect(week.where((e) => e.sourceType == 'trabalho').length, 4);
    });
  });

  group('Convites', () {
    test('pendente não bloqueia; confirmado vira compromisso', () async {
      final repo = InviteRepository(db, events);
      final id = await repo.save(InviteDraft(
          title: 'Aniversário', start: DateTime(2026, 3, 6, 20), end: DateTime(2026, 3, 6, 22)));
      var e = (await events.entriesBetween(mon, addDays(mon, 7))).single;
      expect(e.isTentative, isTrue);
      expect(e.blocksTime, isFalse);
      await repo.setStatus(id, InviteStatus.confirmado);
      e = (await events.entriesBetween(mon, addDays(mon, 7))).single;
      expect(e.blocksTime, isTrue);
      await expectLater(repo.setStatus(id, InviteStatus.recebido), throwsArgumentError);
    });
  });

  group('Igreja', () {
    test('distribuição semanal de oração e registro do dia', () async {
      final repo = ChurchRepository(db, events);
      for (var i = 0; i < 7; i++) {
        await repo.saveSubject(PrayerSubjectDraft(name: 'Pessoa $i'));
      }
      await repo.saveSubject(const PrayerSubjectDraft(name: 'Pastor', fixedWeekdays: {7}));
      final dist = prayerDistribution(await repo.watchSubjects().first);
      expect(dist.values.fold<int>(0, (s, l) => s + l.length), 8);
      expect(dist[7]!.any((s) => s.name == 'Pastor'), isTrue);
      final first = dist[1]!.first;
      await repo.setPrayed(first.id, mon, true);
      await repo.setPrayed(first.id, mon, true); // idempotente
      expect((await repo.watchPrayerLog(mon, addDays(mon, 1)).first).length, 1);
    });

    test('reunião entra no calendário ministerial', () async {
      final repo = ChurchRepository(db, events);
      await repo.saveMeeting(
          title: 'Reunião da EBD',
          start: DateTime(2026, 3, 7, 15),
          end: DateTime(2026, 3, 7, 16, 30),
          decisions: 'Nova turma de jovens');
      final e = (await events.entriesBetween(mon, addDays(mon, 7))).single;
      expect(e.area, LifeArea.igreja);
      expect(e.sourceType, 'reuniao');
    });
  });

  group('Exercícios', () {
    test('rotina semanal aparece na agenda; inativa sai', () async {
      final repo = FitnessRepository(db, events);
      await repo.saveRoutine(const RoutineDraft(
          name: 'Jiu-jitsu',
          modality: 'Jiu-jitsu',
          weekdays: {2, 3},
          start: LocalTime(19),
          durationMinutes: 90));
      final now = DateTime.now();
      final week = await events.entriesBetween(dateOnly(now), addDays(dateOnly(now), 14));
      expect(week.where((e) => e.sourceType == 'treino').length, greaterThanOrEqualTo(3));
      final r = (await repo.watchRoutines().first).single;
      await repo.saveRoutine(
          RoutineDraft.fromRow(r).copyWithActive(false), id: r.id);
      final after = await events.entriesBetween(dateOnly(now), addDays(dateOnly(now), 14));
      expect(after.where((e) => e.sourceType == 'treino'), isEmpty);
    });
  });

  group('Finanças', () {
    test('contas recorrentes geram lançamentos uma única vez por mês', () async {
      final repo = FinanceRepository(db);
      await repo.saveRecurring(
          kind: 'despesa', description: 'Internet', amountCents: 9990, category: 'Contas', dayOfMonth: 31);
      expect(await repo.generateMonth(2026, 2), 1);
      expect(await repo.generateMonth(2026, 2), 0);
      final t = (await repo.watchTransactions().first).single;
      expect(t.dueDate, DateTime(2026, 2, 28)); // dia 31 → último dia de fevereiro
      expect(t.paid, isFalse);
    });

    test('formatação e leitura de valores em reais', () {
      expect(formatMoney(123456), r'R$ 1.234,56');
      expect(parseMoney('1.234,56'), 123456);
      expect(parseMoney('99.9'), 9990);
      expect(parseMoney('abc'), isNull);
    });
  });

  group('Etapa 5 — planejamento acadêmico', () {
    test('plano de estudos vira sessões na agenda, conta horas e reorganiza', () async {
      final academic = AcademicRepository(db, events, tasks);
      final planner = PlannerService(db, events, tasks, academic);
      final term = await academic.saveTerm(name: 't', course: '', start: mon, end: DateTime(2026, 6, 30));
      final disc = await academic.saveDiscipline(DisciplineDraft(termId: term, name: 'Otimização'));
      final planId = await academic.savePlan(StudyPlanDraft(
        disciplineId: disc,
        content: 'Métodos quase-Newton',
        requiredMinutes: 180,
        deadline: DateTime(2026, 3, 9, 8),
        weight: 0.3,
        difficulty: 4,
        weekdays: const {DateTime.tuesday, DateTime.thursday},
        maxSessionMinutes: 90,
      ));
      final draft = await planner.propose(
          taskIds: const [], planIds: [planId], settings: AppSettingsData.defaults(),
          now: DateTime(2026, 3, 2, 7));
      final adds = draft.of(ActionKind.adicionar).toList();
      expect(adds.fold<int>(0, (s, a) => s + a.interval!.minutes), 180);
      expect(adds.every((a) => {DateTime.tuesday, DateTime.thursday}.contains(a.interval!.start.weekday)), isTrue);
      await planner.approve(draft);

      final blocks = await planner.watchBlocks().first;
      expect(blocks.every((b) => b.itemType == 'estudo'), isTrue);
      // Primeira sessão realizada → vira sessão de estudo do plano.
      await planner.markDone(blocks.first);
      final studied = await academic.studiedByPlan();
      expect(studied[planId], blocks.first.endAt.difference(blocks.first.startAt).inMinutes);
      // Segunda sessão perdida → reorganização repõe só o que faltou.
      await planner.markMissed(blocks[1]);
      final r = await planner.reorganizableItems();
      expect(r.planIds, [planId]);
      final re = await planner.propose(
          taskIds: r.taskIds, planIds: r.planIds, settings: AppSettingsData.defaults(),
          now: blocks[1].endAt);
      final added = re.of(ActionKind.adicionar).fold<int>(0, (s, a) => s + a.interval!.minutes);
      expect(added, blocks[1].endAt.difference(blocks[1].startAt).inMinutes);
    });
  });
}
