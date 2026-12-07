
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/report_service.dart';
import '../../services/report_exporter.dart';
import '../../shared/form_dialog.dart';
import '../../shared/format.dart';
import '../../services/platform_files.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../../shared/responsive.dart';

final reportServiceProvider = Provider(
    (ref) => ReportService(ref.watch(databaseProvider), ref.watch(eventRepositoryProvider)));

/// Central de relatórios (seção 16): semanal e mensal, gráficos, histórico
/// (navegação por períodos anteriores) e exportação PDF/CSV/XLSX.
class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  bool _monthly = false;
  int _offset = 0;
  int _refresh = 0;
  Future<PeriodReport>? _future;
  String _key = '';

  (DateTime, DateTime, String) _period(int firstWeekday) {
    final now = DateTime.now();
    if (_monthly) {
      final from = DateTime(now.year, now.month + _offset);
      final to = DateTime(from.year, from.month + 1, 0);
      return (from, to, 'Relatório mensal — ${formatMonthYear(from)}');
    }
    final from = addDays(startOfWeek(now, firstWeekday: firstWeekday), 7 * _offset);
    final to = addDays(from, 6);
    return (from, to, 'Relatório semanal — ${formatDate(from)} a ${formatDate(to)}');
  }

  Future<void> _export(PeriodReport r, String ext) async {
    final stamp = '${r.totals.from.year}-${r.totals.from.month.toString().padLeft(2, '0')}-'
        '${r.totals.from.day.toString().padLeft(2, '0')}';
    final name = 'lifeos-relatorio-${_monthly ? 'mensal' : 'semanal'}-$stamp.$ext';
    await runAction(context, () async {
      await saveGeneratedFile(
        suggestedName: name,
        extension: ext,
        bytes: () async => switch (ext) {
          'csv' => ReportExporter.csv(r),
          'xlsx' => ReportExporter.xlsx(r),
          _ => await ReportExporter.pdf(r),
        },
      );
    }, success: isMobile ? null : 'Relatório exportado.');
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final (from, to, title) = _period(settings.firstWeekday);
    final key = '$_monthly|$_offset|$_refresh|${settings.firstWeekday}';
    if (key != _key || _future == null) {
      _key = key;
      _future = ref.read(reportServiceProvider).build(
          title: title, from: from, to: to, monthly: _monthly, firstWeekday: settings.firstWeekday);
    }
    return Scaffold(
      body: FutureBuilder<PeriodReport>(
        future: _future,
        builder: (context, snap) {
          final r = snap.data;
          return ListView(padding: const EdgeInsets.only(bottom: 48), children: [
            PageHeader(title: 'Relatórios', subtitle: title, actions: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Semanal')),
                  ButtonSegment(value: true, label: Text('Mensal')),
                ],
                selected: {_monthly},
                onSelectionChanged: (s) => setState(() {
                  _monthly = s.first;
                  _offset = 0;
                }),
              ),
              IconButton(
                  tooltip: 'Período anterior',
                  onPressed: () => setState(() => _offset--),
                  icon: const Icon(Icons.chevron_left)),
              OutlinedButton(
                  onPressed: _offset == 0 ? null : () => setState(() => _offset = 0),
                  child: const Text('Atual')),
              IconButton(
                  tooltip: 'Próximo período',
                  onPressed: () => setState(() => _offset++),
                  icon: const Icon(Icons.chevron_right)),
              IconButton(
                  tooltip: 'Atualizar',
                  onPressed: () => setState(() => _refresh++),
                  icon: const Icon(Icons.refresh)),
              if (r != null)
                PopupMenuButton<String>(
                  tooltip: 'Exportar',
                  onSelected: (ext) => _export(r, ext),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'pdf', child: Text('Exportar PDF')),
                    PopupMenuItem(value: 'xlsx', child: Text('Exportar planilha (XLSX)')),
                    PopupMenuItem(value: 'csv', child: Text('Exportar CSV')),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.file_download_outlined),
                      SizedBox(width: 6),
                      Text('Exportar'),
                    ]),
                  ),
                ),
            ]),
            if (snap.hasError)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Não foi possível gerar o relatório: ${snap.error}'),
              )
            else if (r == null)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else
              Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: _ReportBody(r: r, monthly: _monthly)),
          ]);
        },
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.r, required this.monthly});
  final PeriodReport r;
  final bool monthly;

  @override
  Widget build(BuildContext context) {
    final t = r.totals;
    final scheme = Theme.of(context).colorScheme;
    Widget stat(String label, String value, [Color? color]) => SizedBox(
          width: statWidth(context, 190),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 4),
                Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: color)),
              ]),
            ),
          ),
        );

    final areas = r.minutesByArea.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalArea = areas.fold<int>(0, (a, e) => a + e.value);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 12, runSpacing: 12, children: [
        stat('Horas trabalhadas', formatMinutes(t.workedMinutes)),
        stat('Horas estudadas', formatMinutes(t.studiedMinutes)),
        stat('Exercícios', '${formatMinutes(t.exerciseMinutes)} · ${t.exerciseSessions}×'),
        stat('Atividades da igreja', '${r.churchActivities}'),
        stat('Eventos', '${r.eventsCount}'),
        stat('Tarefas concluídas', '${r.tasksCompleted}', Colors.green.shade700),
        stat('Tarefas pendentes', '${r.tasksPending}'),
        stat('Atrasadas', '${r.tasksOverdue}', r.tasksOverdue > 0 ? scheme.error : null),
        stat('Planejado', formatMinutes(t.plannedMinutes)),
        stat('Realizado', formatMinutes(t.doneMinutes)),
      ]),
      const SizedBox(height: 16),
      LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 1000;
        final distribution = SectionCard(
          title: 'Distribuição do tempo (horas por área)',
          icon: Icons.pie_chart_outline,
          child: areas.isEmpty
              ? const EmptyHint('Sem compromissos no período.')
              : SizedBox(
                  // Celular: gráfico em cima e legenda embaixo.
                  height: isCompact(context) ? 430 : 260,
                  child: Flex(
                      direction: isCompact(context) ? Axis.vertical : Axis.horizontal,
                      children: [
                    Expanded(
                      child: PieChart(PieChartData(
                        sectionsSpace: 2,
                        centerSpaceRadius: 40,
                        sections: [
                          for (final e in areas)
                            PieChartSectionData(
                              value: e.value.toDouble(),
                              color: areaColor(e.key),
                              radius: 70,
                              title: '${(100 * e.value / totalArea).round()}%',
                              titleStyle: const TextStyle(
                                  color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                        ],
                      )),
                    ),
                    const SizedBox(width: 12),
                    Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final e in areas)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(children: [
                            AreaDot(e.key),
                            const SizedBox(width: 6),
                            Text('${e.key.label}: ${formatMinutes(e.value)}'),
                          ]),
                        ),
                    ]),
                  ]),
                ),
        );
        final byArea = SectionCard(
          title: 'Horas por categoria',
          icon: Icons.bar_chart,
          child: areas.isEmpty
              ? const EmptyHint('Sem dados.')
              : SizedBox(
                  height: 260,
                  child: BarChart(BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    gridData: const FlGridData(drawVerticalLine: false),
                    borderData: FlBorderData(show: false),
                    titlesData: _titles((v) {
                      final i = v.toInt();
                      if (i < 0 || i >= areas.length) return '';
                      final l = areas[i].key.label.split(' ').first;
                      // Celular: rótulos curtos para não se sobreporem.
                      return isCompact(context) && l.length > 4 ? '${l.substring(0, 3)}.' : l;
                    }),
                    barGroups: [
                      for (var i = 0; i < areas.length; i++)
                        BarChartGroupData(x: i, barRods: [
                          BarChartRodData(
                            toY: areas[i].value / 60,
                            color: areaColor(areas[i].key),
                            width: 22,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ]),
                    ],
                  )),
                ),
        );
        return wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: distribution),
                const SizedBox(width: 16),
                Expanded(child: byArea),
              ])
            : Column(children: [distribution, const SizedBox(height: 16), byArea]);
      }),
      if (monthly && r.weeks.isNotEmpty) ...[
        const SizedBox(height: 16),
        SectionCard(
          title: 'Evolução e comparação entre semanas (horas)',
          icon: Icons.stacked_bar_chart,
          trailing: Wrap(spacing: 12, children: [
            _legend(areaColor(LifeArea.trabalho), 'Trabalho'),
            _legend(areaColor(LifeArea.faculdade), 'Estudo'),
            _legend(areaColor(LifeArea.exercicios), 'Exercícios'),
          ]),
          child: SizedBox(
            height: 260,
            child: BarChart(BarChartData(
              alignment: BarChartAlignment.spaceAround,
              gridData: const FlGridData(drawVerticalLine: false),
              borderData: FlBorderData(show: false),
              titlesData: _titles((v) {
                final i = v.toInt();
                return i >= 0 && i < r.weeks.length ? r.weeks[i].label : '';
              }),
              barGroups: [
                for (var i = 0; i < r.weeks.length; i++)
                  BarChartGroupData(x: i, barsSpace: 4, barRods: [
                    BarChartRodData(toY: r.weeks[i].workedMinutes / 60, color: areaColor(LifeArea.trabalho), width: 12),
                    BarChartRodData(toY: r.weeks[i].studiedMinutes / 60, color: areaColor(LifeArea.faculdade), width: 12),
                    BarChartRodData(toY: r.weeks[i].exerciseMinutes / 60, color: areaColor(LifeArea.exercicios), width: 12),
                  ]),
              ],
            )),
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Planejado × realizado por semana (horas)',
          icon: Icons.show_chart,
          trailing: Wrap(spacing: 12, children: [
            _legend(scheme.primary, 'Planejado'),
            _legend(Colors.green.shade600, 'Realizado'),
          ]),
          child: SizedBox(
            height: 220,
            child: LineChart(LineChartData(
              minY: 0,
              gridData: const FlGridData(drawVerticalLine: false),
              borderData: FlBorderData(show: false),
              titlesData: _titles((v) {
                final i = v.toInt();
                return v == i.toDouble() && i >= 0 && i < r.weeks.length ? r.weeks[i].label : '';
              }),
              lineBarsData: [
                LineChartBarData(
                  spots: [for (var i = 0; i < r.weeks.length; i++) FlSpot(i.toDouble(), r.weeks[i].plannedMinutes / 60)],
                  color: scheme.primary,
                  barWidth: 3,
                ),
                LineChartBarData(
                  spots: [for (var i = 0; i < r.weeks.length; i++) FlSpot(i.toDouble(), r.weeks[i].doneMinutes / 60)],
                  color: Colors.green.shade600,
                  barWidth: 3,
                ),
              ],
            )),
          ),
        ),
      ],
      const SizedBox(height: 16),
      LayoutBuilder(builder: (context, c) {
        final goals = SectionCard(
          title: 'Cumprimento de metas',
          icon: Icons.flag_outlined,
          child: r.goals.isEmpty
              ? const EmptyHint('Sem metas mensuráveis no período.')
              : Column(children: [
                  for (final g in r.goals)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        SizedBox(width: cw(context, 220, 104), child: Text(g.name)),
                        Expanded(
                          child: LinearProgressIndicator(
                              value: g.ratio, minHeight: 8, borderRadius: BorderRadius.circular(4)),
                        ),
                        SizedBox(
                            width: cw(context, 170, 92),
                            child: Text('${_n(g.done)} de ${_n(g.target)} ${g.unit}', textAlign: TextAlign.end)),
                      ]),
                    ),
                ]),
        );
        final projects = SectionCard(
          title: 'Progresso dos projetos',
          icon: Icons.folder_outlined,
          child: r.projects.isEmpty
              ? const EmptyHint('Nenhum projeto.')
              : Column(children: [
                  for (final p in r.projects)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        AreaDot(p.area),
                        const SizedBox(width: 6),
                        SizedBox(width: cw(context, 200, 96), child: Text(p.name, overflow: TextOverflow.ellipsis)),
                        Expanded(
                          child: LinearProgressIndicator(
                              value: p.progress, minHeight: 8, color: areaColor(p.area),
                              borderRadius: BorderRadius.circular(4)),
                        ),
                        SizedBox(
                            width: cw(context, 120, 86),
                            child: Text('${(p.progress * 100).round()}% · ${p.open} aberta(s)',
                                textAlign: TextAlign.end)),
                      ]),
                    ),
                ]),
        );
        return c.maxWidth > 1000
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: goals),
                const SizedBox(width: 16),
                Expanded(child: projects),
              ])
            : Column(children: [goals, const SizedBox(height: 16), projects]);
      }),
    ]);
  }

  static FlTitlesData _titles(String Function(double) bottom) => FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 36,
            getTitlesWidget: (v, meta) => Text('${v.round()}h', style: const TextStyle(fontSize: 11)),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            interval: 1,
            getTitlesWidget: (v, meta) => Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(bottom(v), style: const TextStyle(fontSize: 11)),
            ),
          ),
        ),
      );

  static Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, color: c),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ]);
}

String _n(num v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll('.', ',');
