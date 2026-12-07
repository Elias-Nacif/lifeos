import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/database.dart';
import '../../data/event_repository.dart';
import '../../data/invite_repository.dart';
import '../../shared/form_dialog.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../agenda/event_editor.dart';
import '../../shared/responsive.dart';

/// Vida pessoal: eventos e o modo Convite.
class PersonalPage extends StatelessWidget {
  const PersonalPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: Scaffold(
        body: Column(children: [
          PageHeader(title: 'Vida pessoal', subtitle: 'Eventos e convites'),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: 'Convites'),
              Tab(text: 'Eventos'),
            ]),
          ),
          Expanded(child: TabBarView(children: [InvitesTab(), _EventsTab()])),
        ]),
      ),
    );
  }
}

Future<void> openInviteDialog(BuildContext context, WidgetRef ref, {Invite? invite}) async {
  final d = invite == null ? null : InviteDraft.fromRow(invite);
  final now = DateTime.now();
  final start = d?.start ?? DateTime(now.year, now.month, now.day + 7, 19);
  final v = await showFormDialog(context,
      title: invite == null ? 'Novo convite' : 'Editar convite',
      width: 600,
      fields: [
        TextSpec('title', 'Evento', initial: d?.title ?? '', required: true, hint: 'Ex.: Aniversário do Pedro'),
        RowSpec([
          DateSpec('date', 'Data do evento', initial: dateOnly(start), required: true),
          TimeSpec('start', 'Início', initial: TimeOfDay.fromDateTime(start)),
          TimeSpec('end', 'Fim',
              initial: TimeOfDay.fromDateTime(d?.end ?? start.add(const Duration(hours: 2)))),
        ]),
        ChoiceSpec<LifeArea>('area', 'Área',
            options: {for (final a in LifeArea.values) a: a.label}, initial: d?.area ?? LifeArea.pessoal),
        TextSpec('location', 'Local', initial: d?.location ?? ''),
        TextSpec('participants', 'Participantes', initial: d?.participants ?? ''),
        TextSpec('description', 'Descrição', initial: d?.description ?? '', lines: 2),
        TextSpec('notes', 'Observações', initial: d?.notes ?? ''),
        const NoteSpec('O convite não é um compromisso confirmado: aparece na agenda como '
            '"a confirmar" e você recebe um lembrete no dia seguinte, às 09:00, '
            'repetido diariamente até decidir.'),
      ],
      onDelete: invite == null
          ? null
          : () => runAction(context, () => ref.read(inviteRepositoryProvider).delete(invite.id)));
  if (v == null || !context.mounted) return;
  final date = v['date']! as DateTime;
  var s = atTime(date, v['start']! as TimeOfDay);
  var e = atTime(date, v['end']! as TimeOfDay);
  if (!e.isAfter(s)) e = e.add(const Duration(days: 1));
  await runAction(
      context,
      () => ref.read(inviteRepositoryProvider).save(
            InviteDraft(
              title: v['title']! as String,
              start: s,
              end: e,
              area: v['area']! as LifeArea,
              location: v['location']! as String,
              participants: v['participants']! as String,
              description: v['description']! as String,
              notes: v['notes']! as String,
            ),
            id: invite?.id,
          ),
      success: 'Convite salvo.');
}

class InvitesTab extends ConsumerWidget {
  const InvitesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invites = ref.watch(invitesProvider).valueOrNull ?? const <Invite>[];
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    final open = invites.where((i) => inviteStatusOf(i).isOpen).toList();
    final confirmed = invites.where((i) => inviteStatusOf(i) == InviteStatus.confirmado).toList();
    final closed = invites
        .where((i) => inviteStatusOf(i) == InviteStatus.recusado || inviteStatusOf(i) == InviteStatus.cancelado)
        .toList();
    return ListView(padding: const EdgeInsets.all(24), children: [
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
            onPressed: () => openInviteDialog(context, ref),
            icon: const Icon(Icons.mail_outline),
            label: const Text('Adicionar convite')),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Aguardando confirmação (${open.length})',
        icon: Icons.hourglass_top,
        child: open.isEmpty
            ? const EmptyHint('Nenhum convite pendente.')
            : Column(children: [for (final i in open) _InviteTile(invite: i, now: now)]),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Confirmados (${confirmed.length})',
        icon: Icons.event_available,
        child: confirmed.isEmpty
            ? const EmptyHint('Nenhum.')
            : Column(children: [for (final i in confirmed) _InviteTile(invite: i, now: now)]),
      ),
      if (closed.isNotEmpty) ...[
        const SizedBox(height: 16),
        SectionCard(
          title: 'Recusados e cancelados (${closed.length})',
          icon: Icons.event_busy,
          child: Column(children: [for (final i in closed) _InviteTile(invite: i, now: now)]),
        ),
      ],
    ]);
  }
}

class _InviteTile extends ConsumerWidget {
  const _InviteTile({required this.invite, required this.now});
  final Invite invite;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = inviteStatusOf(invite);
    final repo = ref.read(inviteRepositoryProvider);
    final day = DateRange.day(invite.startAt);
    final entries = ref.watch(calendarEntriesProvider(day)).valueOrNull ?? const <CalendarEntry>[];
    final iv = TimeInterval(invite.startAt, invite.endAt);
    final conflicts = entries
        .where((e) => e.blocksTime && e.sourceId != invite.id && e.interval.overlaps(iv))
        .toList();
    final next = InviteRules.nextReminder(
      status: status,
      receivedAt: invite.receivedAt,
      eventStart: invite.startAt,
      remindersSent: invite.remindersSent,
      lastReminderAt: invite.lastReminderAt,
    );
    Future<void> set(InviteStatus s) =>
        runAction(context, () => repo.setStatus(invite.id, s), success: 'Convite: ${s.label.toLowerCase()}.');

    final compact = isCompact(context);
    final info = InkWell(
            onTap: () => openInviteDialog(context, ref, invite: invite),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(invite.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text([
                formatRelativeDateTime(invite.startAt, now),
                if (invite.location.isNotEmpty) invite.location,
                status.label,
                if (status.isOpen && next != null) 'próximo lembrete ${formatRelativeDateTime(next, now)}',
              ].join(' · ')),
              if (conflicts.isNotEmpty && status != InviteStatus.recusado && status != InviteStatus.cancelado)
                Text('⚠ Possível conflito com: ${conflicts.map((c) => c.title).join(', ')}',
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ]),
          );
    final buttons = Wrap(spacing: 6, runSpacing: 4, children: [
      if (status.isOpen) ...[
        FilledButton.tonal(onPressed: () => set(InviteStatus.confirmado), child: const Text('Confirmar')),
        OutlinedButton(onPressed: () => set(InviteStatus.recusado), child: const Text('Recusar')),
        if (status == InviteStatus.recebido)
          TextButton(onPressed: () => set(InviteStatus.pendente), child: const Text('Manter pendente')),
      ],
      if (status == InviteStatus.confirmado)
        OutlinedButton(onPressed: () => set(InviteStatus.cancelado), child: const Text('Cancelar')),
      if (status == InviteStatus.recusado)
        TextButton(onPressed: () => set(InviteStatus.pendente), child: const Text('Reconsiderar')),
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: compact
          // Celular: informações em cima, botões embaixo (largura total).
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 4, height: 48, color: areaColor(LifeArea.fromName(invite.area))),
                const SizedBox(width: 10),
                Expanded(child: info),
              ]),
              const SizedBox(height: 6),
              Padding(padding: const EdgeInsets.only(left: 14), child: buttons),
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 4, height: 48, color: areaColor(LifeArea.fromName(invite.area))),
        const SizedBox(width: 10),
        Expanded(child: info),
        buttons,
      ]),
    );
  }
}

class _EventsTab extends ConsumerWidget {
  const _EventsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final range = DateRange(dateOnly(now), addDays(dateOnly(now), 60));
    final entries = (ref.watch(calendarEntriesProvider(range)).valueOrNull ?? const <CalendarEntry>[])
        .where((e) => e.area == LifeArea.pessoal && e.status != EventStatus.cancelado)
        .toList();
    return ListView(padding: const EdgeInsets.all(24), children: [
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: () {
            final s = DateTime(now.year, now.month, now.day + 1, 19);
            openEventEditor(context, ref,
                template: EventDraft(
                    title: '', area: LifeArea.pessoal, start: s, end: s.add(const Duration(hours: 2))));
          },
          icon: const Icon(Icons.add),
          label: const Text('Novo evento pessoal'),
        ),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Próximos 60 dias',
        icon: Icons.celebration_outlined,
        child: entries.isEmpty
            ? const EmptyHint('Nenhum evento pessoal.')
            : Column(children: [
                for (final e in entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => openEventEditor(context, ref, entry: e),
                    title: Text(e.title),
                    subtitle: Text([
                      formatDayHeader(e.interval.start),
                      e.allDay ? 'dia inteiro' : formatInterval(e.interval),
                      if (e.location.isNotEmpty) e.location,
                      if (e.isTentative) 'a confirmar',
                    ].join(' · ')),
                  ),
              ]),
      ),
    ]);
  }
}
