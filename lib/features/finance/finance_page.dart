import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/database.dart';
import '../../data/finance_repository.dart';
import '../../shared/form_dialog.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../../shared/responsive.dart';

String? _moneyValidator(Map<String, Object?> v) =>
    parseMoney(v['amount']! as String) == null || parseMoney(v['amount']! as String)! <= 0
        ? 'Valor inválido (use, por exemplo, 1.234,56).'
        : null;

String _money(int cents) => (cents / 100).toStringAsFixed(2).replaceAll('.', ',');

Future<void> openTransactionDialog(BuildContext context, WidgetRef ref, {FinTransaction? t}) async {
  final v = await showFormDialog(context,
      title: t == null ? 'Novo lançamento' : 'Editar lançamento',
      fields: [
        RowSpec([
          ChoiceSpec<String>('kind', 'Tipo',
              options: const {'despesa': 'Despesa', 'receita': 'Receita'}, initial: t?.kind ?? 'despesa'),
          TextSpec('amount', 'Valor (R\$)', initial: t == null ? '' : _money(t.amountCents), required: true),
        ]),
        TextSpec('description', 'Descrição', initial: t?.description ?? '', required: true),
        ChoiceSpec<String>('category', 'Categoria',
            options: {for (final c in {...financeCategories, if (t != null) t.category}) c: c},
            initial: t?.category ?? 'Outros'),
        RowSpec([
          DateSpec('date', 'Data', initial: t?.date ?? dateOnly(DateTime.now()), required: true),
          DateSpec('due', 'Vencimento (opcional)', initial: t?.dueDate),
        ]),
        BoolSpec('paid', 'Pago / recebido', initial: t?.paid ?? true),
      ],
      validate: _moneyValidator,
      onDelete: t == null
          ? null
          : () => runAction(context, () => ref.read(financeRepositoryProvider).deleteTransaction(t.id)));
  if (v == null || !context.mounted) return;
  await runAction(
      context,
      () => ref.read(financeRepositoryProvider).saveTransaction(
            id: t?.id,
            kind: v['kind']! as String,
            description: v['description']! as String,
            amountCents: parseMoney(v['amount']! as String)!,
            category: v['category']! as String,
            date: v['date']! as DateTime,
            dueDate: v['due'] as DateTime?,
            paid: v['paid']! as bool,
            recurringId: t?.recurringId,
          ));
}

class FinancePage extends ConsumerStatefulWidget {
  const FinancePage({super.key});

  @override
  ConsumerState<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends ConsumerState<FinancePage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    if (!settings.financeEnabled) {
      return const Center(
          child: EmptyHint('O módulo Finanças está desativado. Ative em Configurações → Módulos.'));
    }
    final all = ref.watch(finTransactionsProvider).valueOrNull ?? const <FinTransaction>[];
    final recurring = ref.watch(finRecurringProvider).valueOrNull ?? const <FinRecurring>[];
    final goals = ref.watch(finGoalsProvider).valueOrNull ?? const <FinGoal>[];
    final repo = ref.read(financeRepositoryProvider);
    final list = all.where((t) => t.date.year == _month.year && t.date.month == _month.month).toList();
    final income = list.where((t) => t.kind == 'receita').fold<int>(0, (s, t) => s + t.amountCents);
    final expense = list.where((t) => t.kind == 'despesa').fold<int>(0, (s, t) => s + t.amountCents);
    final pending = list.where((t) => !t.paid && t.kind == 'despesa').toList();
    final byCat = <String, int>{};
    for (final t in list.where((t) => t.kind == 'despesa')) {
      byCat[t.category] = (byCat[t.category] ?? 0) + t.amountCents;
    }
    final cats = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final prev = DateTime(_month.year, _month.month - 1);
    final prevList = all.where((t) => t.date.year == prev.year && t.date.month == prev.month);
    final prevExpense = prevList.where((t) => t.kind == 'despesa').fold<int>(0, (s, t) => s + t.amountCents);
    final gold = areaColor(LifeArea.financas);

    return Scaffold(
      body: ListView(padding: const EdgeInsets.only(bottom: 48), children: [
        PageHeader(title: 'Finanças', subtitle: 'Dados guardados só neste computador', actions: [
          IconButton(
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              icon: const Icon(Icons.chevron_left)),
          Text(formatMonthYear(_month), style: const TextStyle(fontWeight: FontWeight.w600)),
          IconButton(
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
              icon: const Icon(Icons.chevron_right)),
          OutlinedButton.icon(
            onPressed: () => runAction(context, () async {
              final n = await repo.generateMonth(_month.year, _month.month);
              if (context.mounted) showInfo(context, '$n lançamento(s) recorrente(s) gerado(s).');
            }),
            icon: const Icon(Icons.autorenew),
            label: const Text('Gerar contas do mês'),
          ),
          FilledButton.icon(
              onPressed: () => openTransactionDialog(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Lançamento')),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(children: [
            Wrap(spacing: 16, runSpacing: 16, children: [
              _stat(context, 'Receitas', formatMoney(income), Colors.green.shade700),
              _stat(context, 'Despesas', formatMoney(expense), Theme.of(context).colorScheme.error),
              _stat(context, 'Saldo do mês', formatMoney(income - expense), null),
              _stat(context, 'Despesas × mês anterior',
                  prevExpense == 0 ? '—' : '${((expense - prevExpense) / prevExpense * 100).toStringAsFixed(0)}%', null),
            ]),
            const SizedBox(height: 16),
            LayoutBuilder(builder: (context, c) {
              final left = Column(children: [
                SectionCard(
                  title: 'Lançamentos do mês (${list.length})',
                  icon: Icons.receipt_long,
                  child: list.isEmpty
                      ? const EmptyHint('Nenhum lançamento neste mês.')
                      : Column(children: [
                          for (final t in list)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              onTap: () => openTransactionDialog(context, ref, t: t),
                              leading: Checkbox(
                                value: t.paid,
                                onChanged: (v) => repo.setPaid(t.id, v ?? false),
                              ),
                              title: Text(t.description),
                              subtitle: Text([
                                t.category,
                                formatDate(t.date),
                                if (t.dueDate != null && !t.paid) 'vence ${formatDate(t.dueDate!)}',
                                if (t.recurringId != null) 'recorrente',
                              ].join(' · ')),
                              trailing: Text(
                                '${t.kind == 'receita' ? '+' : '−'} ${formatMoney(t.amountCents)}',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: t.kind == 'receita' ? Colors.green.shade700 : null),
                              ),
                            ),
                        ]),
                ),
              ]);
              final right = Column(children: [
                SectionCard(
                  title: 'A pagar neste mês',
                  icon: Icons.event_note,
                  child: pending.isEmpty
                      ? const EmptyHint('Nada pendente.')
                      : Column(children: [
                          for (final t in pending)
                            Text('• ${t.description} — ${formatMoney(t.amountCents)}'
                                '${t.dueDate == null ? '' : ' (vence ${formatDateShort(t.dueDate!)})'}'),
                        ]),
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Despesas por categoria',
                  icon: Icons.pie_chart_outline,
                  child: cats.isEmpty
                      ? const EmptyHint('Sem despesas.')
                      : Column(children: [
                          for (final e in cats)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(children: [
                                SizedBox(width: 130, child: Text(e.key, overflow: TextOverflow.ellipsis)),
                                Expanded(
                                  child: LinearProgressIndicator(
                                      value: e.value / expense, minHeight: 8, color: gold,
                                      borderRadius: BorderRadius.circular(4)),
                                ),
                                SizedBox(width: 110, child: Text(formatMoney(e.value), textAlign: TextAlign.end)),
                              ]),
                            ),
                        ]),
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Contas recorrentes',
                  icon: Icons.autorenew,
                  trailing: TextButton.icon(
                      onPressed: () => _recurringDialog(context), icon: const Icon(Icons.add), label: const Text('Nova')),
                  child: recurring.isEmpty
                      ? const EmptyHint('Nenhuma conta recorrente.')
                      : Column(children: [
                          for (final r in recurring)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              onTap: () => _recurringDialog(context, r: r),
                              title: Text(r.description),
                              subtitle: Text('${r.kind == 'receita' ? 'Receita' : 'Despesa'} · todo dia ${r.dayOfMonth}'
                                  '${r.active ? '' : ' · inativa'}'),
                              trailing: Text(formatMoney(r.amountCents)),
                            ),
                        ]),
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Metas de economia',
                  icon: Icons.savings_outlined,
                  trailing: TextButton.icon(
                      onPressed: () => _goalDialog(context), icon: const Icon(Icons.add), label: const Text('Nova')),
                  child: goals.isEmpty
                      ? const EmptyHint('Nenhuma meta.')
                      : Column(children: [
                          for (final g in goals)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Expanded(child: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                                  TextButton(onPressed: () => _depositDialog(context, g), child: const Text('Guardar')),
                                  IconButton(
                                      tooltip: 'Excluir meta',
                                      icon: const Icon(Icons.close, size: 16),
                                      onPressed: () => runAction(context, () => repo.deleteGoal(g.id))),
                                ]),
                                LinearProgressIndicator(
                                    value: (g.savedCents / g.targetCents).clamp(0.0, 1.0),
                                    minHeight: 8,
                                    color: gold,
                                    borderRadius: BorderRadius.circular(4)),
                                Text('${formatMoney(g.savedCents)} de ${formatMoney(g.targetCents)}'
                                    '${g.deadline == null ? '' : ' · até ${formatDate(g.deadline!)}'}'),
                              ]),
                            ),
                        ]),
                ),
              ]);
              if (c.maxWidth < 1000) return Column(children: [left, const SizedBox(height: 16), right]);
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: left),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: right),
              ]);
            }),
          ]),
        ),
      ]),
    );
  }

  Widget _stat(BuildContext context, String label, String value, Color? color) => SizedBox(
        width: cw(context, 230, 150),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: color)),
            ]),
          ),
        ),
      );

  Future<void> _recurringDialog(BuildContext context, {FinRecurring? r}) async {
    final v = await showFormDialog(context,
        title: r == null ? 'Nova conta recorrente' : 'Editar conta recorrente',
        fields: [
          RowSpec([
            ChoiceSpec<String>('kind', 'Tipo',
                options: const {'despesa': 'Despesa', 'receita': 'Receita'}, initial: r?.kind ?? 'despesa'),
            TextSpec('amount', 'Valor (R\$)', initial: r == null ? '' : _money(r.amountCents), required: true),
          ]),
          TextSpec('description', 'Descrição', initial: r?.description ?? '', required: true),
          RowSpec([
            ChoiceSpec<String>('category', 'Categoria',
                options: {for (final c in {...financeCategories, if (r != null) r.category}) c: c},
                initial: r?.category ?? 'Contas'),
            ChoiceSpec<int>('day', 'Dia do vencimento',
                options: {for (var i = 1; i <= 31; i++) i: '$i'}, initial: r?.dayOfMonth ?? 10),
          ]),
          BoolSpec('active', 'Ativa', initial: r?.active ?? true),
        ],
        validate: _moneyValidator,
        onDelete: r == null
            ? null
            : () => runAction(context, () => ref.read(financeRepositoryProvider).deleteRecurring(r.id)));
    if (v == null || !context.mounted) return;
    await runAction(
        context,
        () => ref.read(financeRepositoryProvider).saveRecurring(
              id: r?.id,
              kind: v['kind']! as String,
              description: v['description']! as String,
              amountCents: parseMoney(v['amount']! as String)!,
              category: v['category']! as String,
              dayOfMonth: v['day']! as int,
              active: v['active']! as bool,
            ));
  }

  Future<void> _goalDialog(BuildContext context) async {
    final v = await showFormDialog(context, title: 'Nova meta de economia', fields: [
      const TextSpec('name', 'Nome', required: true, hint: 'Ex.: Reserva de emergência'),
      const RowSpec([
        TextSpec('amount', 'Valor da meta (R\$)', required: true),
        DateSpec('deadline', 'Prazo (opcional)'),
      ]),
    ], validate: _moneyValidator);
    if (v == null || !context.mounted) return;
    await runAction(
        context,
        () => ref.read(financeRepositoryProvider).saveGoal(
              name: v['name']! as String,
              targetCents: parseMoney(v['amount']! as String)!,
              deadline: v['deadline'] as DateTime?,
            ));
  }

  Future<void> _depositDialog(BuildContext context, FinGoal g) async {
    final v = await showFormDialog(context, title: 'Guardar para "${g.name}"', okLabel: 'Guardar', fields: [
      const TextSpec('amount', 'Valor (R\$)', required: true),
      const NoteSpec('Para retirar, use um valor negativo (ex.: -50,00).'),
    ], validate: (v) {
      final raw = (v['amount']! as String).trim();
      final cents = parseMoney(raw.replaceFirst('-', ''));
      return cents == null || cents == 0 ? 'Valor inválido.' : null;
    });
    if (v == null || !context.mounted) return;
    final raw = (v['amount']! as String).trim();
    final cents = parseMoney(raw.replaceFirst('-', ''))! * (raw.startsWith('-') ? -1 : 1);
    await runAction(context, () => ref.read(financeRepositoryProvider).addToGoal(g.id, cents));
  }
}
