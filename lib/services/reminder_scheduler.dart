import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:lifeos_core/lifeos_core.dart';

import '../data/church_repository.dart';
import '../data/database.dart';
import '../data/finance_repository.dart';
import '../data/invite_repository.dart';
import '../data/work_repository.dart';
import '../data/event_repository.dart';
import '../data/settings_repository.dart';
import '../shared/format.dart';
import 'notification_service.dart';

/// Verifica periodicamente lembretes devidos e dispara notificações.
///
/// * Roda enquanto o app estiver aberto (inclusive minimizado).
/// * Cada notificação tem chave determinística gravada em
///   `sent_notifications` → nunca há duplicatas, mesmo após reiniciar.
/// * Lembretes que venceram há mais de [graceWindow] (ex.: app fechado) não
///   são disparados atrasados.
class ReminderScheduler {
  ReminderScheduler({
    required AppDatabase db,
    required EventRepository events,
    required SettingsRepository settings,
    required NotificationService notifications,
    this.interval = const Duration(seconds: 30),
    this.graceWindow = const Duration(minutes: 10),
  })  : _db = db,
        _events = events,
        _settings = settings,
        _notifications = notifications;

  final AppDatabase _db;
  final EventRepository _events;
  final SettingsRepository _settings;
  final NotificationService _notifications;
  final Duration interval;
  final Duration graceWindow;
  Timer? _timer;
  bool _running = false;
  late final InviteRepository _invites = InviteRepository(_db, _events);
  late final WorkRepository _work = WorkRepository(_db, _events);

  /// Horário do lembrete diário de oração.
  static const prayerReminderTime = LocalTime(7);

  void start() {
    _timer ??= Timer.periodic(interval, (_) => tick());
    tick();
  }

  /// Celular: em vez de verificar a cada 30 s, agenda no sistema os
  /// lembretes dos próximos dias. Recalcula ao abrir/voltar ao app, quando
  /// algum dado muda e a cada 15 min enquanto o app estiver aberto.
  void startScheduling() {
    _timer ??= Timer.periodic(const Duration(minutes: 15), (_) => reschedule());
    _changes ??= _db.tableUpdates().listen((updates) {
      if (updates.every((u) => u.table == 'sent_notifications')) return;
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 3), reschedule);
    });
    _lifecycle ??= AppLifecycleListener(onResume: reschedule);
    reschedule();
  }

  StreamSubscription<Set<TableUpdate>>? _changes;
  Timer? _debounce;
  AppLifecycleListener? _lifecycle;

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _debounce?.cancel();
    _changes?.cancel();
    _changes = null;
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  /// Recalcula e entrega ao sistema os lembretes futuros (celular).
  Future<int> reschedule([DateTime? at]) async {
    if (_running) return 0;
    _running = true;
    try {
      final settings = await _settings.load();
      if (!settings.notificationsEnabled) {
        await _notifications.replaceScheduled(const []);
        return 0;
      }
      final plan = await planAhead(at ?? DateTime.now(), finance: settings.financeEnabled);
      await _notifications.replaceScheduled(plan);
      return plan.length;
    } catch (e, st) {
      debugPrint('Agendamento de lembretes falhou: $e\n$st');
      return 0;
    } finally {
      _running = false;
    }
  }

  /// Lembretes dos próximos [horizon] dias, com as mesmas regras do desktop:
  /// compromissos (antecedência de cada lembrete), prazos de tarefas (24 h
  /// antes), convites pendentes (diários), ponto (entrada/saída previstas no
  /// contrato), oração do dia (07:00) e contas (véspera do vencimento, 09:00).
  ///
  /// Avisos cujo horário já passou mas ainda valem (ex.: prazo em menos de
  /// 24 h) saem uma única vez, logo em seguida — a chave fica registrada em
  /// `sent_notifications` para nunca repetir.
  @visibleForTesting
  Future<List<PlannedReminder>> planAhead(DateTime now,
      {bool finance = false, Duration horizon = const Duration(days: 7)}) async {
    final out = <PlannedReminder>[];
    final end = now.add(horizon);
    final soon = now.add(const Duration(seconds: 5));

    Future<void> add(String key, DateTime at, String title, String body,
        {bool catchUp = false}) async {
      if (at.isAfter(end)) return;
      if (at.isAfter(now)) {
        out.add(PlannedReminder(key: key, at: at, title: title, body: body));
      } else if (catchUp && !await _alreadySent(key)) {
        out.add(PlannedReminder(key: key, at: soon, title: title, body: body));
        await _markSent(key, now);
      }
    }

    // Compromissos.
    for (final e in await _events.entriesBetween(now, end.add(const Duration(days: 1)))) {
      if (e.status == EventStatus.cancelado) continue;
      for (final m in e.reminders) {
        await add(
          notificationKey(
              sourceType: 'event',
              sourceId: e.eventId,
              occurrenceStart: e.interval.start,
              minutesBefore: m),
          e.interval.start.subtract(Duration(minutes: m)),
          e.title,
          '${e.area.label} · ${formatTime(e.interval.start)}'
              '${e.location.isEmpty ? '' : ' · ${e.location}'}'
              '${e.isTentative ? ' (a confirmar)' : ''}',
        );
      }
    }

    // Prazos de tarefas: 24 h antes.
    final tasks = await (_db.select(_db.tasks)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.deadline.isBiggerThanValue(now) &
              t.deadline.isSmallerOrEqualValue(end.add(const Duration(hours: 24))) &
              t.status.isNotIn([TaskStatus.concluida.name, TaskStatus.cancelada.name])))
        .get();
    for (final t in tasks) {
      final d = t.deadline!;
      await add('task-deadline:${t.id}:${d.toIso8601String()}', d.subtract(const Duration(hours: 24)),
          'Prazo próximo: ${t.title}', 'Vence ${formatRelativeDateTime(d, d.subtract(const Duration(hours: 24)))}.',
          catchUp: true);
    }

    // Convites pendentes: um lembrete por dia até a decisão ou o evento.
    for (final inv in await _invites.openInvites()) {
      var sent = inv.remindersSent;
      DateTime? last = inv.lastReminderAt;
      for (var i = 0; i < 8; i++) {
        final next = InviteRules.nextReminder(
          status: inviteStatusOf(inv),
          receivedAt: inv.receivedAt,
          eventStart: inv.startAt,
          remindersSent: sent,
          lastReminderAt: last,
        );
        if (next == null || next.isAfter(end)) break;
        await add('convite:${inv.id}:$sent', next, 'Convite pendente: ${inv.title}',
            '${formatRelativeDateTime(inv.startAt, next)} — confirme ou recuse no LifeOS.',
            catchUp: true);
        sent++;
        last = next.isAfter(now) ? next : now;
      }
    }

    // Ponto: entrada e saída previstas em cada dia útil do contrato.
    final rows = await _work.contracts();
    if (rows.isNotEmpty) {
      final contracts = rows.map(toCoreContract).toList();
      final exceptions = await (_db.select(_db.workExceptions)
            ..where((x) =>
                x.date.isBiggerOrEqualValue(dateOnly(now)) & x.date.isSmallerOrEqualValue(end)))
          .get();
      final todayPunches = await _work.punchesBetween(dateOnly(now), addDays(dateOnly(now), 1));
      for (var day = dateOnly(now); !day.isAfter(end); day = addDays(day, 1)) {
        final active = WorkLedger.contractOn(contracts, day);
        if (active == null) continue;
        final c = rows.firstWhere((r) => r.id == active.id);
        if (!decodeIntList(c.workdays).contains(day.weekday)) continue;
        final off = exceptions.any((x) =>
            dateOnly(x.date) == day &&
            WorkExceptionKind.values
                .firstWhere((k) => k.name == x.kind, orElse: () => WorkExceptionKind.ausencia)
                .zeroesExpected);
        if (off) continue;
        final isToday = day == dateOnly(now);
        final key = day.toIso8601String();
        if (!(isToday && todayPunches.isNotEmpty)) {
          await add('ponto:entrada:$key', LocalTime.parse(c.startTime).on(day), 'Lembrete de ponto',
              'Hora de registrar a entrada (${c.name}).');
        }
        final open = todayPunches.isNotEmpty && toCorePunch(todayPunches.last).type.startsWork;
        if (!isToday || open || todayPunches.isEmpty) {
          await add('ponto:saida:$key', LocalTime.parse(c.endTime).on(day), 'Lembrete de ponto',
              'Hora de registrar a saída (${c.name}).');
        }
      }
    }

    // Oração do dia, às 07:00.
    final subjects = await (_db.select(_db.prayerSubjects)..where((x) => x.deletedAt.isNull())).get();
    if (subjects.isNotEmpty) {
      final byDay = prayerDistribution(subjects);
      for (var day = dateOnly(now); !day.isAfter(end); day = addDays(day, 1)) {
        final list = byDay[day.weekday] ?? const [];
        if (list.isEmpty) continue;
        await add('oracao:${day.toIso8601String()}', prayerReminderTime.on(day), 'Oração de hoje',
            list.map((x) => x.name).join(', '));
      }
    }

    // Contas a pagar: na véspera do vencimento, às 09:00.
    if (finance) {
      final bills = await (_db.select(_db.finTransactions)
            ..where((t) =>
                t.deletedAt.isNull() &
                t.paid.equals(false) &
                t.kind.equals('despesa') &
                t.dueDate.isBiggerOrEqualValue(dateOnly(now)) &
                t.dueDate.isSmallerOrEqualValue(end)))
          .get();
      for (final b in bills) {
        await add('conta:${b.id}', const LocalTime(9).on(addDays(dateOnly(b.dueDate!), -1)),
            'Conta a vencer: ${b.description}',
            '${formatMoney(b.amountCents)} · vence ${formatDate(b.dueDate!)}',
            catchUp: true);
      }
    }
    return out;
  }

  @visibleForTesting
  Future<int> tick([DateTime? at]) async {
    if (_running) return 0;
    _running = true;
    var fired = 0;
    try {
      final settings = await _settings.load();
      if (!settings.notificationsEnabled) return 0;
      final now = at ?? DateTime.now();
      final entries =
          await _events.entriesBetween(now, now.add(const Duration(days: 8)));
      for (final e in entries) {
        if (e.status == EventStatus.cancelado) continue;
        for (final m in e.reminders) {
          final fireAt = e.interval.start.subtract(Duration(minutes: m));
          if (fireAt.isAfter(now) || now.difference(fireAt) > graceWindow) {
            continue;
          }
          final key = notificationKey(
              sourceType: 'event',
              sourceId: e.eventId,
              occurrenceStart: e.interval.start,
              minutesBefore: m);
          if (await _alreadySent(key)) continue;
          await _notifications.show(
            title: e.title,
            body: '${e.area.label} · ${formatTime(e.interval.start)}'
                '${e.location.isEmpty ? '' : ' · ${e.location}'}'
                '${e.isTentative ? ' (a confirmar)' : ''}',
          );
          await _markSent(key, now);
          fired++;
        }
      }
      fired += await _taskDeadlines(now);
      fired += await _inviteReminders(now);
      fired += await _punchReminders(now);
      fired += await _prayerReminder(now);
      if (settings.financeEnabled) fired += await _billReminders(now);
    } catch (e, st) {
      // Nunca falhar silenciosamente: registra no log de depuração.
      debugPrint('ReminderScheduler falhou: $e\n$st');
    } finally {
      _running = false;
    }
    return fired;
  }

  /// Avisa uma vez quando o prazo de uma tarefa está a menos de 24 h.
  Future<int> _taskDeadlines(DateTime now) async {
    final tasks = await (_db.select(_db.tasks)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.deadline.isBiggerThanValue(now) &
              t.deadline.isSmallerOrEqualValue(now.add(const Duration(hours: 24))) &
              t.status.isNotIn([TaskStatus.concluida.name, TaskStatus.cancelada.name])))
        .get();
    var fired = 0;
    for (final t in tasks) {
      final key = 'task-deadline:${t.id}:${t.deadline!.toIso8601String()}';
      if (await _alreadySent(key)) continue;
      await _notifications.show(
          title: 'Prazo próximo: ${t.title}',
          body: 'Vence ${formatRelativeDateTime(t.deadline!, now)}.');
      await _markSent(key, now);
      fired++;
    }
    return fired;
  }

  /// Convites abertos: 1º lembrete no dia seguinte ao recebimento e depois
  /// a cada dia, até a confirmação/recusa ou o início do evento.
  Future<int> _inviteReminders(DateTime now) async {
    var fired = 0;
    for (final inv in await _invites.openInvites()) {
      final next = InviteRules.nextReminder(
        status: inviteStatusOf(inv),
        receivedAt: inv.receivedAt,
        eventStart: inv.startAt,
        remindersSent: inv.remindersSent,
        lastReminderAt: inv.lastReminderAt,
      );
      if (next == null || next.isAfter(now)) continue;
      final key = 'convite:${inv.id}:${inv.remindersSent}';
      if (await _alreadySent(key)) continue;
      await _notifications.show(
        title: 'Convite pendente: ${inv.title}',
        body: '${formatRelativeDateTime(inv.startAt, now)} — confirme ou recuse no LifeOS.',
      );
      await _markSent(key, now);
      await _invites.markReminderSent(inv.id, now);
      fired++;
    }
    return fired;
  }

  /// Lembretes de ponto no horário previsto de entrada e de saída.
  Future<int> _punchReminders(DateTime now) async {
    final rows = await _work.contracts();
    if (rows.isEmpty) return 0;
    final active = WorkLedger.contractOn(rows.map(toCoreContract).toList(), now);
    if (active == null) return 0;
    final c = rows.firstWhere((r) => r.id == active.id);
    if (!decodeIntList(c.workdays).contains(now.weekday)) return 0;
    final exceptions = await (_db.select(_db.workExceptions)
          ..where((e) => e.date.equals(dateOnly(now))))
        .get();
    if (exceptions.any((e) => WorkExceptionKind.values
        .firstWhere((k) => k.name == e.kind, orElse: () => WorkExceptionKind.ausencia)
        .zeroesExpected)) {
      return 0;
    }
    final today = await _work.punchesBetween(dateOnly(now), addDays(dateOnly(now), 1));
    final start = LocalTime.parse(c.startTime).on(now);
    final end = LocalTime.parse(c.endTime).on(now);
    var fired = 0;
    bool due(DateTime t) => !t.isAfter(now) && now.difference(t) <= graceWindow;
    if (due(start) && today.isEmpty) {
      final key = 'ponto:entrada:${dateOnly(now).toIso8601String()}';
      if (!await _alreadySent(key)) {
        await _notifications.show(
            title: 'Lembrete de ponto', body: 'Hora de registrar a entrada (${c.name}).');
        await _markSent(key, now);
        fired++;
      }
    }
    final open = today.isNotEmpty && toCorePunch(today.last).type.startsWork;
    if (due(end) && open) {
      final key = 'ponto:saida:${dateOnly(now).toIso8601String()}';
      if (!await _alreadySent(key)) {
        await _notifications.show(
            title: 'Lembrete de ponto', body: 'Hora de registrar a saída (${c.name}).');
        await _markSent(key, now);
        fired++;
      }
    }
    return fired;
  }

  /// Lista do dia de oração, uma vez por dia.
  Future<int> _prayerReminder(DateTime now) async {
    final at = prayerReminderTime.on(now);
    if (at.isAfter(now) || now.difference(at) > graceWindow) return 0;
    final key = 'oracao:${dateOnly(now).toIso8601String()}';
    if (await _alreadySent(key)) return 0;
    final subjects = await (_db.select(_db.prayerSubjects)
          ..where((s) => s.deletedAt.isNull()))
        .get();
    final today = prayerDistribution(subjects)[now.weekday] ?? const [];
    if (today.isEmpty) return 0;
    await _notifications.show(
        title: 'Oração de hoje', body: today.map((s) => s.name).join(', '));
    await _markSent(key, now);
    return 1;
  }

  /// Contas a pagar que vencem hoje ou amanhã.
  Future<int> _billReminders(DateTime now) async {
    final bills = await (_db.select(_db.finTransactions)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.paid.equals(false) &
              t.kind.equals('despesa') &
              t.dueDate.isBiggerOrEqualValue(dateOnly(now)) &
              t.dueDate.isSmallerThanValue(addDays(dateOnly(now), 2))))
        .get();
    var fired = 0;
    for (final b in bills) {
      final key = 'conta:${b.id}';
      if (await _alreadySent(key)) continue;
      await _notifications.show(
          title: 'Conta a vencer: ${b.description}',
          body: '${formatMoney(b.amountCents)} · vence ${formatDate(b.dueDate!)}');
      await _markSent(key, now);
      fired++;
    }
    return fired;
  }

  Future<bool> _alreadySent(String key) async =>
      (await (_db.select(_db.sentNotifications)..where((n) => n.key.equals(key)))
              .getSingleOrNull()) !=
          null;

  Future<void> _markSent(String key, DateTime at) => _db
      .into(_db.sentNotifications)
      .insertOnConflictUpdate(
          SentNotificationsCompanion.insert(key: key, sentAt: at));
}
