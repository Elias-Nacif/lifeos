import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';

import 'church_repository.dart';
import 'database.dart';
import 'event_repository.dart';
import 'task_repository.dart';
import 'work_repository.dart';

/// Totais de um intervalo de dias (inclusivo).
class PeriodTotals {
  const PeriodTotals({
    required this.label,
    required this.from,
    required this.to,
    required this.workedMinutes,
    required this.expectedWorkMinutes,
    required this.studiedMinutes,
    required this.exerciseMinutes,
    required this.exerciseSessions,
    required this.plannedMinutes,
    required this.doneMinutes,
  });

  final String label;
  final DateTime from;
  final DateTime to;
  final int workedMinutes;
  final int expectedWorkMinutes;
  final int studiedMinutes;
  final int exerciseMinutes;
  final int exerciseSessions;
  final int plannedMinutes;
  final int doneMinutes;
}

class GoalStatus {
  const GoalStatus(this.name, this.done, this.target, this.unit);
  final String name;
  final num done;
  final num target;
  final String unit;
  double get ratio => target <= 0 ? 0 : (done / target).clamp(0, 1).toDouble();
}

class ProjectStatus {
  const ProjectStatus(this.name, this.area, this.progress, this.open, this.total);
  final String name;
  final LifeArea area;
  final double progress;
  final int open;
  final int total;
}

/// Relatório semanal ou mensal com dados reais do banco (seção 16).
class PeriodReport {
  const PeriodReport({
    required this.title,
    required this.totals,
    required this.weeks,
    required this.minutesByArea,
    required this.churchActivities,
    required this.churchMinutes,
    required this.eventsCount,
    required this.tasksCompleted,
    required this.tasksPending,
    required this.tasksOverdue,
    required this.goals,
    required this.projects,
  });

  final String title;
  final PeriodTotals totals;

  /// Subdivisão por semana (relatório mensal) — comparação entre semanas.
  final List<PeriodTotals> weeks;

  /// Distribuição do tempo comprometido na agenda por área.
  final Map<LifeArea, int> minutesByArea;
  final int churchActivities;
  final int churchMinutes;
  final int eventsCount;
  final int tasksCompleted;
  final int tasksPending;
  final int tasksOverdue;
  final List<GoalStatus> goals;
  final List<ProjectStatus> projects;
}

class ReportService {
  ReportService(this._db, this._events);
  final AppDatabase _db;
  final EventRepository _events;

  Future<PeriodTotals> _totals(String label, DateTime from, DateTime to, DateTime now) async {
    final end = addDays(dateOnly(to), 1);
    final contracts = await (_db.select(_db.workContracts)..where((c) => c.deletedAt.isNull())).get();
    final punches = await (_db.select(_db.punches)
          ..where((p) => p.deletedAt.isNull() & p.at.isBiggerOrEqualValue(dateOnly(from)) & p.at.isSmallerThanValue(end)))
        .get();
    final exceptions = await _db.select(_db.workExceptions).get();
    final lastDay = dateOnly(to).isAfter(dateOnly(now)) ? dateOnly(now) : dateOnly(to);
    final ledger = lastDay.isBefore(dateOnly(from))
        ? null
        : WorkLedger.summarize(
            contracts: contracts.map(toCoreContract).toList(),
            punches: punches.map(toCorePunch).toList(),
            exceptions: exceptions.map(toCoreException).toList(),
            from: from,
            to: lastDay,
            now: now,
          );
    final sessions = await (_db.select(_db.studySessions)
          ..where((s) => s.startAt.isBiggerOrEqualValue(dateOnly(from)) & s.startAt.isSmallerThanValue(end)))
        .get();
    final logs = await (_db.select(_db.workoutLogs)
          ..where((l) => l.date.isBiggerOrEqualValue(dateOnly(from)) & l.date.isSmallerThanValue(end)))
        .get();
    final blocks = await (_db.select(_db.plannerBlocks)
          ..where((b) => b.startAt.isBiggerOrEqualValue(dateOnly(from)) & b.startAt.isSmallerThanValue(end)))
        .get();
    final doneLogs = logs.where((l) => l.status != 'nao_realizado');
    return PeriodTotals(
      label: label,
      from: dateOnly(from),
      to: dateOnly(to),
      workedMinutes: ledger?.workedMinutes ?? 0,
      expectedWorkMinutes: ledger?.expectedMinutes ?? 0,
      studiedMinutes: sessions
          .where((s) => s.status != 'nao_realizada')
          .fold(0, (a, s) => a + s.endAt.difference(s.startAt).inMinutes),
      exerciseMinutes: doneLogs.fold(0, (a, l) => a + l.durationMinutes),
      exerciseSessions: doneLogs.length,
      plannedMinutes: blocks.fold(0, (a, b) => a + b.endAt.difference(b.startAt).inMinutes),
      doneMinutes: blocks
          .where((b) => b.state == 'concluido')
          .fold(0, (a, b) => a + b.endAt.difference(b.startAt).inMinutes),
    );
  }

  Future<PeriodReport> build({
    required String title,
    required DateTime from,
    required DateTime to,
    required bool monthly,
    int firstWeekday = DateTime.monday,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final end = addDays(dateOnly(to), 1);
    final totals = await _totals(title, from, to, at);

    final weeks = <PeriodTotals>[];
    if (monthly) {
      for (var ws = startOfWeek(from, firstWeekday: firstWeekday);
          ws.isBefore(end);
          ws = addDays(ws, 7)) {
        final s = ws.isBefore(from) ? dateOnly(from) : ws;
        final e0 = addDays(ws, 6);
        final e = e0.isAfter(to) ? dateOnly(to) : e0;
        weeks.add(await _totals('${s.day.toString().padLeft(2, '0')}/${s.month.toString().padLeft(2, '0')}', s, e, at));
      }
    }

    // Distribuição do tempo por área (compromissos que ocupam a agenda).
    final entries = await _events.entriesBetween(dateOnly(from), end);
    final byArea = <LifeArea, int>{};
    var churchActivities = 0, churchMinutes = 0, eventsCount = 0;
    final range = TimeInterval(dateOnly(from), end);
    for (final e in entries) {
      if (e.status == EventStatus.cancelado || e.isTentative) continue;
      final iv = e.allDay ? null : e.interval.intersection(range);
      final min = iv?.minutes ?? 0;
      byArea[e.area] = (byArea[e.area] ?? 0) + min;
      if (e.area == LifeArea.igreja || e.area == LifeArea.devocional) {
        churchActivities++;
        churchMinutes += min;
      }
      if (e.sourceType == 'manual' || e.sourceType == 'convite') eventsCount++;
    }

    final tasks = await (_db.select(_db.tasks)..where((t) => t.deletedAt.isNull() & t.parentId.isNull())).get();
    final completed = tasks.where((t) =>
        t.status == TaskStatus.concluida.name &&
        t.completedAt != null &&
        !t.completedAt!.isBefore(dateOnly(from)) &&
        t.completedAt!.isBefore(end));
    final open = tasks.where((t) => !TaskStatus.fromName(t.status).isClosed);
    final overdue = open.where((t) => t.deadline != null && t.deadline!.isBefore(at));

    // Metas
    final goals = <GoalStatus>[];
    final routines = await (_db.select(_db.workoutRoutines)
          ..where((r) => r.deletedAt.isNull() & r.active.equals(true)))
        .get();
    final days = calendarDaysBetween(from, to) + 1;
    final weeksInPeriod = days / 7;
    final weeklyTarget = routines.fold<int>(0, (a, r) => a + decodeIntList(r.weekdays).length);
    if (weeklyTarget > 0) {
      goals.add(GoalStatus('Treinos', totals.exerciseSessions, (weeklyTarget * weeksInPeriod).round(), 'treinos'));
    }
    if (totals.expectedWorkMinutes > 0) {
      goals.add(GoalStatus('Jornada de trabalho', totals.workedMinutes / 60,
          totals.expectedWorkMinutes / 60, 'h'));
    }
    if (totals.plannedMinutes > 0) {
      goals.add(GoalStatus('Blocos do planejador realizados', totals.doneMinutes / 60,
          totals.plannedMinutes / 60, 'h'));
    }
    final devos = entries.where((e) =>
        e.area == LifeArea.devocional && e.status != EventStatus.cancelado && e.interval.start.isBefore(at));
    if (devos.isNotEmpty) {
      final log = await _db.select(_db.devotionalLog).get();
      final done = devos.where((e) =>
          log.any((l) => l.eventId == e.eventId && l.occurrenceStart == e.originalStart)).length;
      goals.add(GoalStatus('Momentos devocionais', done, devos.length, 'momentos'));
    }
    final subjects = await (_db.select(_db.prayerSubjects)..where((s) => s.deletedAt.isNull())).get();
    if (subjects.isNotEmpty) {
      final dist = prayerDistribution(subjects);
      var scheduled = 0;
      final lastDay = dateOnly(to).isAfter(dateOnly(at)) ? dateOnly(at) : dateOnly(to);
      for (var d = dateOnly(from); !d.isAfter(lastDay); d = addDays(d, 1)) {
        scheduled += (dist[d.weekday] ?? const []).length;
      }
      final prayed = await (_db.select(_db.prayerLog)
            ..where((l) => l.date.isBiggerOrEqualValue(dateOnly(from)) & l.date.isSmallerThanValue(end)))
          .get();
      if (scheduled > 0) goals.add(GoalStatus('Orações planejadas', prayed.length, scheduled, 'orações'));
    }

    // Projetos
    final projects = await (_db.select(_db.projects)..where((p) => p.deletedAt.isNull())).get();
    final projectStatus = [
      for (final p in projects)
        ProjectStatus(
          p.name,
          LifeArea.fromName(p.area),
          projectProgress(p.id, tasks),
          tasks.where((t) => t.projectId == p.id && !TaskStatus.fromName(t.status).isClosed).length,
          tasks.where((t) => t.projectId == p.id && t.status != TaskStatus.cancelada.name).length,
        )
    ];

    return PeriodReport(
      title: title,
      totals: totals,
      weeks: weeks,
      minutesByArea: byArea,
      churchActivities: churchActivities,
      churchMinutes: churchMinutes,
      eventsCount: eventsCount,
      tasksCompleted: completed.length,
      tasksPending: open.length,
      tasksOverdue: overdue.length,
      goals: goals,
      projects: projectStatus,
    );
  }
}
