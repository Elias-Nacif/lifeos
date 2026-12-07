import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:path/path.dart' as pathlib;

import '../../data/database.dart';
import '../../data/task_repository.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../../services/platform_files.dart';
import '../../shared/responsive.dart';

/// Abre o editor de tarefas (criação ou edição) e grava o resultado.
Future<void> openTaskEditor(BuildContext context, WidgetRef ref,
    {Task? task, String? parentId, String? projectId}) async {
  final result = await showDialog<_TaskResult>(
    context: context,
    builder: (_) => TaskEditorDialog(
      initial: task == null
          ? null
          : TaskDraft.fromRow(task),
      parentId: parentId ?? task?.parentId,
      projectId: projectId,
    ),
  );
  if (result == null || !context.mounted) return;
  final repo = ref.read(taskRepositoryProvider);
  try {
    if (result.delete) {
      await repo.delete(task!.id);
      if (context.mounted) showInfo(context, 'Tarefa excluída.');
    } else if (task == null) {
      await repo.create(result.draft!);
      if (context.mounted) showInfo(context, 'Tarefa criada.');
    } else {
      await repo.update(task.id, result.draft!);
      if (context.mounted) showInfo(context, 'Tarefa salva.');
    }
  } catch (e) {
    if (context.mounted) await showError(context, e);
  }
}

class _TaskResult {
  const _TaskResult.save(this.draft) : delete = false;
  const _TaskResult.delete()
      : draft = null,
        delete = true;
  final TaskDraft? draft;
  final bool delete;
}

class TaskEditorDialog extends ConsumerStatefulWidget {
  const TaskEditorDialog({super.key, this.initial, this.parentId, this.projectId});
  final TaskDraft? initial;
  final String? parentId;
  final String? projectId;

  @override
  ConsumerState<TaskEditorDialog> createState() => _TaskEditorDialogState();
}

class _TaskEditorDialogState extends ConsumerState<TaskEditorDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title, _description, _category, _notes,
      _estimate, _spent, _assignee;
  late LifeArea _area;
  late Priority _priority;
  late TaskStatus _status;
  late int _difficulty;
  DateTime? _deadline;
  TimeOfDay _deadlineTime = const TimeOfDay(hour: 23, minute: 59);
  DateTime? _startDate;
  String? _projectId;
  late List<String> _attachments;
  RecurrenceRule? _rule;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _title = TextEditingController(text: i?.title ?? '');
    _description = TextEditingController(text: i?.description ?? '');
    _category = TextEditingController(text: i?.category ?? '');
    _notes = TextEditingController(text: i?.notes ?? '');
    _estimate = TextEditingController(
        text: i?.estimatedMinutes == null ? '' : '${i!.estimatedMinutes}');
    _spent = TextEditingController(text: '${i?.spentMinutes ?? 0}');
    _assignee = TextEditingController(text: i?.assignee ?? '');
    _area = i?.area ?? LifeArea.pessoal;
    _priority = i?.priority ?? Priority.normal;
    _status = i?.status ?? TaskStatus.naoIniciada;
    _difficulty = i?.difficulty ?? 3;
    if (i?.deadline != null) {
      _deadline = dateOnly(i!.deadline!);
      _deadlineTime = TimeOfDay.fromDateTime(i.deadline!);
    }
    _startDate = i?.startDate;
    _projectId = i?.projectId ?? widget.projectId;
    _attachments = [...(i?.attachments ?? const <String>[])];
    _rule = i?.rule;
  }

  @override
  void dispose() {
    for (final c in [
      _title, _description, _category, _notes, _estimate, _spent, _assignee
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final deadline = _deadline == null
        ? null
        : DateTime(_deadline!.year, _deadline!.month, _deadline!.day,
            _deadlineTime.hour, _deadlineTime.minute);
    final draft = TaskDraft(
      title: _title.text,
      area: _area,
      description: _description.text,
      category: _category.text.trim(),
      priority: _priority,
      deadline: deadline,
      startDate: _startDate,
      estimatedMinutes:
          _estimate.text.trim().isEmpty ? null : int.tryParse(_estimate.text.trim()),
      spentMinutes: int.tryParse(_spent.text.trim()) ?? 0,
      difficulty: _difficulty,
      status: _status,
      projectId: _projectId,
      parentId: widget.parentId,
      assignee: _assignee.text,
      attachments: _attachments,
      notes: _notes.text,
      rule: deadline == null ? null : _rule,
    );
    final error = draft.validate();
    if (error != null) {
      showError(context, ArgumentError(error));
      return;
    }
    Navigator.pop(context, _TaskResult.save(draft));
  }

  Future<void> _addAttachment() async {
    final file = await openFile();
    if (file == null) return;
    final path = await keepAttachment(file.path);
    if (mounted) setState(() => _attachments.add(path));
  }

  @override
  Widget build(BuildContext context) {
    final projects = ref.watch(projectsProvider).valueOrNull ?? const <Project>[];
    final editing = widget.initial != null;
    String? intValidator(String? v) {
      if (v == null || v.trim().isEmpty) return null;
      final n = int.tryParse(v.trim());
      return (n == null || n < 0) ? 'Número inválido' : null;
    }

    return AdaptiveDialog(
      title: Text(editing
          ? 'Editar tarefa'
          : (widget.parentId == null ? 'Nova tarefa' : 'Nova subtarefa')),
      content: SizedBox(
        width: 560,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _title,
                  autofocus: !editing,
                  maxLength: 300,
                  decoration: const InputDecoration(labelText: 'Nome'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Informe um nome' : null,
                ),
                AdaptiveRow(children: [
                  Expanded(
                      child: AreaDropdown(
                          value: _area, onChanged: (a) => setState(() => _area = a))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _category,
                      decoration: const InputDecoration(
                          labelText: 'Categoria', hintText: 'Ex.: leitura, prova'),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                AdaptiveRow(children: [
                  Expanded(
                    child: DropdownButtonFormField<Priority>(
                      initialValue: _priority,
                      decoration: const InputDecoration(labelText: 'Prioridade'),
                      items: [
                        for (final p in Priority.values)
                          DropdownMenuItem(value: p, child: Text(p.label)),
                      ],
                      onChanged: (v) => setState(() => _priority = v ?? _priority),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<TaskStatus>(
                      initialValue:
                          _status == TaskStatus.atrasada ? TaskStatus.naoIniciada : _status,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: [
                        for (final s in TaskStatus.values)
                          if (s != TaskStatus.atrasada)
                            DropdownMenuItem(value: s, child: Text(s.label)),
                      ],
                      onChanged: (v) => setState(() => _status = v ?? _status),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                AdaptiveRow(children: [
                  Expanded(
                    flex: 3,
                    child: DateField(
                      label: 'Prazo',
                      value: _deadline,
                      allowClear: true,
                      onChanged: (d) => setState(() => _deadline = d),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TimeField(
                      label: 'Hora',
                      value: _deadlineTime,
                      onChanged: (t) => setState(() => _deadlineTime = t),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: DateField(
                      label: 'Início',
                      value: _startDate,
                      allowClear: true,
                      onChanged: (d) => setState(() => _startDate = d),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                AdaptiveRow(children: [
                  Expanded(
                    child: TextFormField(
                      controller: _estimate,
                      keyboardType: TextInputType.number,
                      validator: intValidator,
                      decoration: const InputDecoration(
                          labelText: 'Tempo estimado (min)'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _spent,
                      keyboardType: TextInputType.number,
                      validator: intValidator,
                      decoration: const InputDecoration(
                          labelText: 'Tempo realizado (min)'),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  const Text('Dificuldade'),
                  Expanded(
                    child: Slider(
                      value: _difficulty.toDouble(),
                      min: 1,
                      max: 5,
                      divisions: 4,
                      label: '$_difficulty',
                      onChanged: (v) => setState(() => _difficulty = v.round()),
                    ),
                  ),
                  Text('$_difficulty/5'),
                ]),
                if (widget.parentId == null)
                  DropdownButtonFormField<String?>(
                    initialValue: projects.any((p) => p.id == _projectId)
                        ? _projectId
                        : null,
                    decoration: const InputDecoration(labelText: 'Projeto'),
                    items: [
                      const DropdownMenuItem<String?>(
                          value: null, child: Text('Sem projeto')),
                      for (final p in projects)
                        DropdownMenuItem<String?>(value: p.id, child: Text(p.name)),
                    ],
                    onChanged: (v) => setState(() => _projectId = v),
                  ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _assignee,
                  decoration: const InputDecoration(
                      labelText: 'Responsável', hintText: 'Opcional'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _ruleKey(_rule),
                  decoration: InputDecoration(
                    labelText: 'Recorrência',
                    helperText: _deadline == null
                        ? 'Defina um prazo para repetir a tarefa.'
                        : 'Ao concluir, a próxima ocorrência é criada.',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'none', child: Text('Não repete')),
                    DropdownMenuItem(value: 'daily', child: Text('Diária')),
                    DropdownMenuItem(value: 'weekly', child: Text('Semanal')),
                    DropdownMenuItem(value: 'biweekly', child: Text('Quinzenal')),
                    DropdownMenuItem(value: 'monthly', child: Text('Mensal')),
                    DropdownMenuItem(value: 'yearly', child: Text('Anual')),
                  ],
                  onChanged: _deadline == null
                      ? null
                      : (v) => setState(() => _rule = switch (v) {
                            'daily' => RecurrenceRule.daily(),
                            'weekly' => RecurrenceRule.weekly(),
                            'biweekly' => RecurrenceRule.biweekly(),
                            'monthly' => RecurrenceRule.monthly(),
                            'yearly' => RecurrenceRule.yearly(),
                            _ => null,
                          }),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Descrição'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Observações'),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Anexos', style: Theme.of(context).textTheme.labelLarge),
                      for (final a in _attachments)
                        InputChip(
                          label: Text(pathlib.basename(a)),
                          tooltip: a,
                          onPressed: () => openAttachment(a),
                          onDeleted: () => setState(() => _attachments.remove(a)),
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.attach_file, size: 16),
                        label: const Text('Anexar arquivo'),
                        onPressed: _addAttachment,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (editing)
          TextButton.icon(
            onPressed: () async {
              final ok = await confirm(context,
                  title: 'Excluir tarefa?',
                  message: 'A tarefa e suas subtarefas serão excluídas.',
                  ok: 'Excluir');
              if (ok && context.mounted) {
                Navigator.pop(context, const _TaskResult.delete());
              }
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Excluir'),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _save, child: const Text('Salvar')),
      ],
    );
  }

  static String _ruleKey(RecurrenceRule? r) {
    if (r == null) return 'none';
    return switch ((r.frequency, r.interval)) {
      (RecurrenceFrequency.daily, _) => 'daily',
      (RecurrenceFrequency.weekly, 2) => 'biweekly',
      (RecurrenceFrequency.weekly, _) => 'weekly',
      (RecurrenceFrequency.monthly, _) => 'monthly',
      (RecurrenceFrequency.yearly, _) => 'yearly',
    };
  }
}

/// Texto curto com o tempo da tarefa ("1h30 de 3h").
String taskTimeLabel(Task t) {
  if (t.estimatedMinutes == null) {
    return t.spentMinutes > 0 ? formatMinutes(t.spentMinutes) : '';
  }
  return '${formatMinutes(t.spentMinutes)} de ${formatMinutes(t.estimatedMinutes!)}';
}
