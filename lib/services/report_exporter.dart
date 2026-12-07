import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:lifeos_core/lifeos_core.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/report_service.dart';
import '../shared/format.dart';

/// Linhas tabulares comuns aos três formatos (seção 16.5).
List<List<String>> reportRows(PeriodReport r) {
  final t = r.totals;
  String h(int m) => formatMinutes(m).replaceAll('−', '-');
  return [
    ['Indicador', 'Valor'],
    ['Período', '${formatDate(t.from)} a ${formatDate(t.to)}'],
    ['Horas trabalhadas', h(t.workedMinutes)],
    ['Horas previstas de trabalho', h(t.expectedWorkMinutes)],
    ['Horas estudadas', h(t.studiedMinutes)],
    ['Horas de exercícios', h(t.exerciseMinutes)],
    ['Treinos realizados', '${t.exerciseSessions}'],
    ['Atividades da igreja', '${r.churchActivities} (${h(r.churchMinutes)})'],
    ['Eventos', '${r.eventsCount}'],
    ['Tarefas concluídas', '${r.tasksCompleted}'],
    ['Tarefas pendentes', '${r.tasksPending}'],
    ['Tarefas atrasadas', '${r.tasksOverdue}'],
    ['Tempo planejado (planejador)', h(t.plannedMinutes)],
    ['Tempo realizado (planejador)', h(t.doneMinutes)],
    [],
    ['Distribuição do tempo por área', ''],
    for (final e in r.minutesByArea.entries) [e.key.label, h(e.value)],
    if (r.weeks.isNotEmpty) ...[
      [],
      ['Semana', 'Trabalho', 'Estudo', 'Exercícios', 'Planejado', 'Realizado'],
      for (final w in r.weeks)
        [
          'a partir de ${w.label}',
          h(w.workedMinutes),
          h(w.studiedMinutes),
          h(w.exerciseMinutes),
          h(w.plannedMinutes),
          h(w.doneMinutes),
        ],
    ],
    if (r.goals.isNotEmpty) ...[
      [],
      ['Meta', 'Cumprimento'],
      for (final g in r.goals)
        [g.name, '${_n(g.done)} de ${_n(g.target)} ${g.unit} (${(g.ratio * 100).round()}%)'],
    ],
    if (r.projects.isNotEmpty) ...[
      [],
      ['Projeto', 'Progresso'],
      for (final p in r.projects) [p.name, '${(p.progress * 100).round()}% · ${p.open} tarefa(s) aberta(s)'],
    ],
  ];
}

String _n(num v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll('.', ',');

class ReportExporter {
  const ReportExporter._();

  /// CSV com ponto e vírgula (abre direto no Excel em pt-BR) e BOM UTF-8.
  static Uint8List csv(PeriodReport r) {
    String esc(String v) => v.contains(';') || v.contains('"') || v.contains('\n')
        ? '"${v.replaceAll('"', '""')}"'
        : v;
    final text = reportRows(r).map((row) => row.map(esc).join(';')).join('\r\n');
    return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(text)]);
  }

  static Uint8List xlsx(PeriodReport r) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    final sheet = excel['Relatório'];
    for (final row in reportRows(r)) {
      sheet.appendRow([for (final c in row) TextCellValue(c)]);
    }
    if (defaultSheet != null && defaultSheet != 'Relatório') excel.delete(defaultSheet);
    final bytes = excel.encode();
    if (bytes == null) throw StateError('Não foi possível gerar o arquivo XLSX.');
    return Uint8List.fromList(bytes);
  }

  static Future<Uint8List> pdf(PeriodReport r) async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
    final rows = reportRows(r);
    final blocks = <List<List<String>>>[[]];
    for (final row in rows) {
      if (row.isEmpty) {
        blocks.add([]);
      } else {
        blocks.last.add(row);
      }
    }
    final total = r.minutesByArea.values.fold<int>(0, (a, b) => a + b);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      header: (ctx) => pw.Text('LifeOS — ${r.title}',
          style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
      footer: (ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('Gerado em ${formatDateTime(DateTime.now())} · página ${ctx.pageNumber}/${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600))),
      build: (ctx) => [
        pw.SizedBox(height: 12),
        for (final b in blocks.where((b) => b.isNotEmpty)) ...[
          pw.TableHelper.fromTextArray(
            headers: b.first,
            data: b.skip(1).toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFF3A5F8F)),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignment: pw.Alignment.centerLeft,
          ),
          pw.SizedBox(height: 14),
        ],
        if (total > 0) ...[
          pw.Text('Distribuição do tempo', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          for (final e in r.minutesByArea.entries)
            pw.Row(children: [
              pw.SizedBox(width: 110, child: pw.Text(e.key.label, style: const pw.TextStyle(fontSize: 10))),
              pw.Expanded(
                child: pw.Container(
                  height: 8,
                  alignment: pw.Alignment.centerLeft,
                  child: pw.Container(
                    width: 300 * e.value / total,
                    color: PdfColor.fromInt(e.key.colorValue),
                  ),
                ),
              ),
              pw.SizedBox(width: 6),
              pw.Text('${(100 * e.value / total).round()}%', style: const pw.TextStyle(fontSize: 10)),
            ]),
        ],
      ],
    ));
    return doc.save();
  }
}

/// Exportação completa em JSON (portabilidade e base para sincronização).
Future<String> exportAllJson(Future<List<Map<String, Object?>>> Function(String table) read,
    List<String> tables) async {
  final out = <String, Object?>{
    'app': 'LifeOS',
    'formato': 1,
    'exportadoEm': DateTime.now().toIso8601String(),
  };
  for (final t in tables) {
    out[t] = await read(t);
  }
  return const JsonEncoder.withIndent('  ').convert(out);
}

LifeArea areaOfLabel(String label) =>
    LifeArea.values.firstWhere((a) => a.label == label, orElse: () => LifeArea.pessoal);
