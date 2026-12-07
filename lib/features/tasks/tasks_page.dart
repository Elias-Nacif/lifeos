import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/database.dart';
import '../../data/task_repository.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import 'task_editor.dart';
import '../../shared/responsive.dart';

enum _StatusFilter { abertas, atrasadas, concluidas, todas }

enum _Sort { prazo, prioridade, criacao }

class TasksPage extends ConsumerStatefulWidget {
  const TasksPage({super.key});

  @override
  ConsumerState<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends ConsumerState<TasksPage> {
  _StatusFilter _status = _StatusFilter.abertas;
  _Sort _sort = _Sort.prazo;
  LifeArea? _area;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        floatingActionButton: Builder(
          builder: (context) => FloatingActionButton.extended(
            onPressed: () {
              final tab = DefaultTabController.of(context).index;
              if (tab == 0) {
                openTaskEditor(context, ref);
              } else {
                openProjectEditor(context, ref);
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('Novo'),
          ),
        ),
        body: Column(
          children: [
            const PageHeader(
              title: 'Tarefas e projetos',
              subtitle: 'Gerenciador compartilhado entre todas as áreas',
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [Tab(text: 'Tarefas'), Tab(text: 'Projetos')],
              ),
            ),
            Expanded(
              child: TabBarView(children: [
                _tasksTab(),
                const _ProjectsTab(),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tasksTab() {
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    final all = ref.watch(tasksProvider);
    final projects = {
      for (final p in ref.watch(projectsProvider).valueOrNull ?? const <Project>[])
        p.id: p
    };
    return all.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Erro ao carregar tarefas: $e')),
      data: (tasks) {
        TaskStatus st(Task t) =>
            effectiveTaskStatus(TaskStatus.fromName(t.status), t.deadline, now);
        final subtasks = <String, List<Task>>{};
        for (final t in tasks.where((t) => t.parentId != null)) {
          subtasks.putIfAbsent(t.parentId!, () => []).add(t);
        }
        var list = tasks.where((t) => t.parentId == null).where((t) {
          final s = st(t);
          final okStatus = switch (_status) {
            _StatusFilter.abertas => !s.isClosed,
            _StatusFilter.atrasadas => s == TaskStatus.atrasada,
            _StatusFilter.concluidas => s == TaskStatus.concluida,
            _StatusFilter.todas => true,
          };
          final okArea = _area == null || t.area == _area!.name;
          final okQuery = _query.isEmpty ||
              t.title.toLowerCase().contains(_query) ||
              t.category.toLowerCase().contains(_query);
          return okStatus && okArea && okQuery;
        }).toList();
        list.sort((a, b) => switch (_sort) {
              _Sort.prazo => _cmpDeadline(a, b),
              _Sort.prioridade => Priority.fromName(b.priority)
                  .weight
                  .compareTo(Priority.fromName(a.priority).weight),
              _Sort.criacao => b.createdAt.compareTo(a.createdAt),
            });

        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                hScroll(context, SegmentedButton<_StatusFilter>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: _StatusFilter.abertas, label: Text('Abertas')),
                    ButtonSegment(
                        value: _StatusFilter.atrasadas, label: Text('Atrasadas')),
                    ButtonSegment(
                        value: _StatusFilter.concluidas, label: Text('Concluídas')),
                    ButtonSegment(value: _StatusFilter.todas, label: Text('Todas')),
                  ],
                  selected: {_status},
                  onSelectionChanged: (s) => setState(() => _status = s.first),
                )),
                SizedBox(
                  width: 200,
                  child: DropdownButtonFormField<LifeArea?>(
                    initialValue: _area,
                    decoration: const InputDecoration(labelText: 'Área'),
                    items: [
                      const DropdownMenuItem<LifeArea?>(
                          value: null, child: Text('Todas')),
                      for (final a in LifeArea.values)
                        DropdownMenuItem<LifeArea?>(value: a, child: Text(a.label)),
                    ],
                    onChanged: (v) => setState(() => _area = v),
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: DropdownButtonFormField<_Sort>(
                    initialValue: _sort,
                    decoration: const InputDecoration(labelText: 'Ordenar por'),
                    items: const [
                      DropdownMenuItem(value: _Sort.prazo, child: Text('Prazo')),
                      DropdownMenuItem(
                          value: _Sort.prioridade, child: Text('Prioridade')),
                      DropdownMenuItem(value: _Sort.criacao, child: Text('Criação')),
                    ],
                    onChanged: (v) => setState(() => _sort = v ?? _sort),
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: TextField(
                    decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search), labelText: 'Buscar'),
                    onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(child: EmptyHint('Nenhuma tarefa encontrada.'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 96),
                    itemCount: list.length,
                    itemBuilder: (context, i) => _TaskTile(
                      task: list[i],
                      status: st(list[i]),
                      subtasks: subtasks[list[i].id] ?? const [],
                      project: projects[list[i].projectId],
                      now: now,
                    ),
                  ),
          ),
        ]);
      },
    );
  }

  static int _cmpDeadline(Task a, Task b) {
    if (a.deadline == null && b.deadline == null) {
      return b.createdAt.compareTo(a.createdAt);
    }
    if (a.deadline == null) return 1;
    if (b.deadline == null) return -1;
    return a.deadline!.compareTo(b.deadline!);
  }
}

class _TaskTile extends ConsumerWidget {
  const _TaskTile({
    required this.task,
    required this.status,
    required this.subtasks,
    required this.project,
    required this.now,
  });

  final Task task;
  final TaskStatus status;
  final List<Task> subtasks;
  final Project? project;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(taskRepositoryProvider);
    final scheme = Theme.of(context).colorScheme;
    final area = LifeArea.fromName(task.area);
    final priority = Priority.fromName(task.priority);
    final done = status == TaskStatus.concluida;
    final doneSubs =
        subtasks.where((s) => s.status == TaskStatus.concluida.name).length;
    final canSchedule = !status.isClosed &&
        (task.estimatedMinutes ?? 0) > task.spentMinutes;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Checkbox(
          value: done,
          onChanged: (v) => repo.setStatus(
              task.id, v == true ? TaskStatus.concluida : TaskStatus.naoIniciada),
        ),
        title: Text(task.title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              decoration: done ? TextDecoration.lineThrough : null,
            )),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                AreaDot(area),
                const SizedBox(width: 4),
                Text(area.label),
              ]),
              Text(priority.label,
                  style: TextStyle(
                      color: priority.weight >= 3 ? scheme.error : null,
                      fontWeight: priority.weight >= 3 ? FontWeight.w600 : null)),
              Text(status.label,
                  style: TextStyle(
                      color: status == TaskStatus.atrasada ? scheme.error : null)),
              if (task.deadline != null)
                Text('Prazo ${formatRelativeDateTime(task.deadline!, now)}'),
              if (taskTimeLabel(task).isNotEmpty) Text('⏱ ${taskTimeLabel(task)}'),
              if (subtasks.isNotEmpty) Text('☑ $doneSubs/${subtasks.length}'),
              if (project != null) Text('📁 ${project!.name}'),
              if (task.recurrence != null) const Text('↻ recorrente'),
            ],
          ),
        ),
        trailing: isCompact(context)
            ? PopupMenuButton<String>(
                tooltip: 'Ações',
                onSelected: (v) {
                  if (v == 'agendar') context.go('/planejador?tarefa=${task.id}');
                  if (v == 'editar') openTaskEditor(context, ref, task: task);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                      value: 'agendar',
                      enabled: canSchedule,
                      child: const Text('Agendar no planejador')),
                  const PopupMenuItem(value: 'editar', child: Text('Editar')),
                ],
              )
            : Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: canSchedule
                ? 'Agendar no planejador'
                : 'Informe o tempo estimado para agendar',
            onPressed: canSchedule
                ? () => context.go('/planejador?tarefa=${task.id}')
                : null,
            icon: const Icon(Icons.event_available_outlined),
          ),
          IconButton(
            tooltip: 'Editar',
            onPressed: () => openTaskEditor(context, ref, task: task),
            icon: const Icon(Icons.edit_outlined),
          ),
        ]),
        childrenPadding: const EdgeInsets.fromLTRB(56, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (task.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(task.description),
            ),
          for (final s in subtasks)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: s.status == TaskStatus.concluida.name,
              title: Text(s.title),
              secondary: IconButton(
                tooltip: 'Editar subtarefa',
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: () => openTaskEditor(context, ref, task: s),
              ),
              onChanged: (v) => repo.setStatus(
                  s.id, v == true ? TaskStatus.concluida : TaskStatus.naoIniciada),
            ),
          TextButton.icon(
            onPressed: () => openTaskEditor(context, ref, parentId: task.id),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Adicionar subtarefa'),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- projetos

class _ProjectsTab extends ConsumerWidget {
  const _ProjectsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider);
    final tasks = ref.watch(tasksProvider).valueOrNull ?? const <Task>[];
    return projects.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Erro: $e')),
      data: (list) {
        if (list.isEmpty) {
          return const Center(
              child: EmptyHint('Nenhum projeto. Use "Novo" para criar.'));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 96),
          children: [
            for (final p in list)
              _ProjectCard(
                project: p,
                tasks: tasks
                    .where((t) => t.projectId == p.id && t.parentId == null)
                    .toList(),
                progress: projectProgress(p.id, tasks),
              ),
          ],
        );
      },
    );
  }
}

class _ProjectCard extends ConsumerWidget {
  const _ProjectCard(
      {required this.project, required this.tasks, required this.progress});
  final Project project;
  final List<Task> tasks;
  final double progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final area = LifeArea.fromName(project.area);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: CircleAvatar(
          backgroundColor: areaColor(area).withValues(alpha: 0.2),
          child: Icon(Icons.folder_outlined, color: areaColor(area)),
        ),
        title: Text(project.name,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text([
              area.label,
              '${tasks.length} tarefa(s)',
              if (project.deadline != null) 'prazo ${formatDate(project.deadline!)}',
              if (project.owners.isNotEmpty) 'resp.: ${project.owners}',
            ].join(' · ')),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              borderRadius: BorderRadius.circular(3),
            ),
            Text('${(progress * 100).round()}% concluído',
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            switch (v) {
              case 'tarefa':
                await openTaskEditor(context, ref, projectId: project.id);
              case 'editar':
                await openProjectEditor(context, ref, project: project);
              case 'excluir':
                final ok = await confirm(context,
                    title: 'Excluir projeto?',
                    message: 'As tarefas serão mantidas, sem projeto.',
                    ok: 'Excluir');
                if (ok) await ref.read(taskRepositoryProvider).deleteProject(project.id);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'tarefa', child: Text('Nova tarefa no projeto')),
            PopupMenuItem(value: 'editar', child: Text('Editar projeto')),
            PopupMenuItem(value: 'excluir', child: Text('Excluir projeto')),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(72, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (project.description.isNotEmpty) Text(project.description),
          for (final t in tasks)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                t.status == TaskStatus.concluida.name
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                size: 18,
              ),
              title: Text(t.title),
              subtitle: t.deadline == null ? null : Text(formatDateTime(t.deadline!)),
              onTap: () => openTaskEditor(context, ref, task: t),
            ),
          if (project.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Observações: ${project.notes}'),
            ),
        ],
      ),
    );
  }
}

Future<void> openProjectEditor(BuildContext context, WidgetRef ref,
    {Project? project}) async {
  final draft = await showDialog<ProjectDraft>(
    context: context,
    builder: (_) => _ProjectDialog(
        initial: project == null ? null : ProjectDraft.fromRow(project)),
  );
  if (draft == null || !context.mounted) return;
  final repo = ref.read(taskRepositoryProvider);
  try {
    if (project == null) {
      await repo.createProject(draft);
    } else {
      await repo.updateProject(project.id, draft);
    }
  } catch (e) {
    if (context.mounted) await showError(context, e);
  }
}

class _ProjectDialog extends StatefulWidget {
  const _ProjectDialog({this.initial});
  final ProjectDraft? initial;

  @override
  State<_ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends State<_ProjectDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _description, _owners, _notes;
  late LifeArea _area;
  DateTime? _start, _deadline;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _name = TextEditingController(text: i?.name ?? '');
    _description = TextEditingController(text: i?.description ?? '');
    _owners = TextEditingController(text: i?.owners ?? '');
    _notes = TextEditingController(text: i?.notes ?? '');
    _area = i?.area ?? LifeArea.pessoal;
    _start = i?.startDate;
    _deadline = i?.deadline;
  }

  @override
  void dispose() {
    for (final c in [_name, _description, _owners, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveDialog(
      title: Text(widget.initial == null ? 'Novo projeto' : 'Editar projeto'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nome'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Informe o nome' : null,
              ),
              const SizedBox(height: 12),
              AreaDropdown(value: _area, onChanged: (a) => setState(() => _area = a)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                    child: DateField(
                        label: 'Início',
                        value: _start,
                        allowClear: true,
                        onChanged: (d) => setState(() => _start = d))),
                const SizedBox(width: 12),
                Expanded(
                    child: DateField(
                        label: 'Prazo final',
                        value: _deadline,
                        allowClear: true,
                        onChanged: (d) => setState(() => _deadline = d))),
              ]),
              const SizedBox(height: 12),
              TextFormField(
                  controller: _owners,
                  decoration: const InputDecoration(labelText: 'Responsáveis')),
              const SizedBox(height: 12),
              TextFormField(
                  controller: _description,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Descrição')),
              const SizedBox(height: 12),
              TextFormField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Observações')),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(
              context,
              ProjectDraft(
                name: _name.text,
                area: _area,
                description: _description.text,
                startDate: _start,
                deadline: _deadline,
                owners: _owners.text,
                notes: _notes.text,
              ),
            );
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
