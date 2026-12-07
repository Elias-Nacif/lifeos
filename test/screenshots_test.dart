// Capturas de tela automáticas no tamanho de celular, para revisar o layout
// sem um aparelho. Só roda com LIFEOS_SCREENSHOTS=1 e --update-goldens:
//   LIFEOS_SCREENSHOTS=1 flutter test test/screenshots_test.dart --update-goldens
// As imagens ficam em test/telas/.
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lifeos/app/app.dart';
import 'package:lifeos/data/academic_repository.dart';
import 'package:lifeos/data/church_repository.dart';
import 'package:lifeos/data/database.dart';
import 'package:lifeos/data/event_repository.dart';
import 'package:lifeos/data/finance_repository.dart';
import 'package:lifeos/data/fitness_repository.dart';
import 'package:lifeos/data/invite_repository.dart';
import 'package:lifeos/data/settings_repository.dart';
import 'package:lifeos/data/task_repository.dart';
import 'package:lifeos/data/work_repository.dart';
import 'package:lifeos/state/providers.dart';
import 'package:lifeos_core/lifeos_core.dart';

final enabled = Platform.environment['LIFEOS_SCREENSHOTS'] == '1';

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File(f).readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  const fonts = ['assets/fonts/DejaVuSans.ttf', 'assets/fonts/DejaVuSans-Bold.ttf'];
  await load('Roboto', fonts);
  await load('DejaVu Sans', fonts);
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final icons = '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
    if (File(icons).existsSync()) await load('MaterialIcons', [icons]);
  }
}

Future<void> _seed(AppDatabase db, DateTime now) async {
  final events = EventRepository(db);
  final tasks = TaskRepository(db);
  final today = dateOnly(now);
  final monday = startOfWeek(now);

  await SettingsRepository(db).setFinanceEnabled(true);

  final academic = AcademicRepository(db, events, tasks);
  final term = await academic.saveTerm(
      name: '2026/2', course: 'Engenharia Elétrica', start: addDays(today, -60), end: addDays(today, 30));
  final oti = await academic.saveDiscipline(DisciplineDraft(termId: term, name: 'Otimização'));
  final mip = await academic.saveDiscipline(DisciplineDraft(termId: term, name: 'Multimídia sobre IP'));
  await academic.saveSlot(
      disciplineId: oti, weekday: DateTime.monday, start: const LocalTime(14, 55), end: const LocalTime(16, 35));
  await academic.saveSlot(
      disciplineId: mip, weekday: DateTime.tuesday, start: const LocalTime(17), end: const LocalTime(18, 40));
  await academic.saveAssessment(AssessmentDraft(
      disciplineId: oti, title: 'Prova 1', maxScore: 30, score: 24, dueDate: addDays(today, -20)));
  await academic.saveAssessment(AssessmentDraft(
      disciplineId: oti,
      title: 'Trabalho final — cubo mágico',
      kind: 'trabalho',
      maxScore: 40,
      estimatedMinutes: 360,
      dueDate: addDays(today, 4).add(const Duration(hours: 18))));
  await academic.addAttendance(oti, addDays(today, -7), AttendanceStatus.presente, 2);
  await academic.savePlan(StudyPlanDraft(
    disciplineId: oti,
    content: 'Métodos quase-Newton',
    requiredMinutes: 480,
    deadline: addDays(today, 10),
    weight: 0.2,
    difficulty: 4,
    weekdays: const {DateTime.monday, DateTime.wednesday, DateTime.saturday},
    maxSessionMinutes: 90,
  ));

  final work = WorkRepository(db, events);
  await work.saveContract(ContractDraft(
    name: 'Estágio — JMAK',
    type: 'Estágio',
    startDate: addDays(today, -90),
    weeklyMinutes: 1800,
    workdays: const {1, 2, 3, 4, 5},
    start: const LocalTime(8),
    end: const LocalTime(15),
  ));
  if (now.weekday <= 5) {
    await work.punch(PunchType.entrada, at: today.add(const Duration(hours: 7, minutes: 58)));
  }

  final church = ChurchRepository(db, events);
  for (final n in ['Família Rocha', 'Pastor e liderança', 'Bernardo', 'Turma de jovens', 'Missionários']) {
    await church.saveSubject(PrayerSubjectDraft(name: n));
  }
  await church.saveMeeting(
      title: 'Reunião da EBD',
      start: addDays(monday, 5).add(const Duration(hours: 15)),
      end: addDays(monday, 5).add(const Duration(hours: 16, minutes: 30)),
      decisions: 'Nova turma de jovens');

  await InviteRepository(db, events).save(InviteDraft(
      title: 'Aniversário do Pedro',
      start: addDays(monday, 4).add(const Duration(hours: 20)),
      end: addDays(monday, 4).add(const Duration(hours: 22))));

  await FitnessRepository(db, events).saveRoutine(const RoutineDraft(
      name: 'Jiu-jitsu', modality: 'Jiu-jitsu', weekdays: {2, 3}, start: LocalTime(19), durationMinutes: 90));

  final fin = FinanceRepository(db);
  await fin.saveRecurring(
      kind: 'despesa', description: 'Internet', amountCents: 9990, category: 'Contas', dayOfMonth: 15);
  await fin.generateMonth(now.year, now.month);

  await tasks.create(TaskDraft(
      title: 'Relatório do estágio',
      area: LifeArea.trabalho,
      priority: Priority.normal,
      deadline: addDays(today, 2).add(const Duration(hours: 23, minutes: 59)),
      estimatedMinutes: 180));
  await tasks.create(TaskDraft(
      title: 'Preparar aula da EBD',
      area: LifeArea.igreja,
      priority: Priority.alta,
      deadline: addDays(today, 5).add(const Duration(hours: 14)),
      estimatedMinutes: 120));
  await tasks.create(TaskDraft(
      title: 'Lista 7 de MIP',
      area: LifeArea.faculdade,
      priority: Priority.urgente,
      deadline: addDays(today, -1).add(const Duration(hours: 23, minutes: 59)),
      estimatedMinutes: 120));

  await events.create(EventDraft(
      title: 'Devocional',
      area: LifeArea.devocional,
      start: today.add(const Duration(hours: 6, minutes: 30)),
      end: today.add(const Duration(hours: 7)),
      rule: RecurrenceRule.daily()));
}

/// (nome do arquivo, rota, abas/botões a tocar antes da captura)
const _screens = <(String, String, List<String>)>[
  ('01-visao-geral', '/', []),
  ('02-agenda-dia', '/agenda', []),
  ('03-agenda-semana', '/agenda', ['Semana']),
  ('04-agenda-mes', '/agenda', ['Mês']),
  ('05-tarefas', '/tarefas', []),
  ('06-tarefas-projetos', '/tarefas', ['Projetos']),
  ('07-faculdade', '/faculdade', []),
  ('08-faculdade-grade', '/faculdade', ['Grade horária']),
  ('09-faculdade-avaliacoes', '/faculdade', ['Avaliações']),
  ('10-faculdade-estudos', '/faculdade', ['Estudos']),
  ('11-faculdade-plano', '/faculdade', ['Plano de estudos']),
  ('12-trabalho-ponto', '/trabalho', []),
  ('13-trabalho-estatisticas', '/trabalho', ['Estatísticas']),
  ('14-trabalho-contratos', '/trabalho', ['Contratos']),
  ('15-trabalho-excecoes', '/trabalho', ['Exceções']),
  ('16-igreja-oracao', '/igreja', []),
  ('17-igreja-devocionais', '/igreja', ['Devocionais']),
  ('18-igreja-ebd', '/igreja', ['EBD']),
  ('19-vida-pessoal', '/pessoal', []),
  ('20-exercicios', '/exercicios', []),
  ('21-financas', '/financas', []),
  ('22-planejador', '/planejador', []),
  ('23-relatorios', '/relatorios', []),
  ('24-configuracoes', '/configuracoes', []),
  ('25-menu-mais', '/', ['Mais']),
  ('26-novo-compromisso', '/agenda', ['Novo compromisso']),
  ('27-nova-tarefa', '/tarefas', ['Novo']),
];

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    Intl.defaultLocale = 'pt_BR';
    if (enabled) await _loadFonts();
  });

  for (final (name, route, taps) in _screens) {
    testWidgets('tela $name', skip: !enabled, (tester) async {
      // Celular comum (412 × 915) com fonte 15% maior, como em muitos aparelhos.
      // A altura é grande para a captura mostrar a página inteira.
      tester.view.physicalSize = const Size(412 * 2, 1900 * 2);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 1.15;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final now = DateTime.now();
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() => _seed(db, now));

      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          nowProvider.overrideWith((ref) => Stream.value(now)),
        ],
        child: LifeOsApp(initialLocation: route),
      ));
      await settle();
      for (final t in taps) {
        final f = find.text(t);
        if (f.evaluate().isNotEmpty) {
          // Abas fora da tela (barra com rolagem) precisam aparecer antes do toque.
          await tester.ensureVisible(f.last);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(f.last, warnIfMissed: false);
          await settle();
          await tester.pump(const Duration(milliseconds: 400));
          await settle();
        }
      }
      await expectLater(find.byType(LifeOsApp), matchesGoldenFile('telas/$name.png'));

      // O banco em memória é descartado junto com o teste (fechá-lo aqui
      // pode travar esperando consultas agendadas no relógio simulado).
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
