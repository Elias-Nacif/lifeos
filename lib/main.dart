import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'app/app.dart';
import 'data/backup_service.dart';
import 'data/database.dart';
import 'data/event_repository.dart';
import 'data/settings_repository.dart';
import 'services/desktop_shell.dart';
import 'services/notification_service.dart';
import 'services/platform_files.dart';
import 'services/reminder_scheduler.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'pt_BR';
  await initializeDateFormatting('pt_BR');

  // Restauração agendada é aplicada ANTES de abrir o banco.
  final restoreMessage = await BackupService.applyPendingRestore();

  await DesktopShell.instance.init();

  final db = AppDatabase();
  final settingsRepo = SettingsRepository(db);
  final notifications = createPlatformNotificationService();
  try {
    await notifications.init();
  } catch (e) {
    debugPrint('Notificações indisponíveis: $e');
  }

  final scheduler = ReminderScheduler(
    db: db,
    events: EventRepository(db),
    settings: settingsRepo,
    notifications: notifications,
  );
  // Desktop: verifica a cada 30 s e mostra na hora. Celular: agenda no sistema.
  if (notifications.schedulesInSystem) {
    scheduler.startScheduling();
  } else {
    scheduler.start();
  }

  // Backup automático: ao abrir e verificado a cada hora (executa a cada 24 h).
  Future<void> autoBackup() async {
    try {
      final s = await settingsRepo.load();
      if (!s.autoBackup) return;
      final r = await BackupService(db).autoBackupIfDue(
        directory: await effectiveBackupDirectory(s.backupDirectory),
        lastBackup: s.lastBackupAt,
        keep: s.keepBackups,
      );
      if (r != null) await settingsRepo.setLastBackupAt(DateTime.now());
    } catch (e) {
      debugPrint('Backup automático falhou: $e');
    }
  }

  unawaited(autoBackup());
  final backupTimer = Timer.periodic(const Duration(hours: 1), (_) => autoBackup());

  final settingsSub = settingsRepo.watch().listen(
      (s) => DesktopShell.instance.closeToTray = s.closeToTray);

  Future<void> shutdown() async {
    backupTimer.cancel();
    await settingsSub.cancel();
    scheduler.dispose();
    await db.close();
  }

  DesktopShell.instance.beforeExit = shutdown;

  runApp(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      notificationServiceProvider.overrideWithValue(notifications),
    ],
    child: LifeOsApp(onDispose: scheduler.dispose, startupMessage: restoreMessage),
  ));
}
