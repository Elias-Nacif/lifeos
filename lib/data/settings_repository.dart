import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:lifeos_core/lifeos_core.dart';

import 'database.dart';

/// Configurações do usuário (persistidas como pares chave/valor JSON).
class AppSettingsData {
  const AppSettingsData({
    required this.themeMode,
    required this.firstWeekday,
    required this.availability,
    required this.restPeriods,
    required this.planner,
    required this.backupDirectory,
    required this.defaultReminderMinutes,
    required this.notificationsEnabled,
    required this.financeEnabled,
    this.autoBackup = true,
    this.keepBackups = 10,
    this.lastBackupAt,
    this.closeToTray = true,
  });

  factory AppSettingsData.defaults() => AppSettingsData(
        themeMode: ThemeMode.system,
        firstWeekday: DateTime.monday,
        availability: WeeklyAvailability.defaults,
        restPeriods: const WeeklyAvailability({}),
        planner: const PlannerPreferences(),
        backupDirectory: null,
        defaultReminderMinutes: 15,
        notificationsEnabled: true,
        financeEnabled: false,
      );

  final ThemeMode themeMode;
  final int firstWeekday;

  /// Horários em que o planejador pode posicionar atividades.
  final WeeklyAvailability availability;

  /// Períodos de descanso protegidos (nunca recebem blocos do planejador).
  final WeeklyAvailability restPeriods;
  final PlannerPreferences planner;
  final String? backupDirectory;
  final int defaultReminderMinutes;
  final bool notificationsEnabled;

  /// Módulo financeiro opcional.
  final bool financeEnabled;

  /// Backup automático diário (com rotação) na pasta escolhida.
  final bool autoBackup;
  final int keepBackups;
  final DateTime? lastBackupAt;

  /// Fechar a janela mantém o LifeOS na bandeja do sistema (lembretes ativos).
  final bool closeToTray;
}

class SettingsRepository {
  SettingsRepository(this._db);
  final AppDatabase _db;

  static const kTheme = 'theme';
  static const kFirstWeekday = 'firstWeekday';
  static const kAvailability = 'availability';
  static const kRest = 'restPeriods';
  static const kPlanner = 'planner';
  static const kBackupDir = 'backupDirectory';
  static const kDefaultReminder = 'defaultReminder';
  static const kNotifications = 'notifications';
  static const kFinance = 'financeEnabled';
  static const kAutoBackup = 'autoBackup';
  static const kKeepBackups = 'keepBackups';
  static const kLastBackup = 'lastBackupAt';
  static const kCloseToTray = 'closeToTray';

  Stream<AppSettingsData> watch() =>
      _db.select(_db.appSettings).watch().map(_fromRows);

  Future<AppSettingsData> load() async =>
      _fromRows(await _db.select(_db.appSettings).get());

  AppSettingsData _fromRows(List<SettingRow> rows) {
    final map = {for (final r in rows) r.key: r.value};
    final d = AppSettingsData.defaults();
    T read<T>(String key, T Function(Object? json) parse, T fallback) {
      final raw = map[key];
      if (raw == null) return fallback;
      try {
        return parse(jsonDecode(raw));
      } catch (_) {
        return fallback; // valor corrompido: usa o padrão sem travar o app
      }
    }

    return AppSettingsData(
      themeMode: read(kTheme, (j) => ThemeMode.values.byName(j! as String),
          d.themeMode),
      firstWeekday:
          read(kFirstWeekday, (j) => (j! as num).toInt(), d.firstWeekday),
      availability: read(
          kAvailability,
          (j) => WeeklyAvailability.fromJson(j! as Map<String, dynamic>),
          d.availability),
      restPeriods: read(
          kRest,
          (j) => WeeklyAvailability.fromJson(j! as Map<String, dynamic>),
          d.restPeriods),
      planner: read(
          kPlanner,
          (j) => PlannerPreferences.fromJson(j! as Map<String, dynamic>),
          d.planner),
      backupDirectory: read<String?>(kBackupDir, (j) => j as String?, null),
      defaultReminderMinutes: read(kDefaultReminder,
          (j) => (j! as num).toInt(), d.defaultReminderMinutes),
      notificationsEnabled:
          read(kNotifications, (j) => j! as bool, d.notificationsEnabled),
      financeEnabled: read(kFinance, (j) => j! as bool, d.financeEnabled),
      autoBackup: read(kAutoBackup, (j) => j! as bool, d.autoBackup),
      keepBackups: read(kKeepBackups, (j) => (j! as num).toInt(), d.keepBackups),
      lastBackupAt: read<DateTime?>(kLastBackup, (j) => j == null ? null : DateTime.parse(j as String), null),
      closeToTray: read(kCloseToTray, (j) => j! as bool, d.closeToTray),
    );
  }

  Future<void> _put(String key, Object? value) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(AppSettingsCompanion.insert(
        key: key,
        value: jsonEncode(value),
        updatedAt: DateTime.now(),
      ));

  Future<void> setThemeMode(ThemeMode m) => _put(kTheme, m.name);
  Future<void> setFirstWeekday(int d) => _put(kFirstWeekday, d);
  Future<void> setAvailability(WeeklyAvailability a) =>
      _put(kAvailability, a.toJson());
  Future<void> setRestPeriods(WeeklyAvailability a) => _put(kRest, a.toJson());
  Future<void> setPlanner(PlannerPreferences p) => _put(kPlanner, p.toJson());
  Future<void> setBackupDirectory(String? dir) => _put(kBackupDir, dir);
  Future<void> setDefaultReminder(int minutes) =>
      _put(kDefaultReminder, minutes);
  Future<void> setNotificationsEnabled(bool v) => _put(kNotifications, v);
  Future<void> setFinanceEnabled(bool v) => _put(kFinance, v);
  Future<void> setAutoBackup(bool v) => _put(kAutoBackup, v);
  Future<void> setKeepBackups(int v) => _put(kKeepBackups, v);
  Future<void> setLastBackupAt(DateTime v) => _put(kLastBackup, v.toIso8601String());
  Future<void> setCloseToTray(bool v) => _put(kCloseToTray, v);
}
