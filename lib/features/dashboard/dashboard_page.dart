import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/database.dart';
import '../../data/event_repository.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../../data/church_repository.dart';
import '../../data/invite_repository.dart';
import '../../data/work_repository.dart';
import '../academic/academic_dialogs.dart';
import '../agenda/event_editor.dart';
import '../church/church_page.dart' show openPrayerDialog;
import '../fitness/fitness_page.dart' show openWorkoutLogDialog;
import '../personal/personal_page.dart' show openInviteDialog;
import '../work/work_page.dart' show registerPunch;
import '../tasks/task_editor.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    final settings = ref.watch(settingsProvider);
    final today = DateRange.day(now);
    final weekStart = startOfWeek(now, firstWeekday: settings.firstWeekday);
    final week = DateRange(weekStart, addDays(weekStart, 7));
    final todayEntries = (ref.watch(calendarEntriesProvider(today)).valueOrNull ??
            const <CalendarEntry>[])
        .where((e) => e.status != EventStatus.cancelado)
        .toList();
    final weekEntries =
        ref.watch(calendarEntriesProvider(week)).valueOrNull ?? const <CalendarEntry>[];
    final tasks = (ref.watch(tasksProvider).valueOrNull ?? const <Task>[])
        .where((t) => t.parentId == null)
        .toList();
    final blocks = ref.watch(plannerBlocksProvider).valueOrNull ?? const [];

    TaskStatus statusOf(Task t) =>
        effectiveTaskStatus(TaskStatus.fromName(t.status), t.deadline, now);
    final open = tasks.where((t) => !statusOf(t).isClosed).toList();
    final overdue = open.where((t) => statusOf(t) == TaskStatus.atrasada).toList();
    final priority = open
        .where((t) =>
            Priority.fromName(t.priority).weight >= Priority.alta.weight &&
            statusOf(t) != TaskStatus.atrasada)
        .toList();
    final upcoming = todayEntries
        .where((e) => e.interval.end.isAfter(now) && !e.allDay)
        .take(3)
        .toList();
    final free = FreeTimeCalculator.freeSlots(
      availability: settings.availability,
      busy: todayEntries.where((e) => e.blocksTime).map((e) => e.interval),
      from: now,
      to: today.end,
      minSlot: const Duration(minutes: 15),
      restPeriods: settings.restPeriods,
    );
    final conflicts = ConflictDetector.allPairs(todayEntries
        .where((e) => e.blocksTime || e.isTentative)
        .map((e) => e.toScheduled()));
    final doneThisWeek = tasks
        .where((t) =>
            t.completedAt != null &&
            !t.completedAt!.isBefore(week.start) &&
            t.completedAt!.isBefore(week.end))
        .length;
    final weekBlocks = blocks.where((b) =>
        !b.startAt.isBefore(week.start) && b.startAt.isBefore(week.end));
    final plannedMin =
        weekBlocks.fold<int>(0, (s, b) => s + b.endAt.difference(b.startAt).inMinutes);
    final doneMin = weekBlocks
        .where((b) => b.state == 'concluido')
        .fold<int>(0, (s, b) => s + b.endAt.difference(b.startAt).inMinutes);
    final toReview = blocks
        .where((b) => b.state == 'planejado' && b.endAt.isBefore(now))
        .length;
    final busyWeek = weekEntries
        .where((e) => e.blocksTime && !e.allDay)
        .fold<int>(0, (s, e) => s + e.interval.minutes);

    // ---- módulos (Etapa 4)
    final contracts = ref.watch(contractsProvider).valueOrNull ?? const <WorkContractRow>[];
    final weekPunches = ref.watch(punchesProvider(week)).valueOrNull ?? const <PunchRow>[];
    final workExceptions = ref.watch(workExceptionsProvider).valueOrNull ?? const <WorkExceptionRow>[];
    final ledger = WorkLedger.summarize(
      contracts: contracts.map(toCoreContract).toList(),
      punches: weekPunches.map(toCorePunch).toList(),
      exceptions: workExceptions.map(toCoreException).toList(),
      from: week.start,
      to: dateOnly(now), // saldo da semana até hoje
      now: now,
    );
    final todayLedger = ledger.days.where((d) => isSameDay(d.date, now)).firstOrNull;
    final todayPunches =
        weekPunches.where((p) => isSameDay(p.at, now)).map(toCorePunch).toList();
    final nextPunch = TimeClock.nextExpected(todayPunches);
    final studyWeek = (ref.watch(studySessionsProvider).valueOrNull ?? const <StudySession>[])
        .where((x) => !x.startAt.isBefore(week.start) && x.startAt.isBefore(week.end) && x.status != 'nao_realizada')
        .fold<int>(0, (acc, x) => acc + x.endAt.difference(x.startAt).inMinutes);
    final workoutsToday = todayEntries.where((e) => e.sourceType == 'treino').toList();
    final prayerSubjects = ref.watch(prayerSubjectsProvider).valueOrNull ?? const <PrayerSubjectRow>[];
    final prayToday = prayerDistribution(prayerSubjects)[now.weekday] ?? const <PrayerSubjectRow>[];
    final prayedIds = {
      for (final l in ref.watch(prayerLogProvider(today)).valueOrNull ?? const <PrayerLogRow>[]) l.subjectId
    };
    final openInvites = (ref.watch(invitesProvider).valueOrNull ?? const <Invite>[])
        .where((i) => inviteStatusOf(i).isOpen)
        .toList();

    final panels = <Widget>[
      if (contracts.isNotEmpty)
        SectionCard(
          title: 'Ponto e horas trabalhadas',
          icon: Icons.work_outline,
          trailing: TextButton(onPressed: () => context.go('/trabalho'), child: const Text('Abrir')),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Metric('Hoje', '${formatMinutes(todayLedger?.work.workedMinutes ?? 0)} de ${formatMinutes(todayLedger?.expected ?? 0)}'),
            _Metric('Semana (até hoje)', '${formatMinutes(ledger.workedMinutes)} de ${formatMinutes(ledger.expectedMinutes)}'),
            _Metric('Saldo da semana', formatMinutes(ledger.balanceMinutes)),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => registerPunch(context, ref, nextPunch),
              icon: const Icon(Icons.fingerprint),
              label: Text('Registrar: ${nextPunch.label}'),
            ),
          ]),
        ),
      if (prayerSubjects.isNotEmpty)
        SectionCard(
          title: 'Oração de hoje',
          icon: Icons.volunteer_activism_outlined,
          trailing: Text('${prayToday.where((x) => prayedIds.contains(x.id)).length}/${prayToday.length}'),
          child: prayToday.isEmpty
              ? const EmptyHint('Ninguém programado para hoje.')
              : Column(children: [
                  for (final x in prayToday)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: prayedIds.contains(x.id),
                      onChanged: (v) => ref.read(churchRepositoryProvider).setPrayed(x.id, now, v ?? false),
                      title: Text(x.name),
                      subtitle: x.requests.isEmpty ? null : Text(x.requests, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                ]),
        ),
      if (openInvites.isNotEmpty)
        SectionCard(
          title: 'Convites aguardando confirmação',
          icon: Icons.mail_outline,
          trailing: TextButton(onPressed: () => context.go('/pessoal'), child: Text('${openInvites.length}')),
          child: Column(children: [
            for (final i in openInvites.take(4))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                onTap: () => context.go('/pessoal'),
                title: Text(i.title),
                subtitle: Text(formatRelativeDateTime(i.startAt, now)),
              ),
          ]),
        ),
      SectionCard(
        title: 'Estudos e exercícios',
        icon: Icons.school_outlined,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Metric('Horas estudadas na semana', formatMinutes(studyWeek)),
          _Metric('Exercícios programados hoje',
              workoutsToday.isEmpty ? 'nenhum' : workoutsToday.map((e) => '${formatTime(e.interval.start)} ${e.title}').join(', ')),
        ]),
      ),
      SectionCard(
        title: 'Próximos compromissos',
        icon: Icons.upcoming_outlined,
        child: upcoming.isEmpty
            ? const EmptyHint('Nada mais agendado para hoje.')
            : Column(children: [
                for (final e in upcoming) _EntryRow(entry: e, now: now),
              ]),
      ),
      SectionCard(
        title: 'Agenda de hoje',
        icon: Icons.today_outlined,
        trailing: TextButton(
            onPressed: () => context.go('/agenda'), child: const Text('Abrir agenda')),
        child: todayEntries.isEmpty
            ? const EmptyHint('Nenhum compromisso hoje.')
            : Column(children: [
                for (final e in todayEntries) _EntryRow(entry: e, now: now),
              ]),
      ),
      SectionCard(
        title: 'Horários disponíveis hoje',
        icon: Icons.hourglass_empty,
        trailing: Text(formatMinutes(totalMinutes(free)),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        child: free.isEmpty
            ? const EmptyHint('Sem horários livres no restante do dia.')
            : Wrap(spacing: 6, runSpacing: 6, children: [
                for (final f in free)
                  Chip(
                    label: Text('${formatInterval(f)} (${formatMinutes(f.minutes)})'),
                  ),
              ]),
      ),
      SectionCard(
        title: 'Atividades atrasadas',
        icon: Icons.error_outline,
        trailing: Text('${overdue.length}'),
        child: overdue.isEmpty
            ? const EmptyHint('Nenhuma atividade atrasada.')
            : Column(children: [
                for (final t in overdue.take(6)) _TaskRow(task: t, now: now),
              ]),
      ),
      SectionCard(
        title: 'Tarefas prioritárias',
        icon: Icons.priority_high,
        trailing: TextButton(
            onPressed: () => context.go('/tarefas'),
            child: Text('${open.length} pendentes')),
        child: priority.isEmpty
            ? const EmptyHint('Nenhuma tarefa de prioridade alta ou urgente.')
            : Column(children: [
                for (final t in priority.take(6)) _TaskRow(task: t, now: now),
              ]),
      ),
      SectionCard(
        title: 'Progresso da semana',
        icon: Icons.insights_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Metric('Tarefas concluídas', '$doneThisWeek'),
            _Metric('Blocos planejados realizados',
                '${formatMinutes(doneMin)} de ${formatMinutes(plannedMin)}'),
            if (plannedMin > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: LinearProgressIndicator(
                  value: doneMin / plannedMin,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            _Metric('Tempo comprometido na agenda', formatMinutes(busyWeek)),
            if (toReview > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton.tonalIcon(
                  onPressed: () => context.go('/planejador'),
                  icon: const Icon(Icons.rule),
                  label: Text('$toReview bloco(s) para revisar'),
                ),
              ),
          ],
        ),
      ),
      if (conflicts.isNotEmpty)
        SectionCard(
          title: 'Conflitos de hoje',
          icon: Icons.warning_amber_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final c in conflicts)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text('• ${c.describe()}'
                      '${c.involvesTentative ? ' (envolve item a confirmar)' : ''}'),
                ),
            ],
          ),
        ),
    ];

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          PageHeader(
            title: formatWeekdayLong(now),
            subtitle: formatLongDate(now),
            actions: [
              FilledButton.icon(
                onPressed: () => openEventEditor(context, ref),
                icon: const Icon(Icons.event),
                label: const Text('Criar evento'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => openTaskEditor(context, ref),
                icon: const Icon(Icons.add_task),
                label: const Text('Criar tarefa'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/planejador'),
                icon: const Icon(Icons.auto_awesome_mosaic_outlined),
                label: const Text('Planejar semana'),
              ),
              PopupMenuButton<String>(
                tooltip: 'Mais ações rápidas',
                onSelected: (v) {
                  switch (v) {
                    case 'entrada':
                      registerPunch(context, ref, PunchType.entrada);
                    case 'saida':
                      registerPunch(context, ref, PunchType.saida);
                    case 'estudo':
                      openStudyDialog(context, ref);
                    case 'convite':
                      openInviteDialog(context, ref);
                    case 'oracao':
                      openPrayerDialog(context, ref);
                    case 'exercicio':
                      openWorkoutLogDialog(context, ref);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'entrada', child: Text('Registrar ponto de entrada')),
                  PopupMenuItem(value: 'saida', child: Text('Registrar ponto de saída')),
                  PopupMenuItem(value: 'estudo', child: Text('Registrar sessão de estudo')),
                  PopupMenuItem(value: 'convite', child: Text('Adicionar convite')),
                  PopupMenuItem(value: 'oracao', child: Text('Adicionar pessoa à lista de oração')),
                  PopupMenuItem(value: 'exercicio', child: Text('Registrar exercício')),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.bolt, size: 18),
                    SizedBox(width: 6),
                    Text('Ações rápidas'),
                    Icon(Icons.arrow_drop_down),
                  ]),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth > 1250 ? 3 : (c.maxWidth > 820 ? 2 : 1);
              final columns = List.generate(cols, (_) => <Widget>[]);
              for (var i = 0; i < panels.length; i++) {
                columns[i % cols].add(Padding(
                    padding: const EdgeInsets.only(bottom: 16), child: panels[i]));
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < cols; i++) ...[
                    if (i > 0) const SizedBox(width: 16),
                    Expanded(child: Column(children: columns[i])),
                  ],
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
}

class _EntryRow extends ConsumerWidget {
  const _EntryRow({required this.entry, required this.now});
  final CalendarEntry entry;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final happening = entry.interval.contains(now);
    return InkWell(
      onTap: () => openEventEditor(context, ref, entry: entry),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Container(
              width: 4, height: 32, color: areaColor(entry.area)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  [
                    entry.allDay ? 'Dia inteiro' : formatInterval(entry.interval),
                    if (entry.location.isNotEmpty) entry.location,
                    if (entry.isTentative) 'a confirmar',
                  ].join(' · '),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (happening)
            const Chip(label: Text('Agora'), visualDensity: VisualDensity.compact),
        ]),
      ),
    );
  }
}

class _TaskRow extends ConsumerWidget {
  const _TaskRow({required this.task, required this.now});
  final Task task;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Priority.fromName(task.priority);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Checkbox(
        value: false,
        onChanged: (_) => ref
            .read(taskRepositoryProvider)
            .setStatus(task.id, TaskStatus.concluida),
      ),
      title: Text(task.title),
      subtitle: Text([
        LifeArea.fromName(task.area).label,
        p.label,
        if (task.deadline != null)
          'prazo ${formatRelativeDateTime(task.deadline!, now)}',
      ].join(' · ')),
      onTap: () => openTaskEditor(context, ref, task: task),
    );
  }
}
