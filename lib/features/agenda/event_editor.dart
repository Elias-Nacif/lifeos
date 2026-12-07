import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../data/event_repository.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../../shared/responsive.dart';

/// Abre o editor de eventos e executa todo o fluxo:
/// validação → escolha do escopo (séries) → aviso de conflitos → gravação.
Future<void> openEventEditor(
  BuildContext context,
  WidgetRef ref, {
  CalendarEntry? entry,
  DateTime? initialStart,
  EventDraft? template,
}) async {
  final repo = ref.read(eventRepositoryProvider);
  final settings = ref.read(settingsProvider);
  EventDraft? initial;
  final isNew = entry == null;
  if (entry != null) {
    final row = await repo.byId(entry.eventId);
    if (row == null) return;
    final base = EventDraft.fromRow(row);
    // Mostra o horário da ocorrência clicada (não o início da série).
    initial = base.copyWith(
        title: entry.title, start: entry.interval.start, end: entry.interval.end);
  }
  if (!context.mounted) return;

  final result = await showDialog<_EditorResult>(
    context: context,
    builder: (_) => EventEditorDialog(
      initial: initial ?? template,
      isNew: isNew,
      initialStart: initialStart,
      defaultReminder: settings.defaultReminderMinutes,
      isRecurringOccurrence: entry?.isRecurring ?? false,
    ),
  );
  if (result == null || !context.mounted) return;

  try {
    EditScope scope = EditScope.all;
    if (entry != null && entry.isRecurring) {
      final chosen = await _askScope(context,
          result.delete ? 'Excluir evento recorrente' : 'Editar evento recorrente');
      if (chosen == null) return;
      scope = chosen;
    }

    if (result.delete) {
      await repo.deleteOccurrence(entry!, scope);
      if (context.mounted) showInfo(context, 'Evento excluído.');
      return;
    }

    final draft = result.draft!;
    final conflicts = await repo.conflictsFor(
      draft,
      eventId: entry?.eventId,
      originalStart: scope == EditScope.onlyThis ? entry?.originalStart : null,
    );
    if (conflicts.isNotEmpty && context.mounted) {
      final ok = await _confirmConflicts(context, conflicts);
      if (!ok) return;
    }

    if (entry == null) {
      await repo.create(draft);
    } else if (!entry.isRecurring) {
      await repo.updateSeries(entry.eventId, draft);
    } else {
      await repo.updateOccurrence(entry: entry, draft: draft, scope: scope);
    }
    if (context.mounted) showInfo(context, 'Evento salvo.');
  } catch (e) {
    if (context.mounted) await showError(context, e);
  }
}

Future<EditScope?> _askScope(BuildContext context, String title) =>
    showDialog<EditScope>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(title),
        children: [
          for (final s in EditScope.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, s),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(s.label),
              ),
            ),
        ],
      ),
    );

Future<bool> _confirmConflicts(BuildContext context, List<Conflict> conflicts) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded),
      title: const Text('Conflito de horário'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Este compromisso se sobrepõe a:'),
            const SizedBox(height: 8),
            for (final cf in conflicts.take(6))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text('• ${cf.b.title} — ${formatDayHeader(cf.overlap.start)}, '
                    '${formatInterval(cf.b.interval)}'
                    '${cf.b.tentative ? ' (a confirmar)' : ''}'),
              ),
            if (conflicts.length > 6) Text('… e mais ${conflicts.length - 6}.'),
            const SizedBox(height: 12),
            const Text('Você pode salvar mesmo assim, se for uma exceção.'),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false), child: const Text('Voltar')),
        FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Salvar mesmo assim')),
      ],
    ),
  );
  return r ?? false;
}

class _EditorResult {
  const _EditorResult.save(this.draft) : delete = false;
  const _EditorResult.delete()
      : draft = null,
        delete = true;
  final EventDraft? draft;
  final bool delete;
}

enum _RepeatKind { nenhuma, diaria, semanal, quinzenal, mensal, anual, personalizada }

enum _EndKind { nunca, data, vezes }

class EventEditorDialog extends StatefulWidget {
  const EventEditorDialog({
    super.key,
    this.initial,
    this.initialStart,
    this.defaultReminder = 15,
    this.isRecurringOccurrence = false,
    this.isNew = false,
  });

  final bool isNew;
  final EventDraft? initial;
  final DateTime? initialStart;
  final int defaultReminder;
  final bool isRecurringOccurrence;

  @override
  State<EventEditorDialog> createState() => _EventEditorDialogState();
}

class _EventEditorDialogState extends State<EventEditorDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title, _location, _participants,
      _description, _notes, _interval, _count;
  late LifeArea _area;
  late DateTime _date;
  late TimeOfDay _start, _end;
  late bool _allDay;
  late EventStatus _status;
  late List<int> _reminders;
  _RepeatKind _repeat = _RepeatKind.nenhuma;
  RecurrenceFrequency _customFreq = RecurrenceFrequency.weekly;
  Set<int> _weekdays = {};
  _EndKind _endKind = _EndKind.nunca;
  DateTime? _until;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    final now = DateTime.now();
    final defaultStart = widget.initialStart ??
        DateTime(now.year, now.month, now.day, now.hour + 1);
    final start = i?.start ?? defaultStart;
    final end = i?.end ?? start.add(const Duration(hours: 1));
    _title = TextEditingController(text: i?.title ?? '');
    _location = TextEditingController(text: i?.location ?? '');
    _participants = TextEditingController(text: i?.participants ?? '');
    _description = TextEditingController(text: i?.description ?? '');
    _notes = TextEditingController(text: i?.notes ?? '');
    _area = i?.area ?? LifeArea.pessoal;
    _date = dateOnly(start);
    _start = TimeOfDay.fromDateTime(start);
    _end = TimeOfDay.fromDateTime(end);
    _allDay = i?.allDay ?? false;
    _status = i?.status ?? EventStatus.confirmado;
    _reminders = [...(i?.reminders ?? [widget.defaultReminder])];
    final rule = i?.rule;
    _interval = TextEditingController(text: '${rule?.interval ?? 1}');
    _count = TextEditingController(text: '${rule?.count ?? 10}');
    if (rule != null) {
      _weekdays = {...rule.weekdays};
      _until = rule.until;
      _endKind = rule.until != null
          ? _EndKind.data
          : (rule.count != null ? _EndKind.vezes : _EndKind.nunca);
      _customFreq = rule.frequency;
      _repeat = switch ((rule.frequency, rule.interval)) {
        (RecurrenceFrequency.daily, 1) => _RepeatKind.diaria,
        (RecurrenceFrequency.weekly, 1) => _RepeatKind.semanal,
        (RecurrenceFrequency.weekly, 2) => _RepeatKind.quinzenal,
        (RecurrenceFrequency.monthly, 1) => _RepeatKind.mensal,
        (RecurrenceFrequency.yearly, 1) => _RepeatKind.anual,
        _ => _RepeatKind.personalizada,
      };
    }
  }

  @override
  void dispose() {
    for (final c in [
      _title, _location, _participants, _description, _notes, _interval, _count
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  DateTime _at(TimeOfDay t) =>
      DateTime(_date.year, _date.month, _date.day, t.hour, t.minute);

  RecurrenceRule? _buildRule() {
    final until = _endKind == _EndKind.data ? _until : null;
    final count =
        _endKind == _EndKind.vezes ? int.tryParse(_count.text)?.clamp(1, 9999) : null;
    final days = _weekdays.isEmpty ? {_date.weekday} : _weekdays;
    switch (_repeat) {
      case _RepeatKind.nenhuma:
        return null;
      case _RepeatKind.diaria:
        return RecurrenceRule.daily(until: until, count: count);
      case _RepeatKind.semanal:
        return RecurrenceRule.weekly(weekdays: days, until: until, count: count);
      case _RepeatKind.quinzenal:
        return RecurrenceRule.biweekly(weekdays: days, until: until, count: count);
      case _RepeatKind.mensal:
        return RecurrenceRule.monthly(until: until, count: count);
      case _RepeatKind.anual:
        return RecurrenceRule.yearly(until: until, count: count);
      case _RepeatKind.personalizada:
        final n = (int.tryParse(_interval.text) ?? 1).clamp(1, 365);
        return RecurrenceRule(
          frequency: _customFreq,
          interval: n,
          weekdays: _customFreq == RecurrenceFrequency.weekly ? days : const {},
          until: until,
          count: count,
        );
    }
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    var start = _at(_start);
    var end = _at(_end);
    if (_allDay) {
      start = _date;
      end = addDays(_date, 1);
    } else if (!end.isAfter(start)) {
      // Fim antes do início → atravessa a meia-noite.
      end = end.add(const Duration(days: 1));
    }
    final draft = EventDraft(
      title: _title.text,
      area: _area,
      start: start,
      end: end,
      description: _description.text,
      location: _location.text,
      participants: _participants.text,
      notes: _notes.text,
      allDay: _allDay,
      rule: _buildRule(),
      reminders: (_reminders.toSet().toList()..sort()),
      status: _status,
      sourceType: widget.initial?.sourceType ?? 'manual',
      sourceId: widget.initial?.sourceId,
    );
    final error = draft.validate();
    if (error != null) {
      showError(context, ArgumentError(error));
      return;
    }
    Navigator.pop(context, _EditorResult.save(draft));
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null && !widget.isNew;
    final weekly = _repeat == _RepeatKind.semanal ||
        _repeat == _RepeatKind.quinzenal ||
        (_repeat == _RepeatKind.personalizada &&
            _customFreq == RecurrenceFrequency.weekly);

    return AdaptiveDialog(
      title: Text(editing ? 'Editar compromisso' : 'Novo compromisso'),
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
                  decoration: const InputDecoration(labelText: 'Título'),
                  maxLength: 200,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Informe um título' : null,
                ),
                AdaptiveRow(children: [
                  Expanded(
                      child: AreaDropdown(
                          value: _area, onChanged: (a) => setState(() => _area = a))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<EventStatus>(
                      initialValue: _status,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: [
                        for (final s in EventStatus.values)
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
                        label: 'Data',
                        value: _date,
                        onChanged: (d) =>
                            setState(() => _date = dateOnly(d ?? _date))),
                  ),
                  const SizedBox(width: 12),
                  if (!_allDay) ...[
                    Expanded(
                        flex: 2,
                        child: TimeField(
                            label: 'Início',
                            value: _start,
                            onChanged: (t) => setState(() {
                                  final dur = _at(_end).difference(_at(_start));
                                  _start = t;
                                  _end = TimeOfDay.fromDateTime(_at(t).add(
                                      dur.isNegative ? const Duration(hours: 1) : dur));
                                }))),
                    const SizedBox(width: 12),
                    Expanded(
                        flex: 2,
                        child: TimeField(
                            label: 'Fim',
                            value: _end,
                            onChanged: (t) => setState(() => _end = t))),
                  ],
                ]),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _allDay,
                  title: const Text('Dia inteiro'),
                  onChanged: (v) => setState(() => _allDay = v ?? false),
                ),
                _recurrenceSection(weekly),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _location,
                    decoration: const InputDecoration(labelText: 'Local')),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _participants,
                    decoration: const InputDecoration(
                        labelText: 'Participantes', hintText: 'Separados por vírgula')),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _description,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Descrição')),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Observações')),
                const SizedBox(height: 12),
                _remindersSection(),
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
                  title: 'Excluir compromisso?',
                  message: 'Esta ação remove o compromisso da agenda.',
                  ok: 'Excluir');
              if (ok && context.mounted) {
                Navigator.pop(context, const _EditorResult.delete());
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

  Widget _recurrenceSection(bool weekly) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<_RepeatKind>(
              initialValue: _repeat,
              decoration: const InputDecoration(labelText: 'Repetição'),
              items: const [
                DropdownMenuItem(value: _RepeatKind.nenhuma, child: Text('Não repete')),
                DropdownMenuItem(value: _RepeatKind.diaria, child: Text('Diária')),
                DropdownMenuItem(value: _RepeatKind.semanal, child: Text('Semanal')),
                DropdownMenuItem(value: _RepeatKind.quinzenal, child: Text('Quinzenal')),
                DropdownMenuItem(value: _RepeatKind.mensal, child: Text('Mensal')),
                DropdownMenuItem(value: _RepeatKind.anual, child: Text('Anual')),
                DropdownMenuItem(
                    value: _RepeatKind.personalizada, child: Text('Personalizada')),
              ],
              onChanged: (v) => setState(() => _repeat = v ?? _repeat),
            ),
          ),
          if (_repeat == _RepeatKind.personalizada) ...[
            const SizedBox(width: 12),
            SizedBox(
              width: 80,
              child: TextFormField(
                controller: _interval,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'A cada'),
                validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? '≥ 1' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<RecurrenceFrequency>(
                initialValue: _customFreq,
                decoration: const InputDecoration(labelText: 'Unidade'),
                items: const [
                  DropdownMenuItem(value: RecurrenceFrequency.daily, child: Text('dias')),
                  DropdownMenuItem(
                      value: RecurrenceFrequency.weekly, child: Text('semanas')),
                  DropdownMenuItem(
                      value: RecurrenceFrequency.monthly, child: Text('meses')),
                  DropdownMenuItem(value: RecurrenceFrequency.yearly, child: Text('anos')),
                ],
                onChanged: (v) => setState(() => _customFreq = v ?? _customFreq),
              ),
            ),
          ],
        ]),
        if (weekly) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  label: Text(weekdayShortPt[d]!),
                  selected: _weekdays.contains(d) ||
                      (_weekdays.isEmpty && d == _date.weekday),
                  onSelected: (sel) => setState(() {
                    if (_weekdays.isEmpty) _weekdays = {_date.weekday};
                    if (sel) {
                      _weekdays.add(d);
                    } else {
                      _weekdays.remove(d);
                    }
                  }),
                ),
            ],
          ),
        ],
        if (_repeat != _RepeatKind.nenhuma) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<_EndKind>(
                initialValue: _endKind,
                decoration: const InputDecoration(labelText: 'Termina'),
                items: const [
                  DropdownMenuItem(value: _EndKind.nunca, child: Text('Nunca')),
                  DropdownMenuItem(value: _EndKind.data, child: Text('Em uma data')),
                  DropdownMenuItem(value: _EndKind.vezes, child: Text('Após N vezes')),
                ],
                onChanged: (v) => setState(() {
                  _endKind = v ?? _endKind;
                  if (_endKind == _EndKind.data) _until ??= addDays(_date, 90);
                }),
              ),
            ),
            const SizedBox(width: 12),
            if (_endKind == _EndKind.data)
              Expanded(
                child: DateField(
                  label: 'Até',
                  value: _until,
                  onChanged: (d) => setState(() => _until = d),
                ),
              ),
            if (_endKind == _EndKind.vezes)
              Expanded(
                child: TextFormField(
                  controller: _count,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Repetições'),
                  validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? '≥ 1' : null,
                ),
              ),
          ]),
        ],
      ],
    );
  }

  Widget _remindersSection() {
    const options = [0, 5, 10, 15, 30, 60, 120, 1440];
    String label(int m) => m == 0
        ? 'Na hora'
        : (m >= 1440 ? '${m ~/ 1440} dia antes' : '${formatMinutes(m)} antes');
    return Align(
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Lembretes', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in options)
                FilterChip(
                  label: Text(label(m)),
                  selected: _reminders.contains(m),
                  onSelected: (s) => setState(() {
                    if (s) {
                      _reminders.add(m);
                    } else {
                      _reminders.remove(m);
                    }
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
