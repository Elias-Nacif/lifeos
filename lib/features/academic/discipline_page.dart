import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../data/academic_repository.dart';
import '../../data/database.dart';
import '../../shared/form_dialog.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import 'academic_dialogs.dart';

/// Página própria de cada disciplina.
class DisciplinePage extends ConsumerWidget {
  const DisciplinePage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discs = ref.watch(disciplinesProvider).valueOrNull;
    if (discs == null) return const Center(child: CircularProgressIndicator());
    final d = discs.where((x) => x.id == id).firstOrNull;
    if (d == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const EmptyHint('Disciplina não encontrada.'),
          TextButton(onPressed: () => context.go('/faculdade'), child: const Text('Voltar')),
        ]),
      );
    }
    final slots = (ref.watch(classSlotsProvider).valueOrNull ?? const <ClassSlot>[])
        .where((s) => s.disciplineId == id)
        .toList();
    final allAssessments = ref.watch(assessmentsProvider).valueOrNull ?? const <AssessmentRow>[];
    final assessments = allAssessments.where((a) => a.disciplineId == id).toList();
    final allAttendance = ref.watch(attendanceProvider).valueOrNull ?? const <AttendanceRow>[];
    final attendance = allAttendance.where((a) => a.disciplineId == id).toList();
    final sessions = (ref.watch(studySessionsProvider).valueOrNull ?? const <StudySession>[])
        .where((s) => s.disciplineId == id)
        .toList();
    final grade = gradeSummaryOf(d, allAssessments);
    final att = attendanceSummaryOf(d, allAttendance);
    final repo = ref.read(academicRepositoryProvider);
    final studiedMin =
        sessions.fold<int>(0, (s, x) => s + x.endAt.difference(x.startAt).inMinutes);
    final estimated = assessments.fold<int>(0, (s, a) => s + (a.estimatedMinutes ?? 0));

    Future<void> mark(AttendanceStatus st) async {
      final units = slots.where((s) => s.weekday == DateTime.now().weekday).fold<double>(
          0, (s, x) => s + x.units);
      await runAction(context, () => repo.addAttendance(id, DateTime.now(), st, units > 0 ? units : 2),
          success: '${st.label} registrada.');
    }

    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: ListView(padding: const EdgeInsets.only(bottom: 48), children: [
        PageHeader(
          title: d.name,
          subtitle: [
            if (d.code.isNotEmpty) d.code,
            if (d.professor.isNotEmpty) 'Prof. ${d.professor}',
            if (d.room.isNotEmpty) d.room,
            schemeOf(d).method.label,
          ].join(' · '),
          actions: [
            OutlinedButton.icon(
                onPressed: () => context.go('/faculdade'),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Faculdade')),
            OutlinedButton.icon(
                onPressed: () => openDisciplineDialog(context, ref, termId: d.termId, discipline: d),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar')),
            FilledButton.tonalIcon(
                onPressed: () => openStudyDialog(context, ref, disciplineId: id),
                icon: const Icon(Icons.timer_outlined),
                label: const Text('Registrar estudo')),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: LayoutBuilder(builder: (context, c) {
            final two = c.maxWidth > 1000;
            final left = [
              SectionCard(
                title: 'Notas',
                icon: Icons.grading,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _kv('Acumulado (pendentes valem zero)', '${_f(grade.accumulated)} de ${_f(d.scaleMax)}'),
                  _kv('Desempenho nas corrigidas',
                      grade.currentAverage == null ? '—' : _f(grade.currentAverage!)),
                  _kv('Máximo ainda alcançável', _f(grade.maxReachable)),
                  _kv('Projeção (mantendo o desempenho)',
                      grade.projectedFinal == null ? '—' : _f(grade.projectedFinal!)),
                  _kv('Aprovação com', _f(d.passingGrade)),
                  const SizedBox(height: 6),
                  Text(
                    grade.totalCount == 0
                        ? 'Cadastre as avaliações para calcular.'
                        : grade.guaranteedPass
                            ? '✓ Aprovação garantida por nota.'
                            : grade.impossibleToPass
                                ? '✗ Não é mais possível atingir a nota mínima.'
                                : grade.neededFractionOnRemaining == null
                                    ? ''
                                    : 'Você precisa de ${(grade.neededFractionOnRemaining! * 100).toStringAsFixed(0)}% '
                                        'do valor das avaliações restantes'
                                        '${d.gradingMethod == GradingMethod.sumOfPoints.name ? '' : ' (média ${_f(grade.neededScoreOnRemainingScale!)} nelas)'}.',
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: grade.impossibleToPass
                            ? scheme.error
                            : (grade.guaranteedPass ? Colors.green.shade700 : null)),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Avaliações e atividades',
                icon: Icons.assignment_outlined,
                trailing: TextButton.icon(
                    onPressed: () => openAssessmentDialog(context, ref, discipline: d),
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar')),
                child: assessments.isEmpty
                    ? const EmptyHint('Nenhuma avaliação.')
                    : Column(children: [
                        for (final a in assessments)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            onTap: () =>
                                openAssessmentDialog(context, ref, discipline: d, assessment: a),
                            title: Text(a.title),
                            subtitle: Text([
                              assessmentKinds[a.kind] ?? a.kind,
                              if (a.dueDate != null) formatDateTime(a.dueDate!),
                              if (d.gradingMethod == 'weightedAverage') 'peso ${_f(a.weight)}',
                              'dificuldade ${a.difficulty}/5',
                              if (a.estimatedMinutes != null) 'estimado ${formatMinutes(a.estimatedMinutes!)}',
                            ].join(' · ')),
                            trailing: Text(
                                a.score == null ? 'vale ${_f(a.maxScore)}' : '${_f(a.score!)} / ${_f(a.maxScore)}',
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                      ]),
              ),
            ];
            final right = [
              SectionCard(
                title: 'Horários de aula',
                icon: Icons.schedule,
                trailing: TextButton.icon(
                    onPressed: () => openSlotDialog(context, ref, discipline: d),
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar')),
                child: slots.isEmpty
                    ? const EmptyHint('Nenhum horário. As aulas cadastradas vão para o calendário.')
                    : Column(children: [
                        for (final s in slots)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            onTap: () => openSlotDialog(context, ref, discipline: d, slot: s),
                            leading: const Icon(Icons.event_repeat),
                            title: Text('${weekdayNamesPt[s.weekday]}, ${s.startTime}–${s.endTime}'),
                            subtitle: Text([if (s.room.isNotEmpty) s.room, '${_f(s.units)} aula(s)'].join(' · ')),
                          ),
                      ]),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Frequência',
                icon: Icons.fact_check_outlined,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _kv('Frequência sobre a carga horária', '${(att.attendanceRate * 100).toStringAsFixed(1)}%'),
                  _kv('Faltas contadas', '${_f(att.countedAbsences)} (justificadas: ${_f(att.justifiedUnits)})'),
                  _kv('Limite de faltas', _f(att.maxAllowedAbsences)),
                  _kv('Ainda pode faltar', _f(att.remainingAllowedAbsences < 0 ? 0 : att.remainingAllowedAbsences)),
                  if (att.exceeded || att.atRisk)
                    Text(att.exceeded ? '✗ Limite de faltas ultrapassado.' : '⚠ Perto do limite de faltas.',
                        style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.tonal(
                        onPressed: () => mark(AttendanceStatus.presente),
                        child: const Text('Presença hoje')),
                    OutlinedButton(
                        onPressed: () => mark(AttendanceStatus.ausente), child: const Text('Falta hoje')),
                    OutlinedButton(
                        onPressed: () => mark(AttendanceStatus.justificada),
                        child: const Text('Falta justificada')),
                  ]),
                  const SizedBox(height: 8),
                  for (final r in attendance.take(8))
                    Row(children: [
                      Expanded(
                          child: Text('${formatDate(r.date)} · ${AttendanceStatus.values.firstWhere((s) => s.name == r.status, orElse: () => AttendanceStatus.presente).label} · ${_f(r.units)} aula(s)')),
                      IconButton(
                        tooltip: 'Excluir registro',
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () => runAction(context, () => repo.deleteAttendance(r.id)),
                      ),
                    ]),
                ]),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Estudos',
                icon: Icons.menu_book_outlined,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _kv('Tempo estudado (total)', formatMinutes(studiedMin)),
                  _kv('Tempo estimado nas avaliações', formatMinutes(estimated)),
                  for (final s in sessions.take(6))
                    Text('• ${formatDate(s.startAt)} — ${formatMinutes(s.endAt.difference(s.startAt).inMinutes)}'
                        '${s.content.isEmpty ? '' : ': ${s.content}'}'),
                ]),
              ),
            ];
            if (!two) return Column(children: [...left, const SizedBox(height: 16), ...right]);
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(children: left)),
              const SizedBox(width: 16),
              Expanded(child: Column(children: right)),
            ]);
          }),
        ),
      ]),
    );
  }

  static Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
}

String _f(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll('.', ',');
