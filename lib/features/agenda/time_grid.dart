import 'package:flutter/material.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/event_repository.dart';
import '../../shared/format.dart';

const double kHourHeight = 52;

/// Grade horária com uma coluna por dia (visões Dia e Semana).
class TimeGrid extends StatefulWidget {
  const TimeGrid({
    super.key,
    required this.days,
    required this.entries,
    required this.onTapEntry,
    required this.onTapEmpty,
  });

  final List<DateTime> days;
  final List<CalendarEntry> entries;
  final ValueChanged<CalendarEntry> onTapEntry;
  final ValueChanged<DateTime> onTapEmpty;

  @override
  State<TimeGrid> createState() => _TimeGridState();
}

class _TimeGridState extends State<TimeGrid> {
  final _scroll = ScrollController(initialScrollOffset: kHourHeight * 7);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final timed = widget.entries.where((e) => !e.allDay).toList();
    final allDay = widget.entries.where((e) => e.allDay).toList();

    return Column(
      children: [
        // Cabeçalho dos dias + eventos de dia inteiro
        Row(children: [
          const SizedBox(width: 56),
          for (final d in widget.days)
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  border: Border(
                      bottom: BorderSide(color: scheme.outlineVariant)),
                ),
                child: Column(children: [
                  Text(
                    widget.days.length == 1
                        ? formatLongDate(d)
                        : '${weekdayShortPt[d.weekday]} ${d.day}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: isSameDay(d, now) ? scheme.primary : null,
                    ),
                  ),
                  for (final e in allDay.where((e) =>
                      e.interval.overlaps(TimeInterval(d, addDays(d, 1)))))
                    _Chip(entry: e, onTap: () => widget.onTapEntry(e)),
                ]),
              ),
            ),
        ]),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            child: SizedBox(
              height: kHourHeight * 24,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 56,
                    child: Stack(children: [
                      for (var h = 1; h < 24; h++)
                        Positioned(
                          top: h * kHourHeight - 8,
                          right: 8,
                          child: Text('${h.toString().padLeft(2, '0')}:00',
                              style: TextStyle(
                                  fontSize: 11, color: scheme.onSurfaceVariant)),
                        ),
                    ]),
                  ),
                  for (final d in widget.days)
                    Expanded(
                      child: _DayColumn(
                        day: d,
                        entries: timed
                            .where((e) => e.interval
                                .overlaps(TimeInterval(d, addDays(d, 1))))
                            .toList(),
                        isToday: isSameDay(d, now),
                        now: now,
                        onTapEntry: widget.onTapEntry,
                        onTapEmpty: widget.onTapEmpty,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.entries,
    required this.isToday,
    required this.now,
    required this.onTapEntry,
    required this.onTapEmpty,
  });

  final DateTime day;
  final List<CalendarEntry> entries;
  final bool isToday;
  final DateTime now;
  final ValueChanged<CalendarEntry> onTapEntry;
  final ValueChanged<DateTime> onTapEmpty;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dayStart = day;
    final dayEnd = addDays(day, 1);
    final layout = _layoutLanes(entries);

    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final minutes = (details.localPosition.dy / kHourHeight * 60).floor();
          final snapped = (minutes ~/ 30) * 30;
          onTapEmpty(dayStart.add(Duration(minutes: snapped)));
        },
        child: Container(
          decoration: BoxDecoration(
            color: isToday ? scheme.primary.withValues(alpha: 0.03) : null,
            border: Border(left: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Stack(children: [
            for (var h = 1; h < 24; h++)
              Positioned(
                top: h * kHourHeight,
                left: 0,
                right: 0,
                child: Divider(
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.4)),
              ),
            for (final placed in layout)
              () {
                final e = placed.entry;
                final s = e.interval.start.isBefore(dayStart)
                    ? dayStart
                    : e.interval.start;
                final en = e.interval.end.isAfter(dayEnd) ? dayEnd : e.interval.end;
                final top = s.difference(dayStart).inMinutes / 60 * kHourHeight;
                final height = (en.difference(s).inMinutes / 60 * kHourHeight)
                    .clamp(18.0, kHourHeight * 24);
                final laneW = w / placed.lanes;
                return Positioned(
                  top: top,
                  left: placed.lane * laneW + 2,
                  width: laneW - 4,
                  height: height - 2,
                  child: EntryTile(entry: e, onTap: () => onTapEntry(e)),
                );
              }(),
            if (isToday)
              Positioned(
                top: now.difference(dayStart).inMinutes / 60 * kHourHeight,
                left: 0,
                right: 0,
                child: Container(height: 2, color: scheme.error),
              ),
          ]),
        ),
      );
    });
  }
}

class _Placed {
  _Placed(this.entry, this.lane);
  final CalendarEntry entry;
  final int lane;
  int lanes = 1;
}

/// Distribui eventos sobrepostos em colunas lado a lado.
List<_Placed> _layoutLanes(List<CalendarEntry> entries) {
  final sorted = [...entries]..sort((a, b) => a.interval.compareTo(b.interval));
  final result = <_Placed>[];
  var cluster = <_Placed>[];
  DateTime? clusterEnd;
  final laneEnds = <DateTime>[];

  void closeCluster() {
    final n = laneEnds.length;
    for (final p in cluster) {
      p.lanes = n == 0 ? 1 : n;
    }
    cluster = [];
    laneEnds.clear();
  }

  for (final e in sorted) {
    if (clusterEnd != null && !e.interval.start.isBefore(clusterEnd)) {
      closeCluster();
      clusterEnd = null;
    }
    var lane = laneEnds.indexWhere((end) => !e.interval.start.isBefore(end));
    if (lane == -1) {
      lane = laneEnds.length;
      laneEnds.add(e.interval.end);
    } else {
      laneEnds[lane] = e.interval.end;
    }
    final p = _Placed(e, lane);
    cluster.add(p);
    result.add(p);
    clusterEnd = clusterEnd == null || e.interval.end.isAfter(clusterEnd)
        ? e.interval.end
        : clusterEnd;
  }
  closeCluster();
  return result;
}

/// Bloco colorido de um compromisso.
class EntryTile extends StatelessWidget {
  const EntryTile({super.key, required this.entry, required this.onTap});
  final CalendarEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = areaColor(entry.area);
    final cancelled = entry.status == EventStatus.cancelado;
    final tentative = entry.isTentative;
    return Material(
      color: color.withValues(alpha: cancelled ? 0.08 : (tentative ? 0.12 : 0.18)),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: tentative
            ? BorderSide(color: color, width: 1, style: BorderStyle.solid)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color, width: 3)),
          ),
          padding: const EdgeInsets.fromLTRB(6, 3, 4, 2),
          child: LayoutBuilder(builder: (context, c) {
            // Limites proporcionais ao tamanho de fonte do aparelho; o que não
            // couber é cortado (sem faixas de estouro).
            final k = MediaQuery.textScalerOf(context).scale(12) / 12;
            return SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  maxLines: c.maxHeight > 34 * k ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    decoration: cancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (c.maxHeight > 30 * k)
                  Text(
                    '${formatInterval(entry.interval)}'
                    '${entry.location.isEmpty ? '' : ' · ${entry.location}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
                  ),
              ],
            ),
            );
          }),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.entry, required this.onTap});
  final CalendarEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 3, 4, 0),
        child: SizedBox(height: 22, child: EntryTile(entry: entry, onTap: onTap)),
      );
}
