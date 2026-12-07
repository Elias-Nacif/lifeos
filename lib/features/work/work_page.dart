import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../data/database.dart';
import '../../data/work_repository.dart';
import '../../shared/form_dialog.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../../shared/responsive.dart';

class WorkPage extends ConsumerWidget {
  const WorkPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        body: Column(children: [
          PageHeader(title: 'Trabalho e estágio', subtitle: formatLongDate(now)),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: 'Ponto'),
              Tab(text: 'Estatísticas'),
              Tab(text: 'Contratos'),
              Tab(text: 'Exceções'),
            ]),
          ),
          const Expanded(
            child: TabBarView(children: [_PunchTab(), _StatsTab(), _ContractsTab(), _ExceptionsTab()]),
          ),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------- ponto

/// Registra a batida e confirma ao usuário (usado também no painel).
Future<void> registerPunch(BuildContext context, WidgetRef ref, PunchType type) async {
  await runAction(context, () async {
    await ref.read(workRepositoryProvider).punch(type);
  }, success: '${type.label} registrada às ${formatTime(DateTime.now())}.');
}

class _PunchTab extends ConsumerWidget {
  const _PunchTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    final today = DateRange.day(now);
    final punchesRows = ref.watch(punchesProvider(today)).valueOrNull ?? const <PunchRow>[];
    final contracts = ref.watch(contractsProvider).valueOrNull ?? const <WorkContractRow>[];
    final exceptions = ref.watch(workExceptionsProvider).valueOrNull ?? const <WorkExceptionRow>[];
    final revisions = ref.watch(punchRevisionsProvider).valueOrNull ?? const <PunchRevision>[];
    final punches = punchesRows.map(toCorePunch).toList();
    final core = contracts.map(toCoreContract).toList();
    final active = WorkLedger.contractOn(core, now);
    final activeRow = active == null ? null : contracts.firstWhere((c) => c.id == active.id);
    final exToday = exceptions.where((e) => isSameDay(e.date, now)).map(toCoreException).firstOrNull;
    final expected = WorkLedger.expectedOn(core, now, exToday);
    final day = TimeClock.computeDay(now, punches, now: now);
    final next = TimeClock.nextExpected(punches);
    final scheme = Theme.of(context).colorScheme;
    final revByPunch = <String, List<PunchRevision>>{};
    for (final r in revisions) {
      revByPunch.putIfAbsent(r.punchId, () => []).add(r);
    }

    return ListView(padding: const EdgeInsets.all(24), children: [
      LayoutBuilder(builder: (context, c) {
        final left = Column(children: [
          SectionCard(
            title: 'Ponto de hoje',
            icon: Icons.schedule,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Builder(builder: (context) {
                final compact = isCompact(context);
                final clock = Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(formatTime(now),
                          style: TextStyle(
                              fontSize: compact ? 44 : 56, fontWeight: FontWeight.w800, height: 1)),
                      const SizedBox(width: 8),
                      const Text('agora'),
                    ]);
                final info = Text(
                  activeRow == null
                      ? 'Nenhum contrato vigente — cadastre em "Contratos".'
                      : 'Contrato vigente: ${activeRow.name} · '
                          '${formatMinutes(activeRow.weeklyMinutes)}/semana\n'
                          'Previsto hoje: ${expected == 0 ? 'sem expediente' : formatMinutes(expected)}'
                          '${exToday == null ? '' : ' (${exToday.kind.label})'}',
                  textAlign: compact ? TextAlign.start : TextAlign.end,
                  style: compact
                      ? TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)
                      : null,
                );
                // Celular: relógio em cima e informação do contrato embaixo.
                if (compact) {
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    clock,
                    const SizedBox(height: 8),
                    info,
                  ]);
                }
                return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  clock,
                  const Spacer(),
                  Flexible(child: info),
                ]);
              }),
              const SizedBox(height: 16),
              // Celular: um botão por linha, com altura livre para o texto.
              if (isCompact(context))
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final t in PunchType.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _PunchButton(
                        type: t,
                        isNext: t == next,
                        lastAt: punches.where((p) => p.type == t).map((p) => p.at).lastOrNull,
                        onTap: () => registerPunch(context, ref, t),
                      ),
                    ),
                ])
              else
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 4,
                children: [
                  for (final t in PunchType.values)
                    _PunchButton(
                      type: t,
                      isNext: t == next,
                      lastAt: punches.where((p) => p.type == t).map((p) => p.at).lastOrNull,
                      onTap: () => registerPunch(context, ref, t),
                    ),
                ],
              ),
            ]),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Registros de hoje',
            icon: Icons.list_alt,
            trailing: TextButton.icon(
              onPressed: () => _manualDialog(context, ref, now),
              icon: const Icon(Icons.add),
              label: const Text('Incluir batida esquecida'),
            ),
            child: punchesRows.isEmpty
                ? const EmptyHint('Nenhuma batida hoje.')
                : Column(children: [
                    for (final p in punchesRows)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Text(formatTime(p.at),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        title: Text(toCorePunch(p).type.label),
                        subtitle: revByPunch[p.id] == null
                            ? null
                            : Text(revByPunch[p.id]!.map(_revisionText).join('\n'),
                                style: TextStyle(color: Colors.orange.shade900, fontSize: 12)),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                              tooltip: 'Corrigir',
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => _correctDialog(context, ref, p)),
                          IconButton(
                              tooltip: 'Excluir',
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () => _deleteDialog(context, ref, p)),
                        ]),
                      ),
                  ]),
          ),
        ]);
        final right = SectionCard(
          title: 'Resumo de hoje',
          icon: Icons.insights,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _kv('Trabalhado', formatMinutes(day.workedMinutes)),
            if (expected > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: LinearProgressIndicator(
                  value: (day.workedMinutes / expected).clamp(0.0, 1.0),
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            _kv('Previsto', formatMinutes(expected)),
            _kv('Intervalo', day.breakMinutes == 0 ? '—' : formatMinutes(day.breakMinutes)),
            _kv('Saldo do dia', formatMinutes(day.workedMinutes - expected)),
            if (day.openSince != null)
              Text('⏱ Expediente em andamento desde ${formatTime(day.openSince!)}',
                  style: TextStyle(color: scheme.primary)),
            for (final i in day.issues.where((i) => !i.contains('sem registro de saída')))
              Text('⚠ $i', style: TextStyle(color: scheme.error)),
          ]),
        );
        if (c.maxWidth < 1000) return Column(children: [left, const SizedBox(height: 16), right]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: left),
          const SizedBox(width: 16),
          Expanded(flex: 2, child: right),
        ]);
      }),
    ]);
  }

  static String _revisionText(PunchRevision r) {
    final old = r.oldAt == null ? '—' : formatTime(r.oldAt!);
    final neu = r.newAt == null ? 'excluída' : formatTime(r.newAt!);
    return 'Histórico: $old → $neu em ${formatDateTime(r.changedAt)} · ${r.reason}';
  }

  Future<void> _correctDialog(BuildContext context, WidgetRef ref, PunchRow p) async {
    final v = await showFormDialog(context, title: 'Corrigir batida', fields: [
      ChoiceSpec<PunchType>('type', 'Tipo',
          options: {for (final t in PunchType.values) t: t.label}, initial: toCorePunch(p).type),
      RowSpec([
        DateSpec('date', 'Data', initial: dateOnly(p.at), required: true),
        TimeSpec('time', 'Horário correto', initial: TimeOfDay.fromDateTime(p.at)),
      ]),
      const TextSpec('reason', 'Motivo', required: true, hint: 'Ex.: esqueci de bater na hora'),
      NoteSpec('Registrado originalmente às ${formatTime(p.at)}. O valor original fica no histórico.'),
    ]);
    if (v == null || !context.mounted) return;
    await runAction(
        context,
        () => ref.read(workRepositoryProvider).correctPunch(p.id,
            newAt: atTime(v['date']! as DateTime, v['time']! as TimeOfDay),
            newType: v['type']! as PunchType,
            reason: v['reason']! as String),
        success: 'Batida corrigida.');
  }

  Future<void> _deleteDialog(BuildContext context, WidgetRef ref, PunchRow p) async {
    final v = await showFormDialog(context, title: 'Excluir batida', okLabel: 'Excluir', fields: [
      NoteSpec('${toCorePunch(p).type.label} às ${formatTime(p.at)}. A exclusão fica registrada no histórico.'),
      const TextSpec('reason', 'Motivo', required: true),
    ]);
    if (v == null || !context.mounted) return;
    await runAction(context, () => ref.read(workRepositoryProvider).deletePunch(p.id, v['reason']! as String));
  }

  Future<void> _manualDialog(BuildContext context, WidgetRef ref, DateTime now) async {
    final v = await showFormDialog(context, title: 'Incluir batida esquecida', fields: [
      ChoiceSpec<PunchType>('type', 'Tipo',
          options: {for (final t in PunchType.values) t: t.label}, initial: PunchType.entrada),
      RowSpec([
        DateSpec('date', 'Data', initial: dateOnly(now), required: true),
        TimeSpec('time', 'Horário', initial: TimeOfDay.fromDateTime(now)),
      ]),
      const TextSpec('reason', 'Motivo', required: true),
    ]);
    if (v == null || !context.mounted) return;
    await runAction(
        context,
        () => ref.read(workRepositoryProvider).addManualPunch(v['type']! as PunchType,
            atTime(v['date']! as DateTime, v['time']! as TimeOfDay), v['reason']! as String),
        success: 'Batida incluída.');
  }
}

class _PunchButton extends StatelessWidget {
  const _PunchButton({required this.type, required this.isNext, required this.lastAt, required this.onTap});
  final PunchType type;
  final bool isNext;
  final DateTime? lastAt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final done = lastAt != null;
    final bg = isNext ? scheme.primary : (done ? Colors.green.withValues(alpha: 0.08) : null);
    final fg = isNext ? scheme.onPrimary : null;
    return Material(
      color: bg ?? scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: isNext ? scheme.primary : scheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
            Text(type.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: fg)),
            Text(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              isNext
                  ? 'Próxima batida — toque para registrar'
                  : (done ? '✓ registrada às ${formatTime(lastAt!)}' : 'Toque para registrar'),
              style: TextStyle(fontSize: 12.5, color: fg ?? (done ? Colors.green.shade800 : scheme.onSurfaceVariant)),
            ),
          ]),
        ),
      ),
    );
  }
}

Widget _kv(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(k)),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
      ]),
    );

// ------------------------------------------------------------- estatísticas

class _StatsTab extends ConsumerStatefulWidget {
  const _StatsTab();

  @override
  ConsumerState<_StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends ConsumerState<_StatsTab> {
  bool _month = false;
  int _offset = 0;
  String? _contractId;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    late DateTime from, to;
    if (_month) {
      from = DateTime(now.year, now.month + _offset);
      to = DateTime(from.year, from.month + 1, 0);
    } else {
      from = addDays(startOfWeek(now, firstWeekday: settings.firstWeekday), 7 * _offset);
      to = addDays(from, 6);
    }
    final contracts = ref.watch(contractsProvider).valueOrNull ?? const <WorkContractRow>[];
    final punches = ref.watch(punchesProvider(DateRange(from, addDays(to, 1)))).valueOrNull ??
        const <PunchRow>[];
    final exceptions = ref.watch(workExceptionsProvider).valueOrNull ?? const <WorkExceptionRow>[];
    final summary = WorkLedger.summarize(
      contracts: contracts.map(toCoreContract).toList(),
      punches: punches.map(toCorePunch).toList(),
      exceptions: exceptions.map(toCoreException).toList(),
      from: from,
      to: to,
      now: now,
    );
    final days = summary.days
        .where((d) => _contractId == null || d.contractId == _contractId)
        .where((d) => d.expected > 0 || d.work.workedMinutes > 0 || d.exception != null)
        .toList();
    final worked = days.fold<int>(0, (s, d) => s + d.work.workedMinutes);
    final expected = days.fold<int>(0, (s, d) => s + d.expected);
    final over = days.fold<int>(0, (s, d) => s + (d.balance > 0 ? d.balance : 0));
    final missing = days.fold<int>(0, (s, d) => s + (d.balance < 0 ? -d.balance : 0));
    final workedDays = days.where((d) => d.work.workedMinutes > 0).toList();
    LocalTime? avg(Iterable<DateTime> ts) {
      final l = ts.toList();
      if (l.isEmpty) return null;
      return LocalTime.fromMinutes(
          (l.fold<int>(0, (s, t) => s + LocalTime.of(t).minutesOfDay) / l.length).round());
    }

    final avgIn = avg(workedDays.where((d) => d.work.firstIn != null).map((d) => d.work.firstIn!));
    final avgOut = avg(workedDays.where((d) => d.work.lastOut != null).map((d) => d.work.lastOut!));

    return ListView(padding: const EdgeInsets.all(24), children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Semana')),
            ButtonSegment(value: true, label: Text('Mês')),
          ],
          selected: {_month},
          onSelectionChanged: (s) => setState(() {
            _month = s.first;
            _offset = 0;
          }),
        ),
        IconButton(onPressed: () => setState(() => _offset--), icon: const Icon(Icons.chevron_left)),
        Text(_month ? formatMonthYear(from) : '${formatDate(from)} – ${formatDate(to)}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        IconButton(onPressed: () => setState(() => _offset++), icon: const Icon(Icons.chevron_right)),
        SizedBox(
          width: 260,
          child: DropdownButtonFormField<String?>(
            initialValue: _contractId,
            decoration: const InputDecoration(labelText: 'Contrato'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Todos os contratos')),
              for (final c in contracts) DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
            ],
            onChanged: (v) => setState(() => _contractId = v),
          ),
        ),
      ]),
      const SizedBox(height: 16),
      Wrap(spacing: 16, runSpacing: 16, children: [
        _stat(context, 'Realizado', formatMinutes(worked)),
        _stat(context, 'Previsto', formatMinutes(expected)),
        _stat(context, 'Saldo', formatMinutes(worked - expected)),
        _stat(context, 'Horas extras', formatMinutes(over)),
        _stat(context, 'Horas faltantes', formatMinutes(missing)),
        _stat(context, 'Média diária',
            workedDays.isEmpty ? '—' : formatMinutes((worked / workedDays.length).round())),
        _stat(context, 'Média de entrada', avgIn?.format() ?? '—'),
        _stat(context, 'Média de saída', avgOut?.format() ?? '—'),
      ]),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Dia a dia',
        icon: Icons.table_rows_outlined,
        child: days.isEmpty
            ? const EmptyHint('Sem expediente previsto ou realizado no período.')
            : hScroll(context, SizedBox(
                width: isCompact(context) ? 640 : null,
                child: Table(
                columnWidths: const {0: FlexColumnWidth(2)},
                children: [
                  TableRow(children: [
                    for (final h in ['Dia', 'Entrada', 'Saída', 'Intervalo', 'Previsto', 'Realizado', 'Saldo'])
                      Padding(
                        padding: const EdgeInsets.all(6),
                        child: Text(h, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                  ]),
                  for (final d in days)
                    TableRow(children: [
                      _cell('${formatDayHeader(d.date)}${d.exception == null ? '' : ' · ${d.exception!.kind.label}'}'),
                      _cell(d.work.firstIn == null ? '—' : formatTime(d.work.firstIn!)),
                      _cell(d.work.lastOut == null ? '—' : formatTime(d.work.lastOut!)),
                      _cell(d.work.breakMinutes == 0 ? '—' : formatMinutes(d.work.breakMinutes)),
                      _cell(formatMinutes(d.expected)),
                      _cell(formatMinutes(d.work.workedMinutes)),
                      _cell(formatMinutes(d.balance),
                          color: d.balance < 0
                              ? Theme.of(context).colorScheme.error
                              : (d.balance > 0 ? Colors.green.shade700 : null)),
                    ]),
                ],
              ),
              )),
      ),
    ]);
  }

  static Widget _cell(String t, {Color? color}) =>
      Padding(padding: const EdgeInsets.all(6), child: Text(t, style: TextStyle(color: color)));

  Widget _stat(BuildContext context, String label, String value) => SizedBox(
        width: statWidth(context, 180),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

// ------------------------------------------------------------- contratos

Future<void> openContractDialog(BuildContext context, WidgetRef ref, {WorkContractRow? c}) async {
  final d = c == null ? null : ContractDraft.fromRow(c);
  final v = await showFormDialog(context,
      title: c == null ? 'Novo contrato' : 'Editar contrato',
      width: 600,
      fields: [
        RowSpec([
          TextSpec('name', 'Nome', initial: d?.name ?? 'Estágio', required: true),
          ChoiceSpec<String>('type', 'Tipo',
              options: const {
                'Estágio': 'Estágio',
                'CLT': 'CLT',
                'PJ': 'PJ',
                'Bolsa': 'Bolsa',
                'Outro': 'Outro'
              },
              initial: d?.type ?? 'Estágio'),
        ]),
        RowSpec([
          DateSpec('start', 'Data inicial', initial: d?.startDate ?? dateOnly(DateTime.now()), required: true),
          DateSpec('end', 'Data final (opcional)', initial: d?.endDate),
        ]),
        RowSpec([
          TextSpec('weekly', 'Carga semanal (horas)',
              initial: d == null ? '30' : (d.weeklyMinutes / 60).toStringAsFixed(d.weeklyMinutes % 60 == 0 ? 0 : 1),
              number: true, required: true),
          TextSpec('break', 'Intervalo (min)', initial: '${d?.breakMinutes ?? 60}', number: true),
        ]),
        WeekdaysSpec('days', 'Dias de trabalho', initial: d?.workdays ?? {1, 2, 3, 4, 5}),
        RowSpec([
          TimeSpec('in', 'Entrada prevista', initial: toTimeOfDay(d?.start ?? const LocalTime(8))),
          TimeSpec('out', 'Saída prevista', initial: toTimeOfDay(d?.end ?? const LocalTime(15))),
        ]),
        TextSpec('rules', 'Regras de compensação', initial: d?.compensationRules ?? '', lines: 2,
            hint: 'Ex.: banco de horas compensado no mesmo mês'),
        const NoteSpec('Previsto por dia = carga semanal ÷ dias de trabalho. Ao criar um contrato '
            'novo, o vigente termina na véspera e o histórico anterior é preservado. '
            'O horário previsto bloqueia a agenda.'),
      ],
      validate: (v) => (v['days']! as Set<int>).isEmpty ? 'Escolha os dias de trabalho.' : null,
      onDelete: c == null
          ? null
          : () => runAction(context, () => ref.read(workRepositoryProvider).deleteContract(c.id)));
  if (v == null || !context.mounted) return;
  await runAction(
      context,
      () => ref.read(workRepositoryProvider).saveContract(
            ContractDraft(
              name: v['name']! as String,
              type: v['type']! as String,
              startDate: v['start']! as DateTime,
              endDate: v['end'] as DateTime?,
              weeklyMinutes: ((v['weekly']! as double) * 60).round(),
              workdays: v['days']! as Set<int>,
              start: toLocalTime(v['in']! as TimeOfDay),
              end: toLocalTime(v['out']! as TimeOfDay),
              breakMinutes: ((v['break'] as double?) ?? 0).round(),
              compensationRules: v['rules']! as String,
            ),
            id: c?.id,
          ),
      success: 'Contrato salvo.');
}

class _ContractsTab extends ConsumerWidget {
  const _ContractsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contracts = ref.watch(contractsProvider).valueOrNull ?? const <WorkContractRow>[];
    final now = DateTime.now();
    return ListView(padding: const EdgeInsets.all(24), children: [
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
            onPressed: () => openContractDialog(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('Novo contrato')),
      ),
      const SizedBox(height: 12),
      if (contracts.isEmpty) const EmptyHint('Nenhum contrato cadastrado.'),
      for (final c in contracts)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () => openContractDialog(context, ref, c: c),
            leading: Icon(toCoreContract(c).isActiveOn(now) ? Icons.work : Icons.work_history_outlined),
            title: Text('${c.name} · ${c.type}'),
            subtitle: Text([
              '${formatMinutes(c.weeklyMinutes)}/semana',
              decodeIntList(c.workdays).map((d) => weekdayShortPt[d]).join(', '),
              '${c.startTime}–${c.endTime}',
              'de ${formatDate(c.startDate)}${c.endDate == null ? ' (vigente)' : ' até ${formatDate(c.endDate!)}'}',
            ].join(' · ')),
          ),
        ),
    ]);
  }
}

// ------------------------------------------------------------- exceções

class _ExceptionsTab extends ConsumerWidget {
  const _ExceptionsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(workExceptionsProvider).valueOrNull ?? const <WorkExceptionRow>[];
    return ListView(padding: const EdgeInsets.all(24), children: [
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: () async {
            final v = await showFormDialog(context, title: 'Nova exceção', fields: [
              ChoiceSpec<WorkExceptionKind>('kind', 'Tipo',
                  options: {for (final k in WorkExceptionKind.values) k: k.label},
                  initial: WorkExceptionKind.feriado),
              RowSpec([
                DateSpec('from', 'De', initial: dateOnly(DateTime.now()), required: true),
                const DateSpec('to', 'Até (opcional)'),
              ]),
              const TextSpec('override', 'Minutos previstos (só para horário excepcional)', number: true),
              const TextSpec('notes', 'Observações'),
              const NoteSpec('Férias, feriados, folgas e atestados zeram o previsto do dia e '
                  'cancelam o expediente na agenda.'),
            ]);
            if (v == null || !context.mounted) return;
            await runAction(
                context,
                () => ref.read(workRepositoryProvider).addException(
                      v['from']! as DateTime,
                      v['kind']! as WorkExceptionKind,
                      until: v['to'] as DateTime?,
                      expectedOverride: (v['override'] as double?)?.round(),
                      notes: v['notes']! as String,
                    ),
                success: 'Exceção registrada.');
          },
          icon: const Icon(Icons.add),
          label: const Text('Nova exceção'),
        ),
      ),
      const SizedBox(height: 12),
      if (list.isEmpty) const EmptyHint('Nenhuma exceção registrada.'),
      for (final e in list)
        ListTile(
          leading: const Icon(Icons.event_busy),
          title: Text('${formatDate(e.date)} · ${toCoreException(e).kind.label}'),
          subtitle: e.notes.isEmpty && e.expectedOverride == null
              ? null
              : Text([
                  if (e.expectedOverride != null) 'previsto ${formatMinutes(e.expectedOverride!)}',
                  if (e.notes.isNotEmpty) e.notes,
                ].join(' · ')),
          trailing: IconButton(
            tooltip: 'Excluir',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => runAction(context, () => ref.read(workRepositoryProvider).deleteException(e.id)),
          ),
        ),
    ]);
  }
}
