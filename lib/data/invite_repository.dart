import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'event_repository.dart';

const _uuid = Uuid();

InviteStatus inviteStatusOf(Invite i) => InviteStatus.values
    .firstWhere((s) => s.name == i.status, orElse: () => InviteStatus.pendente);

class InviteDraft {
  const InviteDraft({
    required this.title,
    required this.start,
    required this.end,
    this.area = LifeArea.pessoal,
    this.description = '',
    this.location = '',
    this.participants = '',
    this.notes = '',
  });

  factory InviteDraft.fromRow(Invite i) => InviteDraft(
        title: i.title,
        start: i.startAt,
        end: i.endAt,
        area: LifeArea.fromName(i.area),
        description: i.description,
        location: i.location,
        participants: i.participants,
        notes: i.notes,
      );

  final String title;
  final DateTime start;
  final DateTime end;
  final LifeArea area;
  final String description;
  final String location;
  final String participants;
  final String notes;
}

/// Convites: diferentes de compromissos confirmados. Enquanto abertos,
/// aparecem na agenda como "a confirmar" (não bloqueiam o planejador, mas
/// geram alertas de possível conflito). Confirmados viram compromissos.
class InviteRepository {
  InviteRepository(this._db, this._events);
  final AppDatabase _db;
  final EventRepository _events;

  Stream<List<Invite>> watchAll() => (_db.select(_db.invites)
        ..where((i) => i.deletedAt.isNull())
        ..orderBy([(i) => OrderingTerm(expression: i.startAt)]))
      .watch();

  Future<List<Invite>> openInvites() => (_db.select(_db.invites)
        ..where((i) =>
            i.deletedAt.isNull() &
            i.status.isIn([InviteStatus.recebido.name, InviteStatus.pendente.name])))
      .get();

  static EventStatus eventStatusFor(InviteStatus s) => switch (s) {
        InviteStatus.confirmado => EventStatus.confirmado,
        InviteStatus.recusado || InviteStatus.cancelado => EventStatus.cancelado,
        _ => EventStatus.tentativo,
      };

  Future<String> save(InviteDraft d, {String? id}) async {
    if (d.title.trim().isEmpty) throw ArgumentError('Informe o título do convite.');
    if (!d.end.isAfter(d.start)) throw ArgumentError('O fim deve ser depois do início.');
    final now = DateTime.now();
    final inviteId = id ?? _uuid.v4();
    final current = id == null
        ? null
        : await (_db.select(_db.invites)..where((i) => i.id.equals(id))).getSingleOrNull();
    final status = current == null ? InviteStatus.recebido : inviteStatusOf(current);
    final eventId = await _events.upsertBySource(EventDraft(
      title: d.title.trim(),
      area: d.area,
      start: d.start,
      end: d.end,
      location: d.location,
      participants: d.participants,
      description: d.description,
      notes: d.notes,
      status: eventStatusFor(status),
      reminders: const [60],
      sourceType: 'convite',
      sourceId: inviteId,
    ));
    final c = InvitesCompanion(
      title: Value(d.title.trim()),
      description: Value(d.description),
      location: Value(d.location),
      participants: Value(d.participants),
      notes: Value(d.notes),
      area: Value(d.area.name),
      startAt: Value(d.start),
      endAt: Value(d.end),
      eventId: Value(eventId),
      updatedAt: Value(now),
    );
    if (current == null) {
      await _db.into(_db.invites).insert(c.copyWith(
            id: Value(inviteId),
            status: Value(InviteStatus.recebido.name),
            receivedAt: Value(now),
            createdAt: Value(now),
          ));
    } else {
      await (_db.update(_db.invites)..where((i) => i.id.equals(inviteId))).write(c);
    }
    await _db.logChange('invite', inviteId, current == null ? 'insert' : 'update');
    return inviteId;
  }

  Future<void> setStatus(String id, InviteStatus to) async {
    final inv = await (_db.select(_db.invites)..where((i) => i.id.equals(id))).getSingle();
    final from = inviteStatusOf(inv);
    if (from == to) return;
    if (!InviteRules.canTransition(from, to)) {
      throw ArgumentError('Não é possível passar de "${from.label}" para "${to.label}".');
    }
    await (_db.update(_db.invites)..where((i) => i.id.equals(id))).write(
        InvitesCompanion(status: Value(to.name), updatedAt: Value(DateTime.now())));
    if (inv.eventId != null) await _events.setStatus(inv.eventId!, eventStatusFor(to));
    await _db.logChange('invite', id, 'update');
  }

  Future<void> markReminderSent(String id, DateTime at) => _db.customUpdate(
        'UPDATE invites SET reminders_sent = reminders_sent + 1, last_reminder_at = ? '
        'WHERE id = ?',
        variables: [Variable.withDateTime(at), Variable.withString(id)],
        updates: {_db.invites},
      );

  Future<void> delete(String id) async {
    await _events.deleteBySource('convite', id);
    await (_db.update(_db.invites)..where((i) => i.id.equals(id)))
        .write(InvitesCompanion(deletedAt: Value(DateTime.now())));
    await _db.logChange('invite', id, 'delete');
  }
}
