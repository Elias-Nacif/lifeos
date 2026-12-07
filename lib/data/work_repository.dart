import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'event_repository.dart';

const _uuid = Uuid();

List<int> decodeIntList(String raw) {
  try {
    return (jsonDecode(raw) as List<dynamic>).map((e) => (e as num).toInt()).toList()
      ..sort();
  } catch (_) {
    return const [];
  }
}

class ContractDraft {
  const ContractDraft({
    required this.name,
    required this.type,
    required this.startDate,
    this.endDate,
    required this.weeklyMinutes,
    required this.workdays,
    required this.start,
    required this.end,
    this.breakMinutes = 0,
    this.compensationRules = '',
  });

  factory ContractDraft.fromRow(WorkContractRow c) => ContractDraft(
        name: c.name,
        type: c.type,
        startDate: c.startDate,
        endDate: c.endDate,
        weeklyMinutes: c.weeklyMinutes,
        workdays: decodeIntList(c.workdays).toSet(),
        start: LocalTime.parse(c.startTime),
        end: LocalTime.parse(c.endTime),
        breakMinutes: c.breakMinutes,
        compensationRules: c.compensationRules,
      );

  final String name;
  final String type;
  final DateTime startDate;
  final DateTime? endDate;
  final int weeklyMinutes;
  final Set<int> workdays;
  final LocalTime start;
  final LocalTime end;
  final int breakMinutes;
  final String compensationRules;

  String? validate() {
    if (name.trim().isEmpty) return 'Informe o nome do contrato.';
    if (weeklyMinutes <= 0) return 'Carga horária semanal inválida.';
    if (workdays.isEmpty) return 'Escolha ao menos um dia de trabalho.';
    if (!(start < end)) return 'O horário de saída deve ser depois da entrada.';
    if (endDate != null && endDate!.isBefore(startDate)) {
      return 'A data final não pode ser anterior à inicial.';
    }
    return null;
  }
}

/// Converte o contrato persistido para o modelo do núcleo.
/// Minutos previstos por dia = carga semanal ÷ número de dias de trabalho.
WorkContract toCoreContract(WorkContractRow c) {
  final days = decodeIntList(c.workdays);
  final perDay = days.isEmpty ? 0 : (c.weeklyMinutes / days.length).round();
  return WorkContract(
    id: c.id,
    name: c.name,
    type: c.type,
    startDate: c.startDate,
    endDate: c.endDate,
    weeklyMinutes: c.weeklyMinutes,
    dailyExpectedMinutes: {for (final d in days) d: perDay},
  );
}

Punch toCorePunch(PunchRow p) => Punch(
    id: p.id,
    at: p.at,
    type: PunchType.values.firstWhere((t) => t.name == p.type,
        orElse: () => PunchType.entrada));

WorkException toCoreException(WorkExceptionRow e) => WorkException(
      date: e.date,
      kind: WorkExceptionKind.values.firstWhere((k) => k.name == e.kind,
          orElse: () => WorkExceptionKind.ausencia),
      expectedMinutesOverride: e.expectedOverride,
    );

/// Trabalho e estágio: contratos (com histórico), ponto com correções
/// auditadas e exceções (férias, feriados, atestados…).
class WorkRepository {
  WorkRepository(this._db, this._events);
  final AppDatabase _db;
  final EventRepository _events;

  // ------------------------------------------------------------- contratos

  Stream<List<WorkContractRow>> watchContracts() => (_db.select(_db.workContracts)
        ..where((c) => c.deletedAt.isNull())
        ..orderBy([(c) => OrderingTerm(expression: c.startDate, mode: OrderingMode.desc)]))
      .watch();

  Future<List<WorkContractRow>> contracts() => (_db.select(_db.workContracts)
        ..where((c) => c.deletedAt.isNull()))
      .get();

  /// Salva um contrato. Ao criar um novo contrato, o contrato vigente sem
  /// data final termina na véspera — o histórico anterior é preservado e os
  /// registros de ponto nunca são recalculados retroativamente.
  Future<String> saveContract(ContractDraft d, {String? id}) async {
    final error = d.validate();
    if (error != null) throw ArgumentError(error);
    final now = DateTime.now();
    final contractId = id ?? _uuid.v4();
    await _db.transaction(() async {
      if (id == null) {
        final open = await (_db.select(_db.workContracts)
              ..where((c) =>
                  c.deletedAt.isNull() &
                  c.endDate.isNull() &
                  c.startDate.isSmallerThanValue(dateOnly(d.startDate))))
            .get();
        for (final c in open) {
          await (_db.update(_db.workContracts)..where((x) => x.id.equals(c.id)))
              .write(WorkContractsCompanion(
                  endDate: Value(addDays(dateOnly(d.startDate), -1)),
                  updatedAt: Value(now)));
          await _syncContractEvent(c.id);
        }
      }
      final companion = WorkContractsCompanion(
        name: Value(d.name.trim()),
        type: Value(d.type.trim()),
        startDate: Value(dateOnly(d.startDate)),
        endDate: Value(d.endDate == null ? null : dateOnly(d.endDate!)),
        weeklyMinutes: Value(d.weeklyMinutes),
        workdays: Value(jsonEncode(d.workdays.toList()..sort())),
        startTime: Value(d.start.format()),
        endTime: Value(d.end.format()),
        breakMinutes: Value(d.breakMinutes),
        compensationRules: Value(d.compensationRules),
        updatedAt: Value(now),
      );
      if (id == null) {
        await _db.into(_db.workContracts).insert(
            companion.copyWith(id: Value(contractId), createdAt: Value(now)));
      } else {
        await (_db.update(_db.workContracts)..where((x) => x.id.equals(id)))
            .write(companion);
      }
      await _syncContractEvent(contractId);
      await _db.logChange('contract', contractId, id == null ? 'insert' : 'update');
    });
    return contractId;
  }

  Future<void> deleteContract(String id) async {
    await _events.deleteBySource('trabalho', id);
    await (_db.update(_db.workContracts)..where((c) => c.id.equals(id)))
        .write(WorkContractsCompanion(deletedAt: Value(DateTime.now())));
    await _db.logChange('contract', id, 'delete');
  }

  /// Horário previsto do contrato → série semanal no calendário
  /// (bloqueia a disponibilidade para o planejador).
  Future<void> _syncContractEvent(String contractId) async {
    final c = await (_db.select(_db.workContracts)..where((x) => x.id.equals(contractId)))
        .getSingleOrNull();
    if (c == null) return;
    final days = decodeIntList(c.workdays).toSet();
    var first = dateOnly(c.startDate);
    for (var i = 0; i < 7 && !days.contains(first.weekday); i++) {
      first = addDays(first, 1);
    }
    final start = LocalTime.parse(c.startTime);
    final end = LocalTime.parse(c.endTime);
    await _events.upsertBySource(EventDraft(
      title: 'Expediente — ${c.name}',
      area: LifeArea.trabalho,
      start: start.on(first),
      end: end.on(first),
      description: '${c.type} · ${(c.weeklyMinutes / 60).toStringAsFixed(0)} h/semana',
      rule: RecurrenceRule.weekly(weekdays: days, until: c.endDate),
      reminders: const [],
      sourceType: 'trabalho',
      sourceId: c.id,
    ));
    // Reaplica exceções que zeram o dia (férias, feriados…).
    final exceptions = await _db.select(_db.workExceptions).get();
    for (final e in exceptions) {
      await _applyExceptionToCalendar(e, true);
    }
  }

  // ------------------------------------------------------------- ponto

  Stream<List<PunchRow>> watchPunches(DateTime from, DateTime to) =>
      (_db.select(_db.punches)
            ..where((p) =>
                p.deletedAt.isNull() &
                p.at.isBiggerOrEqualValue(from) &
                p.at.isSmallerThanValue(to))
            ..orderBy([(p) => OrderingTerm(expression: p.at)]))
          .watch();

  Future<List<PunchRow>> punchesBetween(DateTime from, DateTime to) =>
      (_db.select(_db.punches)
            ..where((p) =>
                p.deletedAt.isNull() &
                p.at.isBiggerOrEqualValue(from) &
                p.at.isSmallerThanValue(to))
            ..orderBy([(p) => OrderingTerm(expression: p.at)]))
          .get();

  /// Registra uma batida com data e hora atuais (ou [at]).
  Future<String> punch(PunchType type, {DateTime? at}) async {
    final now = DateTime.now();
    final when = at ?? DateTime(now.year, now.month, now.day, now.hour, now.minute);
    final id = _uuid.v4();
    await _db.into(_db.punches).insert(PunchesCompanion.insert(
          id: id,
          at: when,
          type: type.name,
          createdAt: now,
        ));
    await _db.logChange('punch', id, 'insert');
    return id;
  }

  /// Batida incluída manualmente (esquecida) — fica registrada no histórico.
  Future<void> addManualPunch(PunchType type, DateTime at, String reason) async {
    if (reason.trim().isEmpty) throw ArgumentError('Informe o motivo da inclusão.');
    final id = await punch(type, at: at);
    await _revision(id, null, at, null, type.name, 'Inclusão manual: ${reason.trim()}');
  }

  /// Correção manual: altera horário/tipo e grava o valor anterior.
  Future<void> correctPunch(String id,
      {required DateTime newAt, required PunchType newType, required String reason}) async {
    if (reason.trim().isEmpty) throw ArgumentError('Informe o motivo da correção.');
    final p = await (_db.select(_db.punches)..where((x) => x.id.equals(id))).getSingle();
    await _db.transaction(() async {
      await _revision(id, p.at, newAt, p.type, newType.name, reason.trim());
      await (_db.update(_db.punches)..where((x) => x.id.equals(id)))
          .write(PunchesCompanion(at: Value(newAt), type: Value(newType.name)));
    });
    await _db.logChange('punch', id, 'update');
  }

  Future<void> deletePunch(String id, String reason) async {
    if (reason.trim().isEmpty) throw ArgumentError('Informe o motivo da exclusão.');
    final p = await (_db.select(_db.punches)..where((x) => x.id.equals(id))).getSingle();
    await _db.transaction(() async {
      await _revision(id, p.at, null, p.type, null, 'Exclusão: ${reason.trim()}');
      await (_db.update(_db.punches)..where((x) => x.id.equals(id)))
          .write(PunchesCompanion(deletedAt: Value(DateTime.now())));
    });
    await _db.logChange('punch', id, 'delete');
  }

  Future<void> _revision(String punchId, DateTime? oldAt, DateTime? newAt,
          String? oldType, String? newType, String reason) =>
      _db.into(_db.punchRevisions).insert(PunchRevisionsCompanion.insert(
            id: _uuid.v4(),
            punchId: punchId,
            oldAt: Value(oldAt),
            newAt: Value(newAt),
            oldType: Value(oldType),
            newType: Value(newType),
            reason: Value(reason),
            changedAt: DateTime.now(),
          ));

  Stream<List<PunchRevision>> watchRevisions() => (_db.select(_db.punchRevisions)
        ..orderBy([(r) => OrderingTerm(expression: r.changedAt, mode: OrderingMode.desc)]))
      .watch();

  // ------------------------------------------------------------- exceções

  Stream<List<WorkExceptionRow>> watchExceptions() => (_db.select(_db.workExceptions)
        ..orderBy([(e) => OrderingTerm(expression: e.date, mode: OrderingMode.desc)]))
      .watch();

  Future<void> addException(DateTime date, WorkExceptionKind kind,
      {int? expectedOverride, String notes = '', DateTime? until}) async {
    final last = dateOnly(until ?? date);
    if (last.isBefore(dateOnly(date))) {
      throw ArgumentError('A data final deve ser igual ou posterior à inicial.');
    }
    for (var d = dateOnly(date); !d.isAfter(last); d = addDays(d, 1)) {
      final row = WorkExceptionRow(
        id: _uuid.v4(),
        date: d,
        kind: kind.name,
        expectedOverride: expectedOverride,
        notes: notes,
        createdAt: DateTime.now(),
      );
      await _db.into(_db.workExceptions).insert(row);
      await _applyExceptionToCalendar(row, true);
    }
  }

  Future<void> deleteException(String id) async {
    final row = await (_db.select(_db.workExceptions)..where((e) => e.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return;
    await _applyExceptionToCalendar(row, false);
    await (_db.delete(_db.workExceptions)..where((e) => e.id.equals(id))).go();
  }

  /// Férias/feriado/folga/atestado cancelam o expediente daquele dia na agenda.
  Future<void> _applyExceptionToCalendar(WorkExceptionRow e, bool apply) async {
    final kind = WorkExceptionKind.values.firstWhere((k) => k.name == e.kind,
        orElse: () => WorkExceptionKind.ausencia);
    if (!kind.zeroesExpected) return;
    final rows = await contracts();
    final core = rows.map(toCoreContract).toList();
    final active = WorkLedger.contractOn(core, e.date);
    if (active == null) return;
    final row = rows.firstWhere((r) => r.id == active.id);
    if (!decodeIntList(row.workdays).contains(e.date.weekday)) return;
    final ev = await _events.bySource('trabalho', row.id);
    if (ev == null) return;
    final original = LocalTime.parse(row.startTime).on(e.date);
    await _events.setOccurrenceCancelled(ev.id, original, apply);
  }

  // ------------------------------------------------------------- resumo

  Future<WorkLedgerSummary> summary(DateTime from, DateTime to, {DateTime? now}) async {
    final rows = await contracts();
    final punches = await punchesBetween(dateOnly(from), addDays(dateOnly(to), 1));
    final ex = await _db.select(_db.workExceptions).get();
    return WorkLedger.summarize(
      contracts: rows.map(toCoreContract).toList(),
      punches: punches.map(toCorePunch).toList(),
      exceptions: ex.map(toCoreException).toList(),
      from: from,
      to: to,
      now: now,
    );
  }
}
