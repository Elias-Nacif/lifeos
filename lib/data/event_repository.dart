import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';

const _uuid = Uuid();

/// Ocorrência pronta para exibição no calendário central. Todos os módulos
/// alimentam o calendário por meio deste tipo.
class CalendarEntry {
  const CalendarEntry({
    required this.eventId,
    required this.originalStart,
    required this.title,
    required this.area,
    required this.interval,
    required this.status,
    required this.sourceType,
    this.sourceId,
    this.location = '',
    this.description = '',
    this.isRecurring = false,
    this.isException = false,
    this.allDay = false,
    this.reminders = const [],
  });

  final String eventId;
  final DateTime originalStart;
  final String title;
  final LifeArea area;
  final TimeInterval interval;
  final EventStatus status;
  final String sourceType;
  final String? sourceId;
  final String location;
  final String description;
  final bool isRecurring;
  final bool isException;
  final bool allDay;
  final List<int> reminders;

  /// Chave única da ocorrência.
  String get key => '$eventId@${originalStart.toIso8601String()}';
  bool get blocksTime => status.blocksTime;
  bool get isTentative => status == EventStatus.tentativo;

  ScheduledItem toScheduled() => ScheduledItem(
      id: key, title: title, interval: interval, tentative: isTentative);
}

/// Dados de criação/edição de um evento.
class EventDraft {
  const EventDraft({
    required this.title,
    required this.area,
    required this.start,
    required this.end,
    this.description = '',
    this.location = '',
    this.participants = '',
    this.notes = '',
    this.allDay = false,
    this.rule,
    this.reminders = const [15],
    this.status = EventStatus.confirmado,
    this.sourceType = 'manual',
    this.sourceId,
  });

  factory EventDraft.fromRow(CalendarEvent e) => EventDraft(
        title: e.title,
        area: LifeArea.fromName(e.area),
        start: e.startAt,
        end: e.endAt,
        description: e.description,
        location: e.location,
        participants: e.participants,
        notes: e.notes,
        allDay: e.allDay,
        rule: e.recurrence == null
            ? null
            : RecurrenceRule.fromJson(
                jsonDecode(e.recurrence!) as Map<String, dynamic>),
        reminders: decodeReminders(e.reminders),
        status: EventStatus.fromName(e.status),
        sourceType: e.sourceType,
        sourceId: e.sourceId,
      );

  final String title;
  final LifeArea area;
  final DateTime start;
  final DateTime end;
  final String description;
  final String location;
  final String participants;
  final String notes;
  final bool allDay;
  final RecurrenceRule? rule;
  final List<int> reminders;
  final EventStatus status;
  final String sourceType;
  final String? sourceId;

  EventDraft copyWith({
    String? title,
    DateTime? start,
    DateTime? end,
    RecurrenceRule? rule,
    bool clearRule = false,
    EventStatus? status,
  }) =>
      EventDraft(
        title: title ?? this.title,
        area: area,
        start: start ?? this.start,
        end: end ?? this.end,
        description: description,
        location: location,
        participants: participants,
        notes: notes,
        allDay: allDay,
        rule: clearRule ? null : (rule ?? this.rule),
        reminders: reminders,
        status: status ?? this.status,
        sourceType: sourceType,
        sourceId: sourceId,
      );

  String? validate() {
    if (title.trim().isEmpty) return 'Informe um título.';
    if (!end.isAfter(start)) return 'O fim deve ser depois do início.';
    if (title.length > 200) return 'Título muito longo (máx. 200).';
    return null;
  }
}

List<int> decodeReminders(String raw) {
  try {
    return (jsonDecode(raw) as List<dynamic>).map((e) => (e as num).toInt()).toList();
  } catch (_) {
    return const [];
  }
}

enum EditScope {
  onlyThis('Somente esta ocorrência'),
  thisAndFollowing('Esta e as seguintes'),
  all('Toda a série');

  const EditScope(this.label);
  final String label;
}

class EventRepository {
  EventRepository(this._db);
  final AppDatabase _db;

  // ------------------------------------------------------------- leitura

  /// Reemite as ocorrências da janela sempre que eventos ou exceções mudam.
  Stream<List<CalendarEntry>> watchEntries(DateTime from, DateTime to) => _db
      .customSelect('SELECT 1',
          readsFrom: {_db.calendarEvents, _db.eventExceptions})
      .watch()
      .asyncMap((_) => entriesBetween(from, to));

  Future<List<CalendarEntry>> entriesBetween(DateTime from, DateTime to) async {
    final events = await (_db.select(_db.calendarEvents)
          ..where((e) =>
              e.deletedAt.isNull() &
              (e.recurrence.isNotNull() |
                  (e.endAt.isBiggerThanValue(from) &
                      e.startAt.isSmallerThanValue(to)))))
        .get();
    if (events.isEmpty) return const [];
    final ids = events.map((e) => e.id).toList();
    final exRows = await (_db.select(_db.eventExceptions)
          ..where((x) => x.eventId.isIn(ids)))
        .get();
    final exByEvent = <String, List<OccurrenceException>>{};
    for (final x in exRows) {
      exByEvent.putIfAbsent(x.eventId, () => []).add(OccurrenceException(
            originalStart: x.originalStart,
            cancelled: x.cancelled,
            newStart: x.newStart,
            newEnd: x.newEnd,
            title: x.title,
          ));
    }

    final result = <CalendarEntry>[];
    for (final e in events) {
      final rule = _decodeRule(e.recurrence);
      final reminders = decodeReminders(e.reminders);
      final area = LifeArea.fromName(e.area);
      final status = EventStatus.fromName(e.status);
      final occ = SeriesExpander.expand(
        start: e.startAt,
        end: e.endAt,
        rule: rule,
        exceptions: exByEvent[e.id] ?? const [],
        from: from,
        to: to,
      );
      for (final o in occ) {
        result.add(CalendarEntry(
          eventId: e.id,
          originalStart: o.originalStart,
          title: o.titleOverride ?? e.title,
          area: area,
          interval: o.interval,
          status: status,
          sourceType: e.sourceType,
          sourceId: e.sourceId,
          location: e.location,
          description: e.description,
          isRecurring: rule != null,
          isException: o.isException,
          allDay: e.allDay,
          reminders: reminders,
        ));
      }
    }
    result.sort((a, b) => a.interval.compareTo(b.interval));
    return result;
  }

  Future<CalendarEvent?> byId(String id) =>
      (_db.select(_db.calendarEvents)..where((e) => e.id.equals(id)))
          .getSingleOrNull();

  RecurrenceRule? _decodeRule(String? raw) {
    if (raw == null) return null;
    try {
      return RecurrenceRule.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------- conflitos

  /// Conflitos das ocorrências do rascunho (próximos 90 dias se recorrente)
  /// com a agenda. Ignora a própria série ([eventId]) ou apenas a própria
  /// ocorrência ([originalStart]) quando se edita uma ocorrência isolada.
  Future<List<Conflict>> conflictsFor(EventDraft d,
      {String? eventId, DateTime? originalStart}) async {
    final duration = d.end.difference(d.start);
    final horizon = d.rule == null ? d.end : d.start.add(const Duration(days: 90));
    final starts = d.rule == null
        ? [d.start]
        : d.rule!.occurrencesOverlapping(d.start, duration, d.start, horizon);
    if (starts.isEmpty) return const [];
    final existing = await entriesBetween(
        starts.first, starts.last.add(duration));
    final others = existing.where((x) {
      if (x.status == EventStatus.cancelado) return false;
      if (eventId == null || x.eventId != eventId) return true;
      // Mesma série: só ignora a própria ocorrência quando editada isoladamente.
      return originalStart != null && x.originalStart != originalStart;
    }).map((x) => x.toScheduled());
    final result = <Conflict>[];
    for (final s in starts) {
      result.addAll(ConflictDetector.against(
          ScheduledItem(
              id: 'novo', title: d.title, interval: TimeInterval(s, s.add(duration))),
          others));
      if (result.length >= 50) break;
    }
    return result;
  }

  // ------------------------------------------------------------- escrita

  CalendarEventsCompanion _companion(EventDraft d, {required DateTime now}) =>
      CalendarEventsCompanion(
        title: Value(d.title.trim()),
        description: Value(d.description),
        area: Value(d.area.name),
        location: Value(d.location),
        participants: Value(d.participants),
        notes: Value(d.notes),
        startAt: Value(d.start),
        endAt: Value(d.end),
        allDay: Value(d.allDay),
        recurrence: Value(d.rule == null ? null : jsonEncode(d.rule!.toJson())),
        reminders: Value(jsonEncode(d.reminders)),
        status: Value(d.status.name),
        sourceType: Value(d.sourceType),
        sourceId: Value(d.sourceId),
        updatedAt: Value(now),
      );

  Future<String> create(EventDraft d) async {
    final error = d.validate();
    if (error != null) throw ArgumentError(error);
    final id = _uuid.v4();
    final now = DateTime.now();
    await _db.transaction(() async {
      await _db.into(_db.calendarEvents).insert(_companion(d, now: now)
          .copyWith(id: Value(id), createdAt: Value(now)));
      await _db.logChange('event', id, 'insert');
    });
    return id;
  }

  /// Atualiza a série inteira com os dados do rascunho.
  Future<void> updateSeries(String id, EventDraft d) async {
    final error = d.validate();
    if (error != null) throw ArgumentError(error);
    final now = DateTime.now();
    await _db.transaction(() async {
      await (_db.update(_db.calendarEvents)..where((e) => e.id.equals(id)))
          .write(_companion(d, now: now));
      await _db.logChange('event', id, 'update');
    });
  }

  Future<void> setStatus(String id, EventStatus status) async {
    await (_db.update(_db.calendarEvents)..where((e) => e.id.equals(id))).write(
        CalendarEventsCompanion(
            status: Value(status.name), updatedAt: Value(DateTime.now())));
    await _db.logChange('event', id, 'update');
  }

  Future<void> moveSingle(String id, TimeInterval to) async {
    await (_db.update(_db.calendarEvents)..where((e) => e.id.equals(id))).write(
        CalendarEventsCompanion(
            startAt: Value(to.start),
            endAt: Value(to.end),
            updatedAt: Value(DateTime.now())));
    await _db.logChange('event', id, 'update');
  }

  /// Edição de uma ocorrência de uma série, conforme o escopo escolhido.
  Future<void> updateOccurrence({
    required CalendarEntry entry,
    required EventDraft draft,
    required EditScope scope,
  }) async {
    final error = draft.validate();
    if (error != null) throw ArgumentError(error);
    final row = await byId(entry.eventId);
    if (row == null) throw StateError('Evento não encontrado.');
    final rule = _decodeRule(row.recurrence);
    final now = DateTime.now();

    if (rule == null) {
      await updateSeries(row.id, draft);
      return;
    }

    switch (scope) {
      case EditScope.onlyThis:
        await _db.into(_db.eventExceptions).insert(
              EventExceptionsCompanion.insert(
                id: _uuid.v4(),
                eventId: row.id,
                originalStart: entry.originalStart,
                newStart: Value(draft.start),
                newEnd: Value(draft.end),
                title: Value(draft.title == row.title ? null : draft.title),
                updatedAt: now,
              ),
              onConflict: DoUpdate(
                (_) => EventExceptionsCompanion(
                  cancelled: const Value(false),
                  newStart: Value(draft.start),
                  newEnd: Value(draft.end),
                  title: Value(draft.title == row.title ? null : draft.title),
                  updatedAt: Value(now),
                ),
                target: [
                  _db.eventExceptions.eventId,
                  _db.eventExceptions.originalStart
                ],
              ),
            );
        await _db.logChange('event', row.id, 'update');

      case EditScope.thisAndFollowing:
        final truncated = rule.truncatedBefore(row.startAt, entry.originalStart);
        if (truncated == null) {
          // É a primeira ocorrência: equivale a editar a série toda.
          await updateSeries(row.id, draft);
          return;
        }
        final newRule = (draft.rule ?? rule).remainderFrom(row.startAt, entry.originalStart);
        await _db.transaction(() async {
          await (_db.update(_db.calendarEvents)..where((e) => e.id.equals(row.id)))
              .write(CalendarEventsCompanion(
                  recurrence: Value(jsonEncode(truncated.toJson())),
                  updatedAt: Value(now)));
          await (_db.delete(_db.eventExceptions)
                ..where((x) =>
                    x.eventId.equals(row.id) &
                    x.originalStart.isBiggerOrEqualValue(entry.originalStart)))
              .go();
          await create(draft.copyWith(rule: newRule));
          await _db.logChange('event', row.id, 'update');
        });

      case EditScope.all:
        // Aplica o novo horário do dia e a nova duração à série, mantendo a
        // data de início original da série.
        final start = DateTime(row.startAt.year, row.startAt.month,
            row.startAt.day, draft.start.hour, draft.start.minute);
        final end = start.add(draft.end.difference(draft.start));
        await updateSeries(row.id, draft.copyWith(start: start, end: end));
    }
  }

  Future<void> deleteOccurrence(CalendarEntry entry, EditScope scope) async {
    final row = await byId(entry.eventId);
    if (row == null) return;
    final rule = _decodeRule(row.recurrence);
    final now = DateTime.now();
    if (rule == null || scope == EditScope.all) {
      await deleteSeries(row.id);
      return;
    }
    if (scope == EditScope.onlyThis) {
      await _db.into(_db.eventExceptions).insert(
            EventExceptionsCompanion.insert(
              id: _uuid.v4(),
              eventId: row.id,
              originalStart: entry.originalStart,
              cancelled: const Value(true),
              updatedAt: now,
            ),
            onConflict: DoUpdate(
              (_) => EventExceptionsCompanion(
                  cancelled: const Value(true), updatedAt: Value(now)),
              target: [
                _db.eventExceptions.eventId,
                _db.eventExceptions.originalStart
              ],
            ),
          );
    } else {
      final truncated = rule.truncatedBefore(row.startAt, entry.originalStart);
      if (truncated == null) {
        await deleteSeries(row.id);
        return;
      }
      await (_db.update(_db.calendarEvents)..where((e) => e.id.equals(row.id)))
          .write(CalendarEventsCompanion(
              recurrence: Value(jsonEncode(truncated.toJson())),
              updatedAt: Value(now)));
    }
    await _db.logChange('event', row.id, 'update');
  }

  // ------------------------------------------------- integração de módulos

  Future<CalendarEvent?> bySource(String sourceType, String sourceId) =>
      (_db.select(_db.calendarEvents)
            ..where((e) =>
                e.sourceType.equals(sourceType) &
                e.sourceId.equals(sourceId) &
                e.deletedAt.isNull())
            ..limit(1))
          .getSingleOrNull();

  /// Cria ou atualiza o evento que representa um item de módulo (aula,
  /// expediente, treino, reunião, convite…) no calendário central.
  Future<String> upsertBySource(EventDraft d) async {
    final existing = await bySource(d.sourceType, d.sourceId!);
    if (existing == null) return create(d);
    await updateSeries(existing.id, d);
    return existing.id;
  }

  /// Cancela (ou restaura) uma ocorrência específica de uma série —
  /// usado por férias/feriados no trabalho, por exemplo.
  Future<void> setOccurrenceCancelled(
      String eventId, DateTime originalStart, bool cancelled) async {
    final now = DateTime.now();
    if (cancelled) {
      await _db.into(_db.eventExceptions).insert(
            EventExceptionsCompanion.insert(
              id: _uuid.v4(),
              eventId: eventId,
              originalStart: originalStart,
              cancelled: const Value(true),
              updatedAt: now,
            ),
            onConflict: DoUpdate(
              (_) => EventExceptionsCompanion(
                  cancelled: const Value(true), updatedAt: Value(now)),
              target: [
                _db.eventExceptions.eventId,
                _db.eventExceptions.originalStart
              ],
            ),
          );
    } else {
      await (_db.delete(_db.eventExceptions)
            ..where((x) =>
                x.eventId.equals(eventId) &
                x.originalStart.equals(originalStart) &
                x.cancelled.equals(true)))
          .go();
    }
    await _db.logChange('event', eventId, 'update');
  }

  Future<void> deleteBySource(String sourceType, String sourceId) async {
    final existing = await bySource(sourceType, sourceId);
    if (existing != null) await deleteSeries(existing.id);
  }

  /// Exclusão lógica (preserva histórico e permite sincronização).
  Future<void> deleteSeries(String id) async {
    final now = DateTime.now();
    await (_db.update(_db.calendarEvents)..where((e) => e.id.equals(id))).write(
        CalendarEventsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    await _db.logChange('event', id, 'delete');
  }
}
