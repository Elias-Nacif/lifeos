import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:drift/native.dart';

import 'database.dart';

class BackupResult {
  const BackupResult(this.path, this.bytes);
  final String path;
  final int bytes;
}

class BackupInfo {
  const BackupInfo(this.file, this.createdAt, this.bytes);
  final File file;
  final DateTime createdAt;
  final int bytes;
  String get name => p.basename(file.path);
}

/// Backup local: manual, automático (com rotação), histórico, verificação de
/// integridade e restauração (aplicada na próxima abertura do app, antes de
/// o banco ser aberto, para nunca sobrescrever um arquivo em uso).
class BackupService {
  BackupService(this._db);
  final AppDatabase _db;

  static const _prefix = 'lifeos-backup-';
  static const restoreMarker = 'restauracao-pendente.json';

  static Future<String> databasePath() async =>
      p.join((await getApplicationSupportDirectory()).path, 'lifeos.sqlite');

  Future<BackupResult> backupNow(String directory, {String tag = ''}) async {
    final dir = Directory(directory);
    if (!await dir.exists()) {
      throw FileSystemException('Pasta de backup não encontrada', directory);
    }
    final integrity = await _db.integrityCheck();
    if (integrity.trim().toLowerCase() != 'ok') {
      throw StateError('O banco não passou na verificação de integridade: '
          '$integrity. Backup cancelado para não copiar dados corrompidos.');
    }
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final name = '$_prefix${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}$tag.sqlite';
    final target = p.join(directory, name);
    await _db.backupTo(target);
    final size = await File(target).length();
    if (size == 0) throw StateError('O arquivo de backup ficou vazio: $target');
    final check = await verifyFile(target);
    if (check != 'ok') throw StateError('O backup gerado não passou na verificação: $check');
    return BackupResult(target, size);
  }

  /// Backups existentes (mais recentes primeiro).
  Future<List<BackupInfo>> listBackups(String directory) async {
    final dir = Directory(directory);
    if (!await dir.exists()) return const [];
    final out = <BackupInfo>[];
    await for (final f in dir.list()) {
      if (f is File && p.basename(f.path).startsWith(_prefix) && f.path.endsWith('.sqlite')) {
        final st = await f.stat();
        out.add(BackupInfo(f, st.modified, st.size));
      }
    }
    out.sort((a, b) => b.name.compareTo(a.name));
    return out;
  }

  /// Verifica um arquivo de backup sem alterá-lo: abre uma CÓPIA temporária
  /// com o esquema atual (o que também testa a migração), roda
  /// `PRAGMA integrity_check` e confere as tabelas principais.
  static Future<String> verifyFile(String path) async {
    final tmpDir = await Directory.systemTemp.createTemp('lifeos-verif-');
    final copy = File(p.join(tmpDir.path, 'verif.sqlite'));
    AppDatabase? db;
    try {
      // Cabeçalho SQLite + user_version (versão do esquema do LifeOS, offset 60).
      final raf = await File(path).open();
      final header = await raf.read(100);
      await raf.close();
      if (header.length < 100 || String.fromCharCodes(header.sublist(0, 15)) != 'SQLite format 3') {
        return 'o arquivo não é um banco SQLite';
      }
      final userVersion = (header[60] << 24) | (header[61] << 16) | (header[62] << 8) | header[63];
      if (userVersion == 0) return 'o arquivo não é um banco do LifeOS';
      if (userVersion > AppDatabase.currentSchemaVersion) {
        return 'o backup é de uma versão mais nova do LifeOS (esquema $userVersion)';
      }
      await File(path).copy(copy.path);
      db = AppDatabase(NativeDatabase(copy));
      final integrity = await db.integrityCheck();
      if (integrity.trim().toLowerCase() != 'ok') return integrity;
      final rows = await db
          .customSelect("SELECT count(*) AS n FROM sqlite_master WHERE type='table' AND name='calendar_events'")
          .getSingle();
      if ((rows.data['n'] as int) == 0) return 'o arquivo não é um banco do LifeOS';
      return 'ok';
    } catch (e) {
      return 'não foi possível abrir: $e';
    } finally {
      await db?.close();
      try {
        await tmpDir.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Backup automático se o último tiver mais de [every]; mantém os [keep]
  /// mais recentes (rotação). Devolve o backup criado ou `null`.
  Future<BackupResult?> autoBackupIfDue({
    required String? directory,
    required DateTime? lastBackup,
    Duration every = const Duration(hours: 24),
    int keep = 10,
  }) async {
    if (directory == null) return null;
    final now = DateTime.now();
    if (lastBackup != null && now.difference(lastBackup) < every) return null;
    final r = await backupNow(directory, tag: '-auto');
    final all = await listBackups(directory);
    final autos = all.where((b) => b.name.contains('-auto')).toList();
    for (final old in autos.skip(keep)) {
      await old.file.delete();
    }
    return r;
  }

  /// Agenda a restauração: verifica o backup e grava um marcador. A troca do
  /// arquivo acontece em [applyPendingRestore], na próxima abertura do app.
  static Future<void> scheduleRestore(String backupPath) async {
    final check = await verifyFile(backupPath);
    if (check != 'ok') throw StateError('Backup inválido: $check');
    final dir = await getApplicationSupportDirectory();
    await File(p.join(dir.path, restoreMarker))
        .writeAsString(jsonEncode({'backup': backupPath, 'agendadoEm': DateTime.now().toIso8601String()}));
  }

  /// Chamado em `main()` ANTES de abrir o banco. Guarda o banco atual como
  /// "lifeos.sqlite.antes-da-restauracao-AAAAMMDDHHMMSS" e copia o backup.
  /// Devolve uma mensagem para o usuário, ou `null` se não havia restauração.
  static Future<String?> applyPendingRestore() async {
    final dir = await getApplicationSupportDirectory();
    final marker = File(p.join(dir.path, restoreMarker));
    if (!await marker.exists()) return null;
    try {
      final info = jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
      final backup = File(info['backup'] as String);
      if (!await backup.exists()) return 'Restauração cancelada: o arquivo de backup não existe mais.';
      if (await verifyFile(backup.path) != 'ok') return 'Restauração cancelada: o backup não passou na verificação.';
      final dbPath = await databasePath();
      final current = File(dbPath);
      final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[^0-9]'), '').substring(0, 14);
      if (await current.exists()) await current.copy('$dbPath.antes-da-restauracao-$stamp');
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final f = File('$dbPath$suffix');
        if (await f.exists()) await f.delete();
      }
      await backup.copy(dbPath);
      return 'Backup restaurado: ${p.basename(backup.path)}. O banco anterior foi guardado ao lado do atual.';
    } catch (e) {
      return 'Falha ao restaurar o backup: $e';
    } finally {
      if (await marker.exists()) await marker.delete();
    }
  }
}
