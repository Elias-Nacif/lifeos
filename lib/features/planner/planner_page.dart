import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/database.dart';
import '../../data/planner_service.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../../shared/responsive.dart';

class PlannerPage extends ConsumerStatefulWidget {
  const PlannerPage({super.key, this.preselected, this.preselectedPlan, this.allStudy = false});
  final String? preselected;
  final String? preselectedPlan;
  final bool allStudy;

  @override
  ConsumerState<PlannerPage> createState() => _PlannerPageState();
}

class _PlannerPageState extends ConsumerState<PlannerPage> {
  final Set<String> _selected = {};
  PlanDraft? _draft;
  bool _busy = false;
  bool _appliedAllStudy = false;

  @override
  void initState() {
    super.initState();
    if (widget.preselected != null) _selected.add(widget.preselected!);
    if (widget.preselectedPlan != null) _selected.add(widget.preselectedPlan!);
  }

  @override
  void didUpdateWidget(covariant PlannerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.preselected != null &&
        widget.preselected != oldWidget.preselected) {
      _selected.add(widget.preselected!);
    }
  }

  Future<void> _propose(List<String> ids) async {
    if (ids.isEmpty) return;
    final planIds = {
      for (final p in ref.read(studyPlansProvider).valueOrNull ?? const <StudyPlan>[]) p.id
    };
    setState(() => _busy = true);
    try {
      final draft = await ref.read(plannerServiceProvider).propose(
            taskIds: ids.where((i) => !planIds.contains(i)).toList(),
            planIds: ids.where(planIds.contains).toList(),
            settings: ref.read(settingsProvider),
          );
      setState(() => _draft = draft);
    } catch (e) {
      if (mounted) await showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    final d = _draft;
    if (d == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(plannerServiceProvider).approve(d,
          reminderMinutes: ref.read(settingsProvider).defaultReminderMinutes);
      if (mounted) {
        showInfo(context, 'Proposta aprovada e aplicada à agenda.');
        setState(() {
          _draft = null;
          _selected.clear();
        });
      }
    } catch (e) {
      if (mounted) await showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    final d = _draft;
    if (d == null) return;
    await ref.read(plannerServiceProvider).reject(d);
    if (mounted) {
      showInfo(context, 'Proposta rejeitada. Nada foi alterado na agenda.');
      setState(() => _draft = null);
    }
  }

  Future<void> _reorganizeAll() async {
    final r = await ref.read(plannerServiceProvider).reorganizableItems();
    await _propose([...r.taskIds, ...r.planIds]);
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    final tasks = ref.watch(tasksProvider).valueOrNull ?? const <Task>[];
    final plans = (ref.watch(studyPlansProvider).valueOrNull ?? const <StudyPlan>[])
        .where((p) => p.status == 'ativo')
        .toList();
    final sessions = ref.watch(studySessionsProvider).valueOrNull ?? const <StudySession>[];
    if (widget.allStudy && !_appliedAllStudy && plans.isNotEmpty) {
      _appliedAllStudy = true;
      _selected.addAll(plans.map((p) => p.id));
    }
    int studied(String planId) => sessions
        .where((x) => x.planId == planId && x.status != 'nao_realizada')
        .fold<int>(0, (s, x) => s + x.endAt.difference(x.startAt).inMinutes);
    final plannablePlans = plans.where((p) => p.requiredMinutes > studied(p.id)).toList();
    final blocks = ref.watch(plannerBlocksProvider).valueOrNull ?? const <PlannerBlockRow>[];
    final runs = ref.watch(plannerRunsProvider).valueOrNull ?? const <PlannerRun>[];

    final plannable = tasks
        .where((t) =>
            t.parentId == null &&
            !TaskStatus.fromName(t.status).isClosed &&
            (t.estimatedMinutes ?? 0) > t.spentMinutes)
        .toList()
      ..sort((a, b) => (a.deadline ?? DateTime(9999)).compareTo(b.deadline ?? DateTime(9999)));
    final toReview =
        blocks.where((b) => b.state == 'planejado' && b.endAt.isBefore(now)).toList();
    final withBlocks = {for (final b in blocks) b.itemId};
    final reorganizable = plannable.where((t) => withBlocks.contains(t.id)).map((t) => t.id).toList();

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: 48),
        children: [
          const PageHeader(
            title: 'Planejador semanal',
            subtitle: 'Motor determinístico — nenhuma mudança é aplicada sem a '
                'sua aprovação',
          ),
          if (_busy) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _draft == null
                ? Column(children: [
                    if (toReview.isNotEmpty) ...[
                      _ReviewCard(blocks: toReview, onReorganize: _reorganizeAll),
                      const SizedBox(height: 16),
                    ],
                    _selectionCard(plannable, reorganizable, now, plannablePlans, studied),
                    const SizedBox(height: 16),
                    _HistoryCard(runs: runs),
                  ])
                : _ProposalView(
                    draft: _draft!,
                    onChanged: () => setState(() {}),
                    onApprove: _busy ? null : _approve,
                    onReject: _busy ? null : _reject,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _selectionCard(List<Task> plannable, List<String> reorganizable, DateTime now,
      List<StudyPlan> plans, int Function(String) studied) {
    return SectionCard(
      title: 'O que planejar',
      icon: Icons.checklist,
      trailing: Wrap(spacing: 8, children: [
        OutlinedButton.icon(
          onPressed: _busy || (reorganizable.isEmpty && plans.isEmpty) ? null : _reorganizeAll,
          icon: const Icon(Icons.refresh),
          label: const Text('Reorganizar blocos existentes'),
        ),
        FilledButton.icon(
          onPressed: _busy || _selected.isEmpty
              ? null
              : () => _propose(_selected.toList()),
          icon: const Icon(Icons.auto_awesome_mosaic),
          label: Text('Gerar proposta (${_selected.length})'),
        ),
      ]),
      child: plannable.isEmpty && plans.isEmpty
          ? const EmptyHint('Nenhuma tarefa aberta com tempo estimado nem plano de estudos ativo. '
              'Informe o "Tempo estimado" nas tarefas ou crie planos em Faculdade → Plano de estudos.')
          : Column(children: [
              Row(children: [
                TextButton(
                  onPressed: () => setState(() {
                    _selected.addAll(plannable.map((t) => t.id));
                    _selected.addAll(plans.map((p) => p.id));
                  }),
                  child: const Text('Selecionar todas'),
                ),
                TextButton(
                  onPressed: () => setState(_selected.clear),
                  child: const Text('Limpar seleção'),
                ),
              ]),
              if (plans.isNotEmpty)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.only(top: 8, bottom: 4),
                    child: Text('Planos de estudo', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              for (final p in plans)
                CheckboxListTile(
                  value: _selected.contains(p.id),
                  onChanged: (v) => setState(() =>
                      v == true ? _selected.add(p.id) : _selected.remove(p.id)),
                  secondary: AreaDot(LifeArea.faculdade, size: 12),
                  title: Text('Estudo: ${p.content}'),
                  subtitle: Text([
                    'faltam ${formatMinutes(p.requiredMinutes - studied(p.id))}',
                    Priority.fromName(p.priority).label,
                    'prazo ${formatRelativeDateTime(p.deadline, now)}',
                    'dificuldade ${p.difficulty}/5',
                    if (p.weight > 0) 'peso ${(p.weight * 100).toStringAsFixed(0)}%',
                  ].join(' · ')),
                ),
              if (plans.isNotEmpty && plannable.isNotEmpty)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.only(top: 8, bottom: 4),
                    child: Text('Tarefas', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              for (final t in plannable)
                CheckboxListTile(
                  value: _selected.contains(t.id),
                  onChanged: (v) => setState(() =>
                      v == true ? _selected.add(t.id) : _selected.remove(t.id)),
                  secondary: AreaDot(LifeArea.fromName(t.area), size: 12),
                  title: Text(t.title),
                  subtitle: Text([
                    'faltam ${formatMinutes(t.estimatedMinutes! - t.spentMinutes)}',
                    Priority.fromName(t.priority).label,
                    t.deadline == null
                        ? 'sem prazo (horizonte de 14 dias)'
                        : 'prazo ${formatRelativeDateTime(t.deadline!, now)}',
                    'dificuldade ${t.difficulty}/5',
                  ].join(' · ')),
                ),
            ]),
    );
  }
}

class _ReviewCard extends ConsumerWidget {
  const _ReviewCard({required this.blocks, required this.onReorganize});
  final List<PlannerBlockRow> blocks;
  final VoidCallback onReorganize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(plannerServiceProvider);
    return SectionCard(
      title: 'Blocos passados para revisar',
      icon: Icons.rule,
      child: Column(children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Text('Informe o que foi realizado. Blocos não realizados '
              'liberam o horário e o tempo volta para a reorganização.'),
        ),
        for (final b in blocks)
          Builder(builder: (context) {
            final buttons = <Widget>[
              OutlinedButton(
                onPressed: () async {
                  // O bloco some da lista ao ser marcado: pega o mensageiro antes.
                  final messenger = ScaffoldMessenger.of(context);
                  await service.markMissed(b);
                  // Seção 8.8: sessão não realizada → recalcular a semana.
                  messenger.showSnackBar(SnackBar(
                    duration: const Duration(seconds: 8),
                    content: Text('"${b.title}" não foi realizado. Quer reorganizar a semana agora?'),
                    action: SnackBarAction(label: 'Reorganizar', onPressed: onReorganize),
                  ));
                },
                child: const Text('Não realizado'),
              ),
              FilledButton.tonal(
                onPressed: () => service.markDone(b),
                child: const Text('Realizado'),
              ),
            ];
            // No celular os botões ficam embaixo do bloco, com largura livre.
            if (isCompact(context)) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
  ListTile(
            contentPadding: EdgeInsets.zero,
            leading: AreaDot(LifeArea.fromName(b.area), size: 12),
            title: Text(b.title),
            subtitle: Text('${formatDayHeader(b.startAt)}, '
                '${formatInterval(TimeInterval(b.startAt, b.endAt))}'),
                ),
                Wrap(spacing: 8, runSpacing: 4, children: buttons),
                const SizedBox(height: 8),
              ]);
            }
            return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: AreaDot(LifeArea.fromName(b.area), size: 12),
            title: Text(b.title),
            subtitle: Text('${formatDayHeader(b.startAt)}, '
                '${formatInterval(TimeInterval(b.startAt, b.endAt))}'),
              trailing: Wrap(spacing: 8, children: buttons),
            );
          }),
      ]),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.runs});
  final List<PlannerRun> runs;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Histórico de decisões do planejador',
      icon: Icons.history,
      child: runs.isEmpty
          ? const EmptyHint('Nenhuma proposta gerada ainda.')
          : Column(children: [
              for (final r in runs)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  shape: const Border(),
                  leading: Icon(r.decision == 'aprovado'
                      ? Icons.check_circle_outline
                      : Icons.cancel_outlined),
                  title: Text('${r.kind == 'reorganizacao' ? 'Reorganização' : 'Planejamento'} '
                      '${r.decision}'),
                  subtitle: Text(formatDateTime(r.createdAt)),
                  children: [_RunDetails(summary: r.summary)],
                ),
            ]),
    );
  }
}

class _RunDetails extends StatelessWidget {
  const _RunDetails({required this.summary});
  final String summary;

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(summary) as Map<String, dynamic>;
    } catch (_) {
      return const EmptyHint('Registro ilegível.');
    }
    final lines = <String>[
      for (final j in (data['justificativa'] as List<dynamic>? ?? const [])) '• $j',
      for (final a in (data['acoes'] as List<dynamic>? ?? const []))
        '→ ${(a as Map<String, dynamic>)['acao']}: ${a['item']}'
            '${a['inicio'] == null ? '' : ' (${formatDateTime(DateTime.parse(a['inicio'] as String))})'}',
      for (final l in (data['registro'] as List<dynamic>? ?? const [])) '  $l',
    ];
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SelectableText(lines.join('\n'),
            style: Theme.of(context).textTheme.bodySmall),
      ),
    );
  }
}

/// Apresentação da proposta: o que será adicionado, movido, mantido e
/// removido, conflitos, justificativas e o registro do algoritmo.
class _ProposalView extends StatelessWidget {
  const _ProposalView({
    required this.draft,
    required this.onChanged,
    required this.onApprove,
    required this.onReject,
  });
  final PlanDraft draft;
  final VoidCallback onChanged;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final conflicts = draft.conflicts();
    final scheme = Theme.of(context).colorScheme;
    Widget section(ActionKind kind, String title, IconData icon) {
      final items = draft.of(kind).toList()
        ..sort((a, b) => (a.interval ?? a.previous!.interval)
            .compareTo(b.interval ?? b.previous!.interval));
      if (items.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: SectionCard(
          title: '$title (${items.length})',
          icon: icon,
          child: Column(children: [
            for (final a in items) _ActionTile(action: a, onChanged: onChanged),
          ]),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: scheme.primaryContainer.withValues(alpha: 0.4),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Expanded(
                child: Text(
                  draft.hasChanges
                      ? 'Revise a proposta. Você pode desmarcar itens ou ajustar '
                          'horários manualmente antes de aprovar.'
                      : 'Nenhuma alteração necessária: a agenda atual já atende '
                          'as tarefas selecionadas.',
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(onPressed: onReject, child: const Text('Rejeitar')),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: draft.hasChanges ? onApprove : null,
                icon: const Icon(Icons.check),
                label: const Text('Aprovar e aplicar'),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        if (conflicts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SectionCard(
              title: 'Conflitos encontrados (${conflicts.length})',
              icon: Icons.warning_amber_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final c in conflicts)
                    Text('• ${c.describe()} em ${formatDayHeader(c.overlap.start)}'),
                ],
              ),
            ),
          ),
        section(ActionKind.adicionar, 'Novos blocos', Icons.add_circle_outline),
        section(ActionKind.mover, 'Blocos que serão movidos', Icons.swap_horiz),
        section(ActionKind.remover, 'Blocos que serão removidos', Icons.remove_circle_outline),
        section(ActionKind.manter, 'Permanecem inalterados', Icons.lock_clock),
        if (draft.unplaced.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SectionCard(
              title: 'Sem espaço suficiente',
              icon: Icons.report_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final u in draft.unplaced)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Text('• ${u.title}: faltam ${formatMinutes(u.missingMinutes)}. '
                          '${u.reason}'),
                    ),
                  const SizedBox(height: 6),
                  const Text('Sugestões: ampliar a disponibilidade em '
                      'Configurações, aumentar o limite diário ou rever o prazo.'),
                ],
              ),
            ),
          ),
        if (draft.justification.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SectionCard(
              title: 'Justificativa das alterações',
              icon: Icons.info_outline,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [for (final j in draft.justification) Text('• $j')],
              ),
            ),
          ),
        SectionCard(
          title: 'Registro do algoritmo',
          icon: Icons.receipt_long_outlined,
          child: SelectableText(draft.log.join('\n'),
              style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.action, required this.onChanged});
  final ProposalAction action;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final a = action;
    final editable = a.kind == ActionKind.adicionar || a.kind == ActionKind.mover;
    final iv = a.interval;
    final when = iv == null
        ? ''
        : '${formatDayHeader(iv.start)}, ${formatInterval(iv)}';
    final from = a.previous == null || a.kind != ActionKind.mover
        ? ''
        : 'de ${formatDayHeader(a.previous!.interval.start)}, '
            '${formatInterval(a.previous!.interval)} → ';
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      leading: a.kind == ActionKind.manter
          ? AreaDot(a.area, size: 12)
          : Checkbox(
              value: a.include,
              onChanged: (v) {
                a.include = v ?? true;
                onChanged();
              },
            ),
      title: Row(children: [
        Container(width: 3, height: 18, color: areaColor(a.area)),
        const SizedBox(width: 8),
        Expanded(child: Text(a.title)),
      ]),
      subtitle: Text('$from$when${a.adjustedManually ? ' (ajustado)' : ''}'),
      trailing: editable
          ? IconButton(
              tooltip: 'Ajustar manualmente',
              icon: const Icon(Icons.edit_calendar_outlined),
              onPressed: () async {
                final changed = await _adjust(context, a);
                if (changed) onChanged();
              },
            )
          : null,
      children: [
        if (a.reasons.isEmpty)
          const Align(
              alignment: Alignment.centerLeft,
              child: EmptyHint('Sem justificativa adicional.')),
        for (final r in a.reasons)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 4),
              child: Text('Por quê: $r'),
            ),
          ),
      ],
    );
  }

  Future<bool> _adjust(BuildContext context, ProposalAction a) async {
    final iv = a.interval!;
    var date = dateOnly(iv.start);
    var time = TimeOfDay.fromDateTime(iv.start);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) => AlertDialog(
          title: const Text('Ajustar horário'),
          content: SizedBox(
            width: 380,
            child: Row(children: [
              Expanded(
                  child: DateField(
                      label: 'Data',
                      value: date,
                      onChanged: (d) => setLocal(() => date = d ?? date))),
              const SizedBox(width: 12),
              Expanded(
                  child: TimeField(
                      label: 'Início',
                      value: time,
                      onChanged: (t) => setLocal(() => time = t))),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true), child: const Text('Aplicar')),
          ],
        ),
      ),
    );
    if (ok != true) return false;
    final start = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    a.interval = TimeInterval(start, start.add(iv.duration));
    a.adjustedManually = true;
    return true;
  }
}
