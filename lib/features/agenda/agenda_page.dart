import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/database.dart';
import '../../data/event_repository.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import 'event_editor.dart';
import 'time_grid.dart';
import '../../shared/responsive.dart';

enum AgendaView {
  dia('Dia'),
  semana('Semana'),
  mes('Mês'),
  lista('Cronológica'),
  linha('Linha do tempo');

  const AgendaView(this.label);
  final String label;
}

class AgendaPage extends ConsumerStatefulWidget {
  const AgendaPage({super.key});

  @override
  ConsumerState<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends ConsumerState<AgendaPage> {
  AgendaView _view = AgendaView.semana;
  bool _viewChosen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // No celular a visão inicial é o dia (a semana inteira fica apertada);
    // as outras visões continuam disponíveis no seletor.
    if (!_viewChosen) {
      _viewChosen = true;
      if (isCompact(context)) _view = AgendaView.dia;
    }
  }
  DateTime _focus = dateOnly(DateTime.now());
  bool _showDeadlines = true;

  DateRange _range(int firstWeekday) {
    switch (_view) {
      case AgendaView.dia:
        return DateRange.day(_focus);
      case AgendaView.semana:
      case AgendaView.linha:
        final s = startOfWeek(_focus, firstWeekday: firstWeekday);
        return DateRange(s, addDays(s, 7));
      case AgendaView.mes:
        final s = startOfWeek(startOfMonth(_focus), firstWeekday: firstWeekday);
        return DateRange(s, addDays(s, 42));
      case AgendaView.lista:
        return DateRange(_focus, addDays(_focus, 30));
    }
  }

  void _shift(int dir) => setState(() {
        _focus = switch (_view) {
          AgendaView.dia => addDays(_focus, dir),
          AgendaView.semana || AgendaView.linha => addDays(_focus, 7 * dir),
          AgendaView.mes => DateTime(_focus.year, _focus.month + dir, 1),
          AgendaView.lista => addDays(_focus, 30 * dir),
        };
      });

  String _title(DateRange r) => switch (_view) {
        AgendaView.dia => formatLongDate(_focus),
        AgendaView.mes => formatMonthYear(_focus),
        _ => '${formatDateShort(r.start)} – '
            '${formatDateShort(addDays(r.end, -1))}',
      };

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final range = _range(settings.firstWeekday);
    final filter = ref.watch(areaFilterProvider);
    final showCancelled = ref.watch(showCancelledProvider);
    final entriesAsync = ref.watch(calendarEntriesProvider(range));
    final tasks = ref.watch(tasksProvider).valueOrNull ?? const <Task>[];

    final entries = (entriesAsync.valueOrNull ?? const <CalendarEntry>[])
        .where((e) =>
            filter.contains(e.area) &&
            (showCancelled || e.status != EventStatus.cancelado))
        .toList();
    final deadlines = !_showDeadlines
        ? const <Task>[]
        : tasks
            .where((t) =>
                t.deadline != null &&
                t.parentId == null &&
                filter.contains(LifeArea.fromName(t.area)) &&
                !TaskStatus.fromName(t.status).isClosed &&
                !t.deadline!.isBefore(range.start) &&
                t.deadline!.isBefore(range.end))
            .toList();

    void openNew([DateTime? at]) =>
        openEventEditor(context, ref, initialStart: at);
    void openEntry(CalendarEntry e) => openEventEditor(context, ref, entry: e);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openNew(),
        icon: const Icon(Icons.add),
        label: const Text('Novo compromisso'),
      ),
      body: Column(
        children: [
          PageHeader(
            title: 'Agenda',
            subtitle: _title(range),
            actions: [
              IconButton(
                  tooltip: 'Anterior',
                  onPressed: () => _shift(-1),
                  icon: const Icon(Icons.chevron_left)),
              OutlinedButton(
                  onPressed: () =>
                      setState(() => _focus = dateOnly(DateTime.now())),
                  child: const Text('Hoje')),
              IconButton(
                  tooltip: 'Próximo',
                  onPressed: () => _shift(1),
                  icon: const Icon(Icons.chevron_right)),
              SegmentedButton<AgendaView>(
                showSelectedIcon: false,
                segments: [
                  for (final v in AgendaView.values)
                    ButtonSegment(value: v, label: Text(v.label)),
                ],
                selected: {_view},
                onSelectionChanged: (s) => setState(() => _view = s.first),
              ),
            ],
          ),
          _FilterBar(
            showDeadlines: _showDeadlines,
            onToggleDeadlines: (v) => setState(() => _showDeadlines = v),
          ),
          if (entriesAsync.hasError)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Erro ao carregar a agenda: ${entriesAsync.error}'),
            ),
          Expanded(
            child: switch (_view) {
              AgendaView.dia => TimeGrid(
                  days: [_focus],
                  entries: entries,
                  onTapEntry: openEntry,
                  onTapEmpty: openNew),
              AgendaView.semana => TimeGrid(
                  days: [for (var i = 0; i < 7; i++) addDays(range.start, i)],
                  entries: entries,
                  onTapEntry: openEntry,
                  onTapEmpty: openNew),
              AgendaView.mes => _MonthGrid(
                  start: range.start,
                  month: _focus.month,
                  entries: entries,
                  deadlines: deadlines,
                  onTapDay: (d) => setState(() {
                        _focus = d;
                        _view = AgendaView.dia;
                      }),
                ),
              AgendaView.lista => _ChronoList(
                  range: range,
                  entries: entries,
                  deadlines: deadlines,
                  onTapEntry: openEntry),
              AgendaView.linha => _Timeline(
                  range: range,
                  entries: entries.where((e) => e.blocksTime || e.isTentative).toList(),
                  onTapEntry: openEntry),
            },
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar({required this.showDeadlines, required this.onToggleDeadlines});
  final bool showDeadlines;
  final ValueChanged<bool> onToggleDeadlines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(areaFilterProvider);
    final financeEnabled = ref.watch(settingsProvider).financeEnabled;
    return _chipsBar(context, Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final a in LifeArea.values)
            if (a != LifeArea.financas || financeEnabled)
              FilterChip(
                avatar: AreaDot(a),
                label: Text(a.label),
                selected: filter.contains(a),
                onSelected: (sel) {
                  final next = {...filter};
                  if (sel) {
                    next.add(a);
                  } else {
                    next.remove(a);
                  }
                  ref.read(areaFilterProvider.notifier).state = next;
                },
              ),
          FilterChip(
            avatar: const Icon(Icons.flag_outlined, size: 16),
            label: const Text('Prazos de tarefas'),
            selected: showDeadlines,
            onSelected: onToggleDeadlines,
          ),
          FilterChip(
            label: const Text('Cancelados'),
            selected: ref.watch(showCancelledProvider),
            onSelected: (v) => ref.read(showCancelledProvider.notifier).state = v,
          ),
          TextButton(
            onPressed: () => ref.read(areaFilterProvider.notifier).state =
                filter.length == LifeArea.values.length
                    ? <LifeArea>{}
                    : LifeArea.values.toSet(),
            child: Text(filter.length == LifeArea.values.length
                ? 'Limpar filtros'
                : 'Todas as áreas'),
          ),
        ],
      ),
    );
  }
}

/// Filtros: em linhas no computador; no celular, uma faixa com rolagem
/// lateral para não ocupar meia tela.
Widget _chipsBar(BuildContext context, Wrap chips) => isCompact(context)
    ? SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(children: [
          for (final c in chips.children) ...[c, const SizedBox(width: 6)],
        ]),
      )
    : Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 8), child: chips);

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.start,
    required this.month,
    required this.entries,
    required this.deadlines,
    required this.onTapDay,
  });
  final DateTime start;
  final int month;
  final List<CalendarEntry> entries;
  final List<Task> deadlines;
  final ValueChanged<DateTime> onTapDay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = DateTime.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(children: [
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(weekdayShortPt[addDays(start, i).weekday]!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ),
            ),
        ]),
        Expanded(
          child: Column(children: [
            for (var w = 0; w < 6; w++)
              Expanded(
                child: Row(children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(child: () {
                      final d = addDays(start, w * 7 + i);
                      final dayRange = TimeInterval(d, addDays(d, 1));
                      final items =
                          entries.where((e) => e.interval.overlaps(dayRange)).toList();
                      final due = deadlines
                          .where((t) => isSameDay(t.deadline!, d))
                          .toList();
                      final total = items.length + due.length;
                      return InkWell(
                        onTap: () => onTapDay(d),
                        child: Container(
                          margin: const EdgeInsets.all(2),
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: isSameDay(d, today)
                                    ? scheme.primary
                                    : scheme.outlineVariant.withValues(alpha: 0.5)),
                            color: d.month == month
                                ? null
                                : scheme.surfaceContainerHighest.withValues(alpha: 0.3),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${d.day}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: d.month == month
                                        ? null
                                        : scheme.onSurfaceVariant,
                                  )),
                              for (final t in due.take(1))
                                Text('⚑ ${t.title}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11, color: scheme.error)),
                              for (final e in items.take(due.isEmpty ? 3 : 2))
                                Row(children: [
                                  AreaDot(e.area, size: 7),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      '${e.allDay ? '' : '${formatTime(e.interval.start)} '}${e.title}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ]),
                              if (total > 3)
                                Text('+${total - 3}',
                                    style: TextStyle(
                                        fontSize: 11, color: scheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      );
                    }()),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _ChronoList extends StatelessWidget {
  const _ChronoList({
    required this.range,
    required this.entries,
    required this.deadlines,
    required this.onTapEntry,
  });
  final DateRange range;
  final List<CalendarEntry> entries;
  final List<Task> deadlines;
  final ValueChanged<CalendarEntry> onTapEntry;

  @override
  Widget build(BuildContext context) {
    final days = <DateTime>[];
    for (var d = range.start; d.isBefore(range.end); d = addDays(d, 1)) {
      final dr = TimeInterval(d, addDays(d, 1));
      if (entries.any((e) => e.interval.overlaps(dr)) ||
          deadlines.any((t) => isSameDay(t.deadline!, d))) {
        days.add(d);
      }
    }
    if (days.isEmpty) {
      return const Center(child: EmptyHint('Nenhum compromisso no período.'));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 96),
      children: [
        for (final d in days) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 6),
            child: Text(formatDayHeader(d),
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ),
          for (final t in deadlines.where((t) => isSameDay(t.deadline!, d)))
            ListTile(
              dense: true,
              leading: Icon(Icons.flag, color: Theme.of(context).colorScheme.error),
              title: Text('Prazo: ${t.title}'),
              subtitle: Text(formatTime(t.deadline!)),
            ),
          for (final e in entries.where(
              (e) => e.interval.overlaps(TimeInterval(d, addDays(d, 1)))))
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                onTap: () => onTapEntry(e),
                leading: Container(width: 4, height: 36, color: areaColor(e.area)),
                title: Text(e.title,
                    style: TextStyle(
                        decoration: e.status == EventStatus.cancelado
                            ? TextDecoration.lineThrough
                            : null)),
                subtitle: Text([
                  e.allDay ? 'Dia inteiro' : formatInterval(e.interval),
                  e.area.label,
                  if (e.location.isNotEmpty) e.location,
                  if (e.isRecurring) 'Recorrente',
                  if (e.status != EventStatus.confirmado) e.status.label,
                ].join(' · ')),
              ),
            ),
        ],
      ],
    );
  }
}

/// Linha do tempo: compromissos da semana intercalados com os horários
/// livres dentro da disponibilidade configurada.
class _Timeline extends ConsumerWidget {
  const _Timeline(
      {required this.range, required this.entries, required this.onTapEntry});
  final DateRange range;
  final List<CalendarEntry> entries;
  final ValueChanged<CalendarEntry> onTapEntry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final scheme = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    for (var d = range.start; d.isBefore(range.end); d = addDays(d, 1)) {
      final dayEnd = addDays(d, 1);
      final dayEntries = entries
          .where((e) => e.interval.overlaps(TimeInterval(d, dayEnd)))
          .toList();
      final free = FreeTimeCalculator.freeSlots(
        availability: settings.availability,
        busy: dayEntries.where((e) => e.blocksTime).map((e) => e.interval),
        from: d,
        to: dayEnd,
        minSlot: const Duration(minutes: 30),
        restPeriods: settings.restPeriods,
      );
      final items = <(TimeInterval, Widget)>[
        for (final e in dayEntries)
          (
            e.interval,
            ListTile(
              dense: true,
              onTap: () => onTapEntry(e),
              leading: AreaDot(e.area, size: 12),
              title: Text(e.title),
              subtitle: Text(
                  '${formatInterval(e.interval)}${e.isTentative ? ' · a confirmar' : ''}'),
            )
          ),
        for (final f in free)
          (
            f,
            ListTile(
              dense: true,
              leading: Icon(Icons.hourglass_empty, size: 16, color: scheme.primary),
              title: Text('Livre · ${formatMinutes(f.minutes)}',
                  style: TextStyle(color: scheme.primary)),
              subtitle: Text(formatInterval(f)),
            )
          ),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      rows.add(Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Text(
            '${formatDayHeader(d)} · livre: ${formatMinutes(totalMinutes(free))}',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
      ));
      if (items.isEmpty) {
        rows.add(const EmptyHint('Sem compromissos nem disponibilidade configurada.'));
      }
      rows.addAll(items.map((i) => i.$2));
    }
    return ListView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 96), children: rows);
  }
}
