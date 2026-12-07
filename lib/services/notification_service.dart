import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Lembrete calculado com antecedência (usado no celular, onde quem dispara a
/// notificação é o sistema, mesmo com o app fechado).
class PlannedReminder {
  const PlannedReminder({
    required this.key,
    required this.at,
    required this.title,
    required this.body,
  });

  /// Chave determinística (a mesma usada no desktop em `sent_notifications`).
  final String key;
  final DateTime at;
  final String title;
  final String body;

  /// Identificador numérico estável derivado da chave (FNV-1a, 31 bits):
  /// reagendar o mesmo lembrete substitui o anterior em vez de duplicar.
  int get id {
    var h = 0x811c9dc5;
    for (final c in key.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h & 0x7fffffff;
  }
}

/// Abstração de notificações.
/// * Desktop: o app verifica os lembretes a cada 30 s e mostra na hora
///   ([DesktopNotificationService]).
/// * Celular: o app calcula os próximos lembretes e os entrega ao sistema
///   ([MobileNotificationService]); eles chegam com o app fechado.
abstract class NotificationService {
  Future<void> init();
  Future<void> show({required String title, required String body});

  /// `true` quando o sistema operacional dispara os lembretes agendados.
  bool get schedulesInSystem => false;

  /// Substitui todos os lembretes agendados pelos informados.
  Future<void> replaceScheduled(List<PlannedReminder> reminders) async {}
}

class DesktopNotificationService extends NotificationService {
  bool _ready = false;

  @override
  Future<void> init() async {
    if (!(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) return;
    await localNotifier.setup(
      appName: 'LifeOS',
      shortcutPolicy: ShortcutPolicy.requireCreate,
    );
    _ready = true;
  }

  @override
  Future<void> show({required String title, required String body}) async {
    if (!_ready) return;
    await LocalNotification(title: title, body: body).show();
  }
}

/// Android/iOS: notificações agendadas no sistema (flutter_local_notifications).
class MobileNotificationService extends NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _exact = true;

  /// Limite de alarmes pendentes (o Android aceita até ~500 por app).
  static const maxScheduled = 120;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'lembretes',
      'Lembretes',
      channelDescription: 'Compromissos, prazos, convites, oração, ponto e contas',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  @override
  bool get schedulesInSystem => _ready;

  @override
  Future<void> init() async {
    tzdata.initializeTimeZones();
    await _plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    ));
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      await android.requestNotificationsPermission();
      // Alarme exato: o lembrete chega na hora certa mesmo em economia de
      // bateria. Se o sistema não permitir, usa o modo aproximado.
      _exact = await android.canScheduleExactNotifications() ?? false;
      if (!_exact) {
        await android.requestExactAlarmsPermission();
        _exact = await android.canScheduleExactNotifications() ?? false;
      }
    }
    _ready = true;
  }

  @override
  Future<void> show({required String title, required String body}) async {
    if (!_ready) return;
    await _plugin.show(
        DateTime.now().millisecondsSinceEpoch & 0x7fffffff, title, body, _details);
  }

  @override
  Future<void> replaceScheduled(List<PlannedReminder> reminders) async {
    if (!_ready) return;
    await _plugin.cancelAll();
    final now = DateTime.now();
    final upcoming = reminders.where((r) => r.at.isAfter(now)).toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    for (final r in upcoming.take(maxScheduled)) {
      final when = tz.TZDateTime.from(r.at.toUtc(), tz.UTC);
      try {
        await _plugin.zonedSchedule(r.id, r.title, r.body, when, _details,
            androidScheduleMode: _exact
                ? AndroidScheduleMode.exactAllowWhileIdle
                : AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (e) {
        debugPrint('Falha ao agendar "${r.title}": $e');
      }
    }
  }
}

/// Usado em testes e plataformas sem suporte: apenas registra.
class LoggingNotificationService extends NotificationService {
  final List<String> shown = [];
  final List<PlannedReminder> scheduled = [];
  final bool scheduling;

  LoggingNotificationService({this.scheduling = false});

  @override
  Future<void> init() async {}

  @override
  bool get schedulesInSystem => scheduling;

  @override
  Future<void> show({required String title, required String body}) async {
    shown.add('$title — $body');
    debugPrint('[notificação] $title — $body');
  }

  @override
  Future<void> replaceScheduled(List<PlannedReminder> reminders) async {
    scheduled
      ..clear()
      ..addAll(reminders);
  }
}

NotificationService createPlatformNotificationService() {
  if (kIsWeb) return LoggingNotificationService();
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    return DesktopNotificationService();
  }
  if (Platform.isAndroid || Platform.isIOS) return MobileNotificationService();
  return LoggingNotificationService();
}
