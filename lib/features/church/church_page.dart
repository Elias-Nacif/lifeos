import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/church_repository.dart';
import '../../data/database.dart';
import '../../data/event_repository.dart';
import '../../data/task_repository.dart';
import '../../shared/form_dialog.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../agenda/event_editor.dart';
import '../tasks/task_editor.dart';
import '../tasks/tasks_page.dart' show openProjectEditor;
import '../../shared/responsive.dart';

class ChurchPage extends StatelessWidget {
  const ChurchPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 3,
      child: Scaffold(
        body: Column(children: [
          PageHeader(title: 'Igreja e vida espiritual', subtitle: 'Oração, devocionais e coordenação da EBD'),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: 'Oração'),
              Tab(text: 'Devocionais'),
              Tab(text: 'EBD'),
            ]),
          ),
          Expanded(child: TabBarView(children: [PrayerTab(), _DevotionalTab(), _EbdTab()])),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------- oração

Future<void> openPrayerDialog(BuildContext context, WidgetRef ref, {PrayerSubjectRow? s}) async {
  final d = s == null ? null : PrayerSubjectDraft.fromRow(s);
  final v = await showFormDialog(context,
      title: s == null ? 'Adicionar à lista de oração' : 'Editar',
      fields: [
        TextSpec('name', 'Nome (pessoa ou grupo)', initial: d?.name ?? '', required: true),
        RowSpec([
          ChoiceSpec<String>('category', 'Categoria',
              options: {for (final c in {...prayerCategories, if (d != null) d.category}) c: c},
              initial: d?.category ?? 'Família'),
          TextSpec('group', 'Grupo (opcional)', initial: d?.groupName ?? ''),
        ]),
        TextSpec('requests', 'Pedidos de oração', initial: d?.requests ?? '', lines: 3),
        ChoiceSpec<int>('times', 'Frequência',
            options: {for (var i = 1; i <= 7; i++) i: i == 7 ? 'Todos os dias' : '$i× por semana'},
            initial: d?.timesPerWeek ?? 1),
        WeekdaysSpec('days', 'Dias fixos (opcional — vazio = distribuição automática)',
            initial: d?.fixedWeekdays ?? const {}),
        TextSpec('notes', 'Observações', initial: d?.notes ?? ''),
        BoolSpec('active', 'Ativo na lista', initial: d?.active ?? true),
      ],
      onDelete: s == null
          ? null
          : () => runAction(context, () => ref.read(churchRepositoryProvider).deleteSubject(s.id)));
  if (v == null || !context.mounted) return;
  await runAction(
      context,
      () => ref.read(churchRepositoryProvider).saveSubject(
            PrayerSubjectDraft(
              name: v['name']! as String,
              category: v['category']! as String,
              groupName: v['group']! as String,
              requests: v['requests']! as String,
              timesPerWeek: v['times']! as int,
              fixedWeekdays: v['days']! as Set<int>,
              notes: v['notes']! as String,
              active: v['active']! as bool,
            ),
            id: s?.id,
          ),
      success: 'Lista de oração atualizada.');
}

class PrayerTab extends ConsumerWidget {
  const PrayerTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    final subjects = ref.watch(prayerSubjectsProvider).valueOrNull ?? const <PrayerSubjectRow>[];
    final log = ref.watch(prayerLogProvider(DateRange.day(now))).valueOrNull ?? const <PrayerLogRow>[];
    final dist = prayerDistribution(subjects);
    final today = dist[now.weekday] ?? const <PrayerSubjectRow>[];
    final done = {for (final l in log) l.subjectId};
    final repo = ref.read(churchRepositoryProvider);
    final settings = ref.watch(settingsProvider);
    final order = [for (var i = 0; i < 7; i++) ((settings.firstWeekday - 1 + i) % 7) + 1];

    return ListView(padding: const EdgeInsets.all(24), children: [
      SectionCard(
        title: 'Hoje — ${formatWeekdayLong(now)}',
        icon: Icons.volunteer_activism_outlined,
        trailing: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (today.isNotEmpty)
            TextButton(
              onPressed: () async {
                for (final s in today) {
                  await repo.setPrayed(s.id, now, true);
                }
              },
              child: const Text('Marcar momento como realizado'),
            ),
          FilledButton.tonalIcon(
              onPressed: () => openPrayerDialog(context, ref),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Adicionar pessoa')),
        ]),
        child: today.isEmpty
            ? const EmptyHint('Ninguém programado para hoje.')
            : Column(children: [
                for (final s in today)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: done.contains(s.id),
                    onChanged: (v) => repo.setPrayed(s.id, now, v ?? false),
                    title: Text(s.name),
                    subtitle: Text([
                      s.category,
                      if (s.groupName.isNotEmpty) s.groupName,
                      if (s.requests.isNotEmpty) s.requests,
                    ].join(' · ')),
                  ),
              ]),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Distribuição semanal',
        icon: Icons.view_week_outlined,
        child: isCompact(context)
            // Celular: um dia por linha (sete colunas não cabem na largura).
            ? Column(children: [
                for (final d in order)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: d == now.weekday
                          ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5)
                          : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    ),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                          width: 52,
                          child: Text(weekdayShortPt[d]!,
                              style: const TextStyle(fontWeight: FontWeight.w700))),
                      Expanded(
                        child: Text(
                          (dist[d] ?? const <PrayerSubjectRow>[]).isEmpty
                              ? '—'
                              : dist[d]!.map((s) => s.name).join(', '),
                        ),
                      ),
                    ]),
                  ),
              ])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final d in order)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: d == now.weekday
                      ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5)
                      : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(weekdayShortPt[d]!, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  for (final s in dist[d] ?? const <PrayerSubjectRow>[])
                    Text(s.name, style: const TextStyle(fontSize: 12.5)),
                ]),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Pessoas e grupos (${subjects.length})',
        icon: Icons.people_outline,
        child: subjects.isEmpty
            ? const EmptyHint('Lista vazia.')
            : Column(children: [
                for (final s in subjects)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    onTap: () => openPrayerDialog(context, ref, s: s),
                    leading: Icon(s.active ? Icons.person_outline : Icons.person_off_outlined),
                    title: Text(s.name),
                    subtitle: Text([
                      s.category,
                      if (s.groupName.isNotEmpty) s.groupName,
                      s.timesPerWeek == 7 ? 'todos os dias' : '${s.timesPerWeek}×/semana',
                    ].join(' · ')),
                  ),
              ]),
      ),
    ]);
  }
}

// ------------------------------------------------------------- devocionais

class _DevotionalTab extends ConsumerWidget {
  const _DevotionalTab();

  static const templates = ['Oração pessoal', 'Leitura bíblica', 'Devocional', 'Estudo bíblico'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    final settings = ref.watch(settingsProvider);
    final ws = startOfWeek(now, firstWeekday: settings.firstWeekday);
    final week = DateRange(ws, addDays(ws, 7));
    final entries = (ref.watch(calendarEntriesProvider(week)).valueOrNull ?? const <CalendarEntry>[])
        .where((e) => e.area == LifeArea.devocional && e.status != EventStatus.cancelado)
        .toList();
    final log = ref.watch(devotionalLogProvider).valueOrNull ?? const <DevotionalLogRow>[];
    bool isDone(CalendarEntry e) =>
        log.any((l) => l.eventId == e.eventId && l.occurrenceStart == e.originalStart);
    final today = entries.where((e) => isSameDay(e.interval.start, now)).toList();
    final past = entries.where((e) => !e.interval.start.isAfter(now)).toList();
    final doneCount = past.where(isDone).length;
    final repo = ref.read(churchRepositoryProvider);

    return ListView(padding: const EdgeInsets.all(24), children: [
      SectionCard(
        title: 'Agendar momento devocional',
        icon: Icons.add_alarm,
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in templates)
            OutlinedButton(
              onPressed: () {
                final s = DateTime(now.year, now.month, now.day + 1, 6, 30);
                openEventEditor(context, ref,
                    template: EventDraft(
                      title: t,
                      area: LifeArea.devocional,
                      start: s,
                      end: s.add(const Duration(minutes: 30)),
                      rule: RecurrenceRule.daily(),
                      reminders: const [5],
                    ));
              },
              child: Text(t),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Hoje',
        icon: Icons.wb_twilight,
        child: today.isEmpty
            ? const EmptyHint('Nenhum momento devocional agendado para hoje.')
            : Column(children: [
                for (final e in today)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: isDone(e),
                    onChanged: (v) => repo.setDevotionalDone(e.eventId, e.originalStart, v ?? false),
                    title: Text(e.title),
                    subtitle: Text(formatInterval(e.interval)),
                    secondary: Container(width: 4, height: 30, color: areaColor(LifeArea.devocional)),
                  ),
              ]),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Acompanhamento da semana',
        icon: Icons.insights,
        trailing: Text('$doneCount de ${past.length} realizados'),
        child: past.isEmpty
            ? const EmptyHint('Sem momentos nesta semana até agora.')
            : Wrap(spacing: 6, runSpacing: 6, children: [
                for (final e in past)
                  Chip(
                    avatar: Icon(isDone(e) ? Icons.check_circle : Icons.radio_button_unchecked, size: 16),
                    label: Text('${weekdayShortPt[e.interval.start.weekday]} · ${e.title}'),
                  ),
              ]),
      ),
    ]);
  }
}

// ------------------------------------------------------------- EBD

class _EbdTab extends ConsumerWidget {
  const _EbdTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = (ref.watch(projectsProvider).valueOrNull ?? const <Project>[])
        .where((p) => p.area == LifeArea.igreja.name)
        .toList();
    final tasks = ref.watch(tasksProvider).valueOrNull ?? const <Task>[];
    final people = ref.watch(ebdPeopleProvider).valueOrNull ?? const <EbdPerson>[];
    final meetings = ref.watch(meetingsProvider).valueOrNull ?? const <Meeting>[];
    final now = DateTime.now();

    return ListView(padding: const EdgeInsets.all(24), children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
            onPressed: () => openProjectEditor(context, ref),
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const Text('Novo projeto')),
        FilledButton.tonalIcon(
            onPressed: () => _meetingDialog(context, ref, projects),
            icon: const Icon(Icons.groups_outlined),
            label: const Text('Nova reunião')),
        OutlinedButton.icon(
            onPressed: () => _personDialog(context, ref),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Professor/colaborador')),
      ]),
      const SizedBox(height: 6),
      const Text('Dica: crie os projetos da EBD com a área "Igreja" para que apareçam aqui.'),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Projetos e responsabilidades',
        icon: Icons.folder_outlined,
        child: projects.isEmpty
            ? const EmptyHint('Nenhum projeto da área Igreja.')
            : Column(children: [
                for (final p in projects)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    shape: const Border(),
                    title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text([
                        if (p.deadline != null) 'prazo ${formatDate(p.deadline!)}',
                        if (p.owners.isNotEmpty) 'resp.: ${p.owners}',
                      ].join(' · ')),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: projectProgress(p.id, tasks), minHeight: 5),
                    ]),
                    children: [
                      for (final t in tasks.where((t) => t.projectId == p.id && t.parentId == null))
                        ListTile(
                          dense: true,
                          onTap: () => openTaskEditor(context, ref, task: t),
                          leading: Icon(t.status == TaskStatus.concluida.name
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked),
                          title: Text(t.title),
                          subtitle: Text([
                            if (t.assignee.isNotEmpty) 'responsável: ${t.assignee}',
                            if (t.deadline != null) 'prazo ${formatRelativeDateTime(t.deadline!, now)}',
                          ].join(' · ')),
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => openTaskEditor(context, ref, projectId: p.id),
                          icon: const Icon(Icons.add),
                          label: const Text('Tarefa com responsável e prazo'),
                        ),
                      ),
                    ],
                  ),
              ]),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Reuniões',
        icon: Icons.groups_outlined,
        child: meetings.isEmpty
            ? const EmptyHint('Nenhuma reunião registrada.')
            : Column(children: [
                for (final m in meetings)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    shape: const Border(),
                    title: Text(m.title),
                    subtitle: Text('${formatDateTime(m.startAt)}${m.location.isEmpty ? '' : ' · ${m.location}'}'),
                    trailing: IconButton(
                      tooltip: 'Editar',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _meetingDialog(context, ref, projects, m: m),
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                              'Decisões: ${m.decisions.isEmpty ? '—' : m.decisions}\n'
                              'Observações: ${m.notes.isEmpty ? '—' : m.notes}'),
                        ),
                      ),
                    ],
                  ),
              ]),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Professores, colaboradores e turmas',
        icon: Icons.badge_outlined,
        child: people.isEmpty
            ? const EmptyHint('Ninguém cadastrado.')
            : Column(children: [
                for (final p in people)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    onTap: () => _personDialog(context, ref, p: p),
                    leading: const Icon(Icons.person_outline),
                    title: Text(p.name),
                    subtitle: Text([p.role, if (p.classGroup.isNotEmpty) 'turma ${p.classGroup}', if (p.contact.isNotEmpty) p.contact]
                        .join(' · ')),
                  ),
              ]),
      ),
    ]);
  }

  Future<void> _personDialog(BuildContext context, WidgetRef ref, {EbdPerson? p}) async {
    final v = await showFormDialog(context,
        title: p == null ? 'Nova pessoa' : 'Editar pessoa',
        fields: [
          TextSpec('name', 'Nome', initial: p?.name ?? '', required: true),
          RowSpec([
            ChoiceSpec<String>('role', 'Função',
                options: const {'Professor': 'Professor(a)', 'Colaborador': 'Colaborador(a)', 'Coordenação': 'Coordenação'},
                initial: p?.role ?? 'Professor'),
            TextSpec('group', 'Turma', initial: p?.classGroup ?? ''),
          ]),
          TextSpec('contact', 'Contato', initial: p?.contact ?? ''),
        ],
        onDelete: p == null
            ? null
            : () => runAction(context, () => ref.read(churchRepositoryProvider).deletePerson(p.id)));
    if (v == null || !context.mounted) return;
    await runAction(
        context,
        () => ref.read(churchRepositoryProvider).savePerson(
              id: p?.id,
              name: v['name']! as String,
              role: v['role']! as String,
              classGroup: v['group']! as String,
              contact: v['contact']! as String,
            ));
  }

  Future<void> _meetingDialog(BuildContext context, WidgetRef ref, List<Project> projects,
      {Meeting? m}) async {
    final start = m?.startAt ?? DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day, 19, 30);
    final v = await showFormDialog(context,
        title: m == null ? 'Nova reunião' : 'Editar reunião',
        width: 600,
        fields: [
          TextSpec('title', 'Título', initial: m?.title ?? 'Reunião da EBD', required: true),
          ChoiceSpec<String?>('project', 'Projeto',
              options: {null: 'Nenhum', for (final p in projects) p.id: p.name}, initial: m?.projectId),
          RowSpec([
            DateSpec('date', 'Data', initial: dateOnly(start), required: true),
            TimeSpec('start', 'Início', initial: TimeOfDay.fromDateTime(start)),
            TimeSpec('end', 'Fim',
                initial: TimeOfDay.fromDateTime(m?.endAt ?? start.add(const Duration(hours: 1)))),
          ]),
          TextSpec('location', 'Local', initial: m?.location ?? ''),
          TextSpec('decisions', 'Decisões', initial: m?.decisions ?? '', lines: 3),
          TextSpec('notes', 'Observações', initial: m?.notes ?? '', lines: 2),
        ],
        onDelete: m == null
            ? null
            : () => runAction(context, () => ref.read(churchRepositoryProvider).deleteMeeting(m.id)));
    if (v == null || !context.mounted) return;
    final date = v['date']! as DateTime;
    await runAction(
        context,
        () => ref.read(churchRepositoryProvider).saveMeeting(
              id: m?.id,
              projectId: v['project'] as String?,
              title: v['title']! as String,
              start: atTime(date, v['start']! as TimeOfDay),
              end: atTime(date, v['end']! as TimeOfDay),
              location: v['location']! as String,
              decisions: v['decisions']! as String,
              notes: v['notes']! as String,
            ),
        success: 'Reunião salva e adicionada à agenda.');
  }
}
