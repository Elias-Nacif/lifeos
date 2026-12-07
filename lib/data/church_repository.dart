import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'event_repository.dart';
import 'work_repository.dart' show decodeIntList;

const _uuid = Uuid();

const prayerCategories = ['Família', 'Amigos', 'Igreja', 'Ministério', 'Outros'];

class PrayerSubjectDraft {
  const PrayerSubjectDraft({
    required this.name,
    this.category = 'Família',
    this.groupName = '',
    this.requests = '',
    this.timesPerWeek = 1,
    this.fixedWeekdays = const {},
    this.notes = '',
    this.active = true,
  });

  factory PrayerSubjectDraft.fromRow(PrayerSubjectRow r) => PrayerSubjectDraft(
        name: r.name,
        category: r.category,
        groupName: r.groupName,
        requests: r.requests,
        timesPerWeek: r.timesPerWeek,
        fixedWeekdays: decodeIntList(r.fixedWeekdays).toSet(),
        notes: r.notes,
        active: r.active,
      );

  final String name;
  final String category;
  final String groupName;
  final String requests;
  final int timesPerWeek;
  final Set<int> fixedWeekdays;
  final String notes;
  final bool active;
}

/// Distribuição semanal (manual pelos dias fixos ou automática pela
/// frequência) — usa o algoritmo determinístico do núcleo.
Map<int, List<PrayerSubjectRow>> prayerDistribution(List<PrayerSubjectRow> rows) {
  final active = rows.where((r) => r.active).toList();
  final byId = {for (final r in active) r.id: r};
  final dist = PrayerDistributor.distribute([
    for (final r in active)
      PrayerSubject(
        id: r.id,
        name: r.name,
        timesPerWeek: r.timesPerWeek.clamp(1, 7),
        fixedWeekdays: decodeIntList(r.fixedWeekdays).toSet(),
      ),
  ]);
  return {
    for (final e in dist.entries) e.key: [for (final id in e.value) byId[id]!]
  };
}

class ChurchRepository {
  ChurchRepository(this._db, this._events);
  final AppDatabase _db;
  final EventRepository _events;

  // ------------------------------------------------------------- oração

  Stream<List<PrayerSubjectRow>> watchSubjects() => (_db.select(_db.prayerSubjects)
        ..where((s) => s.deletedAt.isNull())
        ..orderBy([(s) => OrderingTerm(expression: s.name)]))
      .watch();

  Future<void> saveSubject(PrayerSubjectDraft d, {String? id}) async {
    if (d.name.trim().isEmpty) throw ArgumentError('Informe o nome.');
    final now = DateTime.now();
    final c = PrayerSubjectsCompanion(
      name: Value(d.name.trim()),
      category: Value(d.category),
      groupName: Value(d.groupName.trim()),
      requests: Value(d.requests),
      timesPerWeek: Value(d.timesPerWeek.clamp(1, 7)),
      fixedWeekdays: Value(jsonEncode(d.fixedWeekdays.toList()..sort())),
      notes: Value(d.notes),
      active: Value(d.active),
      updatedAt: Value(now),
    );
    if (id == null) {
      final newId = _uuid.v4();
      await _db.into(_db.prayerSubjects)
          .insert(c.copyWith(id: Value(newId), createdAt: Value(now)));
      await _db.logChange('prayer', newId, 'insert');
    } else {
      await (_db.update(_db.prayerSubjects)..where((s) => s.id.equals(id))).write(c);
      await _db.logChange('prayer', id, 'update');
    }
  }

  Future<void> deleteSubject(String id) async {
    await (_db.update(_db.prayerSubjects)..where((s) => s.id.equals(id)))
        .write(PrayerSubjectsCompanion(deletedAt: Value(DateTime.now())));
    await _db.logChange('prayer', id, 'delete');
  }

  Stream<List<PrayerLogRow>> watchPrayerLog(DateTime from, DateTime to) =>
      (_db.select(_db.prayerLog)
            ..where((l) =>
                l.date.isBiggerOrEqualValue(dateOnly(from)) &
                l.date.isSmallerThanValue(dateOnly(to))))
          .watch();

  Future<void> setPrayed(String subjectId, DateTime day, bool done) async {
    final d = dateOnly(day);
    if (done) {
      await _db.into(_db.prayerLog).insert(
            PrayerLogCompanion.insert(
                id: _uuid.v4(), date: d, subjectId: subjectId, doneAt: DateTime.now()),
            mode: InsertMode.insertOrIgnore,
          );
    } else {
      await (_db.delete(_db.prayerLog)
            ..where((l) => l.date.equals(d) & l.subjectId.equals(subjectId)))
          .go();
    }
  }

  // ------------------------------------------------------------- devocionais

  Stream<List<DevotionalLogRow>> watchDevotionalLog() =>
      _db.select(_db.devotionalLog).watch();

  Future<void> setDevotionalDone(String eventId, DateTime occurrenceStart, bool done) async {
    if (done) {
      await _db.into(_db.devotionalLog).insert(
            DevotionalLogCompanion.insert(
                id: _uuid.v4(),
                eventId: eventId,
                occurrenceStart: occurrenceStart,
                doneAt: DateTime.now()),
            mode: InsertMode.insertOrIgnore,
          );
    } else {
      await (_db.delete(_db.devotionalLog)
            ..where((l) =>
                l.eventId.equals(eventId) & l.occurrenceStart.equals(occurrenceStart)))
          .go();
    }
  }

  // ------------------------------------------------------------- EBD

  Stream<List<EbdPerson>> watchPeople() => (_db.select(_db.ebdPeople)
        ..where((p) => p.deletedAt.isNull())
        ..orderBy([(p) => OrderingTerm(expression: p.name)]))
      .watch();

  Future<void> savePerson({
    String? id,
    required String name,
    required String role,
    String classGroup = '',
    String contact = '',
  }) async {
    if (name.trim().isEmpty) throw ArgumentError('Informe o nome.');
    await _db.into(_db.ebdPeople).insertOnConflictUpdate(EbdPeopleCompanion.insert(
          id: id ?? _uuid.v4(),
          name: name.trim(),
          role: Value(role),
          classGroup: Value(classGroup.trim()),
          contact: Value(contact.trim()),
          createdAt: DateTime.now(),
        ));
  }

  Future<void> deletePerson(String id) =>
      (_db.update(_db.ebdPeople)..where((p) => p.id.equals(id)))
          .write(EbdPeopleCompanion(deletedAt: Value(DateTime.now())));

  Stream<List<Meeting>> watchMeetings() => (_db.select(_db.meetings)
        ..where((m) => m.deletedAt.isNull())
        ..orderBy([(m) => OrderingTerm(expression: m.startAt, mode: OrderingMode.desc)]))
      .watch();

  /// Reunião com decisões/observações; entra no calendário central.
  Future<void> saveMeeting({
    String? id,
    String? projectId,
    required String title,
    required DateTime start,
    required DateTime end,
    String location = '',
    String decisions = '',
    String notes = '',
  }) async {
    if (title.trim().isEmpty) throw ArgumentError('Informe o título da reunião.');
    if (!end.isAfter(start)) throw ArgumentError('O fim deve ser depois do início.');
    final now = DateTime.now();
    final meetingId = id ?? _uuid.v4();
    final eventId = await _events.upsertBySource(EventDraft(
      title: title.trim(),
      area: LifeArea.igreja,
      start: start,
      end: end,
      location: location,
      description: 'Reunião',
      reminders: const [60],
      sourceType: 'reuniao',
      sourceId: meetingId,
    ));
    await _db.into(_db.meetings).insertOnConflictUpdate(MeetingsCompanion.insert(
          id: meetingId,
          projectId: Value(projectId),
          title: title.trim(),
          startAt: start,
          endAt: end,
          location: Value(location),
          decisions: Value(decisions),
          notes: Value(notes),
          eventId: Value(eventId),
          createdAt: now,
          updatedAt: now,
        ));
    await _db.logChange('meeting', meetingId, id == null ? 'insert' : 'update');
  }

  Future<void> deleteMeeting(String id) async {
    await _events.deleteBySource('reuniao', id);
    await (_db.update(_db.meetings)..where((m) => m.id.equals(id)))
        .write(MeetingsCompanion(deletedAt: Value(DateTime.now())));
  }
}
