// Etapa 6: relatórios com dados reais, exportação, backup e conflitos.
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lifeos/data/backup_service.dart';
import 'package:lifeos/data/database.dart';
import 'package:lifeos/data/event_repository.dart';
import 'package:lifeos/data/fitness_repository.dart';
import 'package:lifeos/data/report_service.dart';
import 'package:lifeos/data/task_repository.dart';
import 'package:lifeos/data/work_repository.dart';
import 'package:lifeos/services/report_exporter.dart';
import 'package:lifeos/services/sync/sync.dart';
import 'package:lifeos_core/lifeos_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() => initializeDateFormatting('pt_BR'));

  late AppDatabase db;
  late EventRepository events;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    events = EventRepository(db);
  });
  tearDown(() => db.close());

  final mon = DateTime(2026, 3, 2);

  Future<PeriodReport> sampleWeek() async {
    final work = WorkRepository(db, events);
    await work.saveContract(ContractDraft(
      name: 'Estágio',
      type: 'Estágio',
      startDate: DateTime(2026, 1, 1),
      weeklyMinutes: 1800,
      workdays: const {1, 2, 3, 4, 5},
      start: const LocalTime(8),
      end: const LocalTime(14),
    ));
    await work.punch(PunchType.entrada, at: DateTime(2026, 3, 2, 8));
    await work.punch(PunchType.saida, at: DateTime(2026, 3, 2, 14));
    await FitnessRepository(db, events).addLog(
        date: DateTime(2026, 3, 3), modality: 'Corrida', durationMinutes: 45);
    final tasks = TaskRepository(db);
    final id = await tasks.create(const TaskDraft(title: 'Relatório', area: LifeArea.trabalho));
    await tasks.setStatus(id, TaskStatus.concluida);
    await events.create(EventDraft(
        title: 'Culto',
        area: LifeArea.igreja,
        start: DateTime(2026, 3, 8, 18),
        end: DateTime(2026, 3, 8, 20)));
    return ReportService(db, events).build(
      title: 'Semana',
      from: mon,
      to: addDays(mon, 6),
      monthly: false,
      now: DateTime(2026, 3, 9, 12),
    );
  }

  test('relatório semanal usa dados reais de todos os módulos', () async {
    final r = await sampleWeek();
    expect(r.totals.workedMinutes, 360);
    expect(r.totals.expectedWorkMinutes, 1800);
    expect(r.totals.exerciseMinutes, 45);
    expect(r.churchActivities, 1);
    expect(r.churchMinutes, 120);
    expect(r.minutesByArea[LifeArea.igreja], 120);
    // Expediente previsto (seg–sex, 6h) também ocupa a agenda.
    expect(r.minutesByArea[LifeArea.trabalho], 1800);
  });

  test('exportação CSV e XLSX', () async {
    final r = await sampleWeek();
    final csv = String.fromCharCodes(ReportExporter.csv(r).skip(3));
    expect(csv, contains('Horas trabalhadas;6h'));
    final xlsx = ReportExporter.xlsx(r);
    expect(xlsx.length, greaterThan(1000));
    expect(xlsx.sublist(0, 2), [0x50, 0x4B]); // ZIP (formato XLSX)
  });

  test('exportação PDF com fonte embutida', () async {
    final r = await sampleWeek();
    final pdf = await ReportExporter.pdf(r);
    expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
  });

  test('backup gera arquivo íntegro; rotação mantém só os mais recentes', () async {
    await events.create(EventDraft(
        title: 'Teste', area: LifeArea.pessoal, start: mon, end: mon.add(const Duration(hours: 1))));
    final dir = await Directory.systemTemp.createTemp('lifeos-bkp-');
    final service = BackupService(db);
    final r = await service.backupNow(dir.path);
    expect(await BackupService.verifyFile(r.path), 'ok');
    // arquivo que não é do LifeOS é recusado
    final fake = File('${dir.path}/falso.sqlite')..writeAsStringSync('nada');
    expect(await BackupService.verifyFile(fake.path), isNot('ok'));
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await service.autoBackupIfDue(directory: dir.path, lastBackup: null, keep: 2);
    }
    final autos = (await service.listBackups(dir.path)).where((b) => b.name.contains('-auto'));
    expect(autos.length, 2);
    await dir.delete(recursive: true);
  });

  test('regra de conflito da sincronização é determinística', () {
    const policy = ConflictPolicy();
    ChangeRecord c(String dev, int min) => ChangeRecord(
        entity: 'task', entityId: '1', op: 'update', at: DateTime.utc(2026, 3, 2, 10, min), deviceId: dev);
    expect(policy.resolve(c('a', 5), c('b', 3)), ConflictWinner.local);
    expect(policy.resolve(c('a', 3), c('b', 5)), ConflictWinner.remote);
    expect(policy.resolve(c('b', 3), c('a', 3)), ConflictWinner.local);
  });
}
