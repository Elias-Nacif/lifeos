import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

/// Android/iOS. No celular não há "Salvar como…", pasta livre nem bandeja:
/// arquivos gerados são compartilhados (Drive, WhatsApp, e-mail, Arquivos…)
/// e os backups ficam numa pasta própria do app.
bool get isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Salva um arquivo gerado pelo app (relatório, exportação JSON).
///
/// * Desktop: abre o diálogo "Salvar como" e grava no local escolhido.
/// * Celular: grava em uma pasta temporária e abre o menu de compartilhar.
///
/// Devolve o caminho gravado, ou `null` se o usuário cancelou.
Future<String?> saveGeneratedFile({
  required String suggestedName,
  required String extension,
  required Future<Uint8List> Function() bytes,
}) async {
  if (isMobile) {
    final dir = await getTemporaryDirectory();
    final path = p.join(dir.path, suggestedName);
    await File(path).writeAsBytes(await bytes(), flush: true);
    await Share.shareXFiles([XFile(path)], subject: suggestedName);
    return path;
  }
  final loc = await getSaveLocation(
    suggestedName: suggestedName,
    acceptedTypeGroups: [
      XTypeGroup(label: extension.toUpperCase(), extensions: [extension])
    ],
  );
  if (loc == null) return null;
  final path = loc.path.toLowerCase().endsWith('.$extension')
      ? loc.path
      : '${loc.path}.$extension';
  await File(path).writeAsBytes(await bytes(), flush: true);
  return path;
}

/// Compartilha um arquivo existente (ex.: um backup) — só no celular faz
/// sentido; no desktop abre a pasta onde ele está.
Future<void> shareFile(String path) async {
  if (isMobile) {
    await Share.shareXFiles([XFile(path)], subject: p.basename(path));
  } else {
    await launchUrl(Uri.directory(p.dirname(path)));
  }
}

/// Abre um anexo de tarefa. No Android não é permitido abrir `file://`
/// diretamente: o arquivo é oferecido pelo menu de compartilhar/abrir com.
Future<void> openAttachment(String path) async {
  if (isMobile) {
    await Share.shareXFiles([XFile(path)]);
  } else {
    await launchUrl(Uri.file(path));
  }
}

/// No celular, o seletor de arquivos entrega uma cópia temporária: o anexo é
/// copiado para a pasta do app para não sumir quando o cache for limpo.
Future<String> keepAttachment(String pickedPath) async {
  if (!isMobile) return pickedPath;
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'anexos'));
  await dir.create(recursive: true);
  final target = p.join(dir.path, '${const Uuid().v4().substring(0, 8)}_${p.basename(pickedPath)}');
  await File(pickedPath).copy(target);
  return target;
}

/// Pasta de backup efetiva: a escolhida pelo usuário (desktop) ou, no
/// celular, uma pasta própria do app criada automaticamente.
Future<String?> effectiveBackupDirectory(String? chosen) async {
  if (chosen != null) return chosen;
  if (!isMobile) return null;
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'Backups'));
  await dir.create(recursive: true);
  return dir.path;
}

/// Copia um arquivo escolhido pelo usuário para a pasta do app antes de
/// agendar a restauração (no celular o arquivo escolhido é temporário).
Future<String> stableCopyForRestore(String pickedPath) async {
  if (!isMobile) return pickedPath;
  final dir = await getApplicationSupportDirectory();
  final target = p.join(dir.path, 'restaurar-${p.basename(pickedPath)}');
  await File(pickedPath).copy(target);
  return target;
}
