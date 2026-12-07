import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/academic_repository.dart';
import '../../data/database.dart';
import '../../shared/form_dialog.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import 'academic_dialogs.dart';
import '../../shared/responsive.dart';

/// Período selecionado (ou o mais recente).
Term? currentTerm(WidgetRef ref) {
  final terms = ref.watch(termsProvider).valueOrNull ?? const <Term>[];
  if (terms.isEmpty) return null;
  final sel = ref.watch(selectedTermProvider);
  return terms.firstWhere((t) => t.id == sel, orElse: () => terms.first);
}

class AcademicPage extends ConsumerWidget {
  const AcademicPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final terms = ref.watch(termsProvider).valueOrNull ?? const <Term>[];
    final term = currentTerm(ref);
    final running = ref.watch(runningStudyProvider);

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        body: Column(children: [
          PageHeader(
            title: 'Faculdade',
            subtitle: term == null ? 'Cadastre o período letivo para começar' : '${term.name} · ${term.course}',
            actions: [
              if (terms.isNotEmpty)
                SizedBox(
                  width: 180,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(term?.id),
                    initialValue: term?.id,
                    decoration: const InputDecoration(labelText: 'Período'),
                    items: [for (final t in terms) DropdownMenuItem(value: t.id, child: Text(t.name))],
                    onChanged: (v) => ref.read(selectedTermProvider.notifier).state = v,
                  ),
                ),
              if (term != null)
                IconButton(
                    tooltip: 'Editar período',
                    onPressed: () => openTermDialog(context, ref, term: term),
                    icon: const Icon(Icons.edit_calendar_outlined)),
              OutlinedButton.icon(
                  onPressed: () => openTermDialog(context, ref),
                  icon: const Icon(Icons.add),
                  label: const Text('Novo período')),
              if (term != null)
                FilledButton.icon(
                    onPressed: () => openDisciplineDialog(context, ref, termId: term.id),
                    icon: const Icon(Icons.add),
                    label: const Text('Nova disciplina')),
              if (running == null)
                FilledButton.tonalIcon(
                    onPressed: () => ref.read(runningStudyProvider.notifier).state =
                        RunningStudy(DateTime.now(), null),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Iniciar estudo'))
              else
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error),
                  onPressed: () async {
                    ref.read(runningStudyProvider.notifier).state = null;
                    await openStudyDialog(context, ref,
                        disciplineId: running.disciplineId,
                        start: running.start,
                        end: DateTime.now());
                  },
                  icon: const Icon(Icons.stop),
                  label: Text('Parar estudo (desde ${formatTime(running.start)})'),
                ),
            ],
          ),
          if (term == null)
            Expanded(
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const EmptyHint('Nenhum período letivo cadastrado.'),
                  FilledButton(
                      onPressed: () => openTermDialog(context, ref),
                      child: const Text('Cadastrar período')),
                ]),
              ),
            )
          else ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: 'Disciplinas'),
                  Tab(text: 'Grade horária'),
                  Tab(text: 'Avaliações'),
                  Tab(text: 'Plano de estudos'),
                  Tab(text: 'Estudos'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(children: [
                _DisciplinesTab(term: term),
                _ScheduleTab(term: term),
                _AssessmentsTab(term: term),
                _PlansTab(term: term),
                _StudyTab(term: term),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

List<Discipline> _termDisciplines(WidgetRef ref, Term term) =>
    (ref.watch(disciplinesProvider).valueOrNull ?? const <Discipline>[])
        .where((d) => d.termId == term.id)
        .toList();

class _DisciplinesTab extends ConsumerWidget {
  const _DisciplinesTab({required this.term});
  final Term term;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discs = _termDisciplines(ref, term);
    final assessments = ref.watch(assessmentsProvider).valueOrNull ?? const <AssessmentRow>[];
    final attendance = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRow>[];
    final slots = ref.watch(classSlotsProvider).valueOrNull ?? const <ClassSlot>[];
    if (discs.isEmpty) {
      return const Center(child: EmptyHint('Nenhuma disciplina neste período. Use "Nova disciplina".'));
    }
    return ListView(padding: const EdgeInsets.all(24), children: [
      Wrap(spacing: 16, runSpacing: 16, children: [
        for (final d in discs)
          SizedBox(
            width: cw(context, 380, MediaQuery.sizeOf(context).width - 48),
            child: _DisciplineCard(
              discipline: d,
              grade: gradeSummaryOf(d, assessments),
              attendance: attendanceSummaryOf(d, attendance),
              slots: slots.where((s) => s.disciplineId == d.id).toList(),
            ),
          ),
      ]),
    ]);
  }
}

class _DisciplineCard extends StatelessWidget {
  const _DisciplineCard({
    required this.discipline,
    required this.grade,
    required this.attendance,
    required this.slots,
  });
  final Discipline discipline;
  final GradeSummary grade;
  final AttendanceSummary attendance;
  final List<ClassSlot> slots;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final d = discipline;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/faculdade/disciplina/${d.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 4, height: 36, color: areaColor(LifeArea.faculdade)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  Text([if (d.code.isNotEmpty) d.code, if (d.professor.isNotEmpty) d.professor]
                      .join(' · '), style: TextStyle(color: scheme.onSurfaceVariant)),
                ]),
              ),
              const Icon(Icons.chevron_right),
            ]),
            const SizedBox(height: 12),
            Text(slots.isEmpty
                ? 'Sem horários cadastrados'
                : slots.map((s) => '${weekdayShortPt[s.weekday]} ${s.startTime}–${s.endTime}').join(' · ')),
            const SizedBox(height: 8),
            _gradeLine(context),
            const SizedBox(height: 4),
            Text(
              'Frequência: ${(attendance.attendanceRate * 100).toStringAsFixed(0)}% · '
              'faltas ${_f(attendance.countedAbsences)} de ${_f(attendance.maxAllowedAbsences)} permitidas',
              style: TextStyle(
                color: attendance.exceeded
                    ? scheme.error
                    : (attendance.atRisk ? Colors.orange.shade800 : null),
                fontWeight: attendance.atRisk || attendance.exceeded ? FontWeight.w600 : null,
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _gradeLine(BuildContext context) {
    final g = grade;
    final scale = discipline.scaleMax;
    if (g.totalCount == 0) return const Text('Nenhuma avaliação cadastrada');
    String status;
    Color? color;
    if (g.guaranteedPass) {
      status = 'aprovação garantida';
      color = Colors.green.shade700;
    } else if (g.impossibleToPass) {
      status = 'aprovação não é mais possível';
      color = Theme.of(context).colorScheme.error;
    } else if (g.neededFractionOnRemaining != null) {
      status = 'precisa de ${(g.neededFractionOnRemaining! * 100).toStringAsFixed(0)}% no que falta';
    } else {
      status = '';
    }
    return Text(
        'Nota: ${_f(g.accumulated)} de ${_f(scale)} acumulados'
        '${status.isEmpty ? '' : ' · $status'}',
        style: TextStyle(color: color, fontWeight: color == null ? null : FontWeight.w600));
  }
}

String _f(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll('.', ',');

class _ScheduleTab extends ConsumerWidget {
  const _ScheduleTab({required this.term});
  final Term term;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discs = {for (final d in _termDisciplines(ref, term)) d.id: d};
    final slots = (ref.watch(classSlotsProvider).valueOrNull ?? const <ClassSlot>[])
        .where((s) => discs.containsKey(s.disciplineId))
        .toList();
    if (slots.isEmpty) {
      return const Center(
          child: EmptyHint('Abra uma disciplina e adicione seus horários de aula.'));
    }
    if (isCompact(context)) {
      // Celular: dias um embaixo do outro (sete colunas não cabem).
      return ListView(padding: const EdgeInsets.all(16), children: [
        for (var d = 1; d <= 7; d++)
          if (slots.any((s) => s.weekday == d)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
              child: Text(weekdayNamesPt[d]!, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            for (final s in (slots.where((s) => s.weekday == d).toList()
              ..sort((a, b) => a.startTime.compareTo(b.startTime))))
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () => openSlotDialog(context, ref, discipline: discs[s.disciplineId]!, slot: s),
                  leading: Text('${s.startTime}\n${s.endTime}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  title: Text(discs[s.disciplineId]!.name),
                  subtitle: s.room.isEmpty ? null : Text(s.room),
                ),
              ),
          ],
      ]);
    }
    return ListView(padding: const EdgeInsets.all(24), children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var d = 1; d <= 7; d++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(weekdayNamesPt[d]!, textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                for (final s in slots.where((s) => s.weekday == d))
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: () => openSlotDialog(context, ref,
                          discipline: discs[s.disciplineId]!, slot: s),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${s.startTime}–${s.endTime}',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(discs[s.disciplineId]!.name),
                          if (s.room.isNotEmpty)
                            Text(s.room, style: Theme.of(context).textTheme.bodySmall),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
      ]),
    ]);
  }
}

class _AssessmentsTab extends ConsumerWidget {
  const _AssessmentsTab({required this.term});
  final Term term;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discs = {for (final d in _termDisciplines(ref, term)) d.id: d};
    final list = (ref.watch(assessmentsProvider).valueOrNull ?? const <AssessmentRow>[])
        .where((a) => discs.containsKey(a.disciplineId))
        .toList();
    final now = DateTime.now();
    if (list.isEmpty) {
      return const Center(child: EmptyHint('Nenhuma avaliação cadastrada.'));
    }
    return ListView(padding: const EdgeInsets.fromLTRB(24, 12, 24, 48), children: [
      for (final a in list)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () => openAssessmentDialog(context, ref,
                discipline: discs[a.disciplineId]!, assessment: a),
            leading: CircleAvatar(
              backgroundColor: areaColor(LifeArea.faculdade).withValues(alpha: 0.15),
              child: Text((assessmentKinds[a.kind] ?? a.kind).substring(0, 1)),
            ),
            title: Text('${a.title} — ${discs[a.disciplineId]!.name}'),
            subtitle: Text([
              assessmentKinds[a.kind] ?? a.kind,
              if (a.dueDate != null) formatRelativeDateTime(a.dueDate!, now),
              'vale ${_f(a.maxScore)}${discs[a.disciplineId]!.gradingMethod == 'weightedAverage' ? ' · peso ${_f(a.weight)}' : ''}',
            ].join(' · ')),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(a.score == null ? 'sem nota' : '${_f(a.score!)} / ${_f(a.maxScore)}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              if (a.score == null)
                IconButton(
                  tooltip: 'Criar plano de estudos para esta avaliação',
                  icon: const Icon(Icons.menu_book_outlined),
                  onPressed: () => openStudyPlanDialog(context, ref, fromAssessment: a),
                ),
            ]),
          ),
        ),
    ]);
  }
}

class _StudyTab extends ConsumerWidget {
  const _StudyTab({required this.term});
  final Term term;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discs = {for (final d in _termDisciplines(ref, term)) d.id: d};
    final sessions = ref.watch(studySessionsProvider).valueOrNull ?? const <StudySession>[];
    final blocks = ref.watch(plannerBlocksProvider).valueOrNull ?? const <PlannerBlockRow>[];
    final assessments = ref.watch(assessmentsProvider).valueOrNull ?? const <AssessmentRow>[];
    final settings = ref.watch(settingsProvider);
    final now = DateTime.now();
    final ws = startOfWeek(now, firstWeekday: settings.firstWeekday);
    final we = addDays(ws, 7);
    bool inWeek(DateTime t) => !t.isBefore(ws) && t.isBefore(we);

    final plans = ref.watch(studyPlansProvider).valueOrNull ?? const <StudyPlan>[];
    final taskToDisc = {
      for (final a in assessments)
        if (a.taskId != null) a.taskId!: a.disciplineId,
      for (final p in plans) p.id: p.disciplineId,
    };
    final studied = <String?, int>{};
    for (final s in sessions.where((s) => inWeek(s.startAt) && s.status != 'nao_realizada')) {
      studied[s.disciplineId] = (studied[s.disciplineId] ?? 0) + s.endAt.difference(s.startAt).inMinutes;
    }
    final planned = <String?, int>{};
    for (final b in blocks.where((b) => inWeek(b.startAt) && taskToDisc.containsKey(b.itemId))) {
      final d = taskToDisc[b.itemId];
      planned[d] = (planned[d] ?? 0) + b.endAt.difference(b.startAt).inMinutes;
    }
    final totalStudied = studied.values.fold<int>(0, (a, b) => a + b);
    final totalPlanned = planned.values.fold<int>(0, (a, b) => a + b);

    return ListView(padding: const EdgeInsets.all(24), children: [
      SectionCard(
        title: 'Esta semana: planejado × estudado',
        icon: Icons.school_outlined,
        trailing: FilledButton.tonalIcon(
            onPressed: () => openStudyDialog(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('Registrar sessão')),
        child: Column(children: [
          _bar(context, 'Total', totalPlanned, totalStudied),
          for (final d in discs.values)
            if ((planned[d.id] ?? 0) > 0 || (studied[d.id] ?? 0) > 0)
              _bar(context, d.name, planned[d.id] ?? 0, studied[d.id] ?? 0),
          const Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Planejado = blocos aprovados no Planejador (planos de estudo e avaliações da '
                  'disciplina). Estudado = sessões registradas.'),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      SectionCard(
        title: 'Sessões registradas',
        icon: Icons.history_edu,
        child: sessions.isEmpty
            ? const EmptyHint('Nenhuma sessão ainda. Use "Iniciar estudo" ou "Registrar sessão".')
            : Column(children: [
                for (final s in sessions.take(40))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(s.content.isEmpty ? 'Sessão de estudo' : s.content),
                    subtitle: Text([
                      formatDayHeader(s.startAt),
                      formatInterval(TimeInterval(s.startAt, s.endAt)),
                      formatMinutes(s.endAt.difference(s.startAt).inMinutes),
                      discs[s.disciplineId]?.name ?? 'Sem disciplina',
                      if (s.status != 'realizada') s.status == 'parcial' ? 'parcial' : 'não realizada',
                    ].join(' · ')),
                    trailing: IconButton(
                      tooltip: 'Excluir',
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => runAction(context,
                          () => ref.read(academicRepositoryProvider).deleteStudySession(s.id)),
                    ),
                  ),
              ]),
      ),
    ]);
  }

  Widget _bar(BuildContext context, String label, int planned, int studied) {
    final max = planned > studied ? planned : studied;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        SizedBox(width: cw(context, 220, 104), child: Text(label, overflow: TextOverflow.ellipsis)),
        Expanded(
          child: LinearProgressIndicator(
            value: max == 0 ? 0 : (planned == 0 ? 1 : (studied / planned).clamp(0.0, 1.0)),
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        SizedBox(
            width: cw(context, 150, 96),
            child: Text('${formatMinutes(studied)} de ${formatMinutes(planned)}',
                textAlign: TextAlign.end)),
      ]),
    );
  }
}


/// Etapa 5 — planos de estudo distribuídos pelo Planejador.
class _PlansTab extends ConsumerWidget {
  const _PlansTab({required this.term});
  final Term term;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discs = {for (final d in _termDisciplines(ref, term)) d.id: d};
    final plans = (ref.watch(studyPlansProvider).valueOrNull ?? const <StudyPlan>[])
        .where((p) => discs.containsKey(p.disciplineId))
        .toList();
    final sessions = ref.watch(studySessionsProvider).valueOrNull ?? const <StudySession>[];
    final now = DateTime.now();
    int studied(String planId) => sessions
        .where((x) => x.planId == planId && x.status != 'nao_realizada')
        .fold<int>(0, (s, x) => s + x.endAt.difference(x.startAt).inMinutes);
    final active = plans.where((p) => p.status == 'ativo').toList();

    return ListView(padding: const EdgeInsets.all(24), children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
            onPressed: () => openStudyPlanDialog(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('Novo plano de estudos')),
        FilledButton.tonalIcon(
            onPressed: active.isEmpty ? null : () => context.go('/planejador?estudos=todos'),
            icon: const Icon(Icons.auto_awesome_mosaic_outlined),
            label: Text('Distribuir sessões na agenda (${active.length})')),
      ]),
      const SizedBox(height: 8),
      const Text('Informe o conteúdo, as horas necessárias, o prazo, a prioridade, a dificuldade e '
          'os dias em que pode estudar. O Planejador propõe as sessões — nada entra na agenda sem a '
          'sua aprovação. Sessões não realizadas voltam para a reorganização da semana.'),
      const SizedBox(height: 16),
      if (plans.isEmpty) const EmptyHint('Nenhum plano de estudos neste período.'),
      for (final p in plans)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () => openStudyPlanDialog(context, ref, plan: p),
            title: Text('${p.content} — ${discs[p.disciplineId]!.name}'),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text([
                'prazo ${formatRelativeDateTime(p.deadline, now)}',
                Priority.fromName(p.priority).label,
                'dificuldade ${p.difficulty}/5',
                if (p.weight > 0) 'peso ${(p.weight * 100).toStringAsFixed(0)}% da nota',
                if (planWeekdays(p).isNotEmpty)
                  (planWeekdays(p).toList()..sort()).map((d) => weekdayShortPt[d]).join(', '),
                if (p.status != 'ativo') p.status == 'concluido' ? 'concluído' : 'pausado',
              ].join(' · ')),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: (studied(p.id) / p.requiredMinutes).clamp(0.0, 1.0),
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
              ),
              Text('${formatMinutes(studied(p.id))} de ${formatMinutes(p.requiredMinutes)} estudados'),
            ]),
            trailing: p.status == 'ativo'
                ? IconButton(
                    tooltip: 'Planejar só este',
                    icon: const Icon(Icons.event_available_outlined),
                    onPressed: () => context.go('/planejador?plano=${p.id}'),
                  )
                : null,
          ),
        ),
    ]);
  }
}
