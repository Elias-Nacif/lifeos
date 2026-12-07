import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../data/academic_repository.dart';
import '../../data/database.dart';
import '../../shared/form_dialog.dart';
import '../../state/providers.dart';

Future<void> openTermDialog(BuildContext context, WidgetRef ref, {Term? term}) async {
  final now = DateTime.now();
  final v = await showFormDialog(context,
      title: term == null ? 'Novo período letivo' : 'Editar período letivo',
      fields: [
        TextSpec('name', 'Nome (ex.: 2026/2)', initial: term?.name ?? '', required: true),
        TextSpec('course', 'Curso', initial: term?.course ?? 'Engenharia Elétrica'),
        RowSpec([
          DateSpec('start', 'Início das aulas', initial: term?.startDate ?? now, required: true),
          DateSpec('end', 'Fim das aulas',
              initial: term?.endDate ?? addDays(now, 120), required: true),
        ]),
      ],
      validate: (v) => (v['start'] == null || v['end'] == null) ? 'Informe as datas.' : null,
      onDelete: term == null
          ? null
          : () => runAction(context, () => ref.read(academicRepositoryProvider).deleteTerm(term.id)));
  if (v == null || !context.mounted) return;
  await runAction(context, () async {
    final id = await ref.read(academicRepositoryProvider).saveTerm(
          id: term?.id,
          name: v['name']! as String,
          course: v['course']! as String,
          start: v['start']! as DateTime,
          end: v['end']! as DateTime,
        );
    ref.read(selectedTermProvider.notifier).state = id;
  }, success: 'Período salvo.');
}

Future<void> openDisciplineDialog(BuildContext context, WidgetRef ref,
    {required String termId, Discipline? discipline}) async {
  final d = discipline == null ? null : DisciplineDraft.fromRow(discipline);
  final v = await showFormDialog(context,
      title: discipline == null ? 'Nova disciplina' : 'Editar disciplina',
      width: 600,
      fields: [
        RowSpec([
          TextSpec('name', 'Nome', initial: d?.name ?? '', required: true),
          TextSpec('code', 'Código', initial: d?.code ?? ''),
        ]),
        RowSpec([
          TextSpec('professor', 'Professor(a)', initial: d?.professor ?? ''),
          TextSpec('room', 'Sala padrão', initial: d?.room ?? ''),
        ]),
        ChoiceSpec<GradingMethod>('method', 'Sistema de avaliação',
            options: {for (final m in GradingMethod.values) m: m.label},
            initial: d?.method ?? GradingMethod.sumOfPoints),
        RowSpec([
          TextSpec('passing', 'Nota mínima para aprovação',
              initial: _n(d?.passingGrade ?? 60), number: true, required: true),
          TextSpec('scale', 'Nota máxima (escala)',
              initial: _n(d?.scaleMax ?? 100), number: true, required: true),
        ]),
        RowSpec([
          TextSpec('workload', 'Carga horária (aulas/horas)',
              initial: _n(d?.workloadUnits ?? 60), number: true, required: true),
          TextSpec('minAtt', 'Frequência mínima (%)',
              initial: _n((d?.minAttendance ?? 0.75) * 100), number: true, required: true),
        ]),
        BoolSpec('justified', 'Falta justificada conta como presença',
            initial: d?.justifiedCountsAsPresence ?? false),
        TextSpec('notes', 'Observações', initial: d?.notes ?? '', lines: 2),
        const NoteSpec('Soma de pontos: as avaliações somam a nota final (padrão UFMG: '
            '100 pontos, aprovação com 60). Média ponderada usa os pesos; '
            'aritmética ignora os pesos.'),
      ],
      onDelete: discipline == null
          ? null
          : () => runAction(context,
              () => ref.read(academicRepositoryProvider).deleteDiscipline(discipline.id)));
  if (v == null || !context.mounted) return;
  await runAction(context, () async {
    await ref.read(academicRepositoryProvider).saveDiscipline(
          DisciplineDraft(
            termId: termId,
            name: v['name']! as String,
            code: v['code']! as String,
            professor: v['professor']! as String,
            room: v['room']! as String,
            method: v['method']! as GradingMethod,
            passingGrade: v['passing']! as double,
            scaleMax: v['scale']! as double,
            workloadUnits: v['workload']! as double,
            minAttendance: (v['minAtt']! as double) / 100,
            justifiedCountsAsPresence: v['justified']! as bool,
            notes: v['notes']! as String,
          ),
          id: discipline?.id,
        );
  }, success: 'Disciplina salva.');
}

Future<void> openSlotDialog(BuildContext context, WidgetRef ref,
    {required Discipline discipline, ClassSlot? slot}) async {
  final v = await showFormDialog(context,
      title: slot == null ? 'Novo horário de aula' : 'Editar horário',
      fields: [
        ChoiceSpec<int>('weekday', 'Dia da semana',
            options: weekdayNamesPt, initial: slot?.weekday ?? DateTime.monday),
        RowSpec([
          TimeSpec('start', 'Início',
              initial: toTimeOfDay(LocalTime.parse(slot?.startTime ?? '08:00'))),
          TimeSpec('end', 'Fim', initial: toTimeOfDay(LocalTime.parse(slot?.endTime ?? '10:00'))),
        ]),
        RowSpec([
          TextSpec('room', 'Sala', initial: slot?.room ?? discipline.room),
          TextSpec('units', 'Aulas (para frequência)',
              initial: _n(slot?.units ?? 2), number: true, required: true),
        ]),
        const NoteSpec('As aulas aparecem automaticamente no calendário, toda semana, '
            'do início ao fim do período.'),
      ],
      onDelete: slot == null
          ? null
          : () => runAction(context, () => ref.read(academicRepositoryProvider).deleteSlot(slot.id)));
  if (v == null || !context.mounted) return;
  await runAction(
      context,
      () => ref.read(academicRepositoryProvider).saveSlot(
            id: slot?.id,
            disciplineId: discipline.id,
            weekday: v['weekday']! as int,
            start: toLocalTime(v['start']! as TimeOfDay),
            end: toLocalTime(v['end']! as TimeOfDay),
            room: v['room']! as String,
            units: v['units']! as double,
          ),
      success: 'Horário salvo e enviado ao calendário.');
}

Future<void> openAssessmentDialog(BuildContext context, WidgetRef ref,
    {required Discipline discipline, AssessmentRow? assessment}) async {
  final a = assessment == null ? null : AssessmentDraft.fromRow(assessment);
  final sumPoints = discipline.gradingMethod == GradingMethod.sumOfPoints.name;
  final v = await showFormDialog(context,
      title: assessment == null ? 'Nova atividade avaliativa' : 'Editar atividade',
      width: 600,
      fields: [
        RowSpec([
          TextSpec('title', 'Título', initial: a?.title ?? '', required: true),
          ChoiceSpec<String>('kind', 'Tipo', options: assessmentKinds, initial: a?.kind ?? 'prova'),
        ]),
        RowSpec([
          DateSpec('due', 'Data de entrega/prova', initial: a?.dueDate),
          TimeSpec('dueTime', 'Hora',
              initial: a?.dueDate == null
                  ? const TimeOfDay(hour: 23, minute: 59)
                  : TimeOfDay.fromDateTime(a!.dueDate!)),
        ]),
        RowSpec([
          TextSpec('max', sumPoints ? 'Vale (pontos)' : 'Nota máxima',
              initial: _n(a?.maxScore ?? (sumPoints ? 20 : 10)), number: true, required: true),
          if (!sumPoints)
            TextSpec('weight', 'Peso', initial: _n(a?.weight ?? 1), number: true, required: true),
          TextSpec('score', 'Nota obtida', initial: a?.score == null ? '' : _n(a!.score!),
              number: true, hint: 'vazio = ainda sem nota'),
        ]),
        RowSpec([
          ChoiceSpec<Priority>('priority', 'Prioridade',
              options: {for (final p in Priority.values) p: p.label},
              initial: a?.priority ?? Priority.normal),
          ChoiceSpec<int>('difficulty', 'Dificuldade',
              options: {for (var i = 1; i <= 5; i++) i: '$i/5'}, initial: a?.difficulty ?? 3),
          TextSpec('estimate', 'Tempo estimado (min)',
              initial: a?.estimatedMinutes?.toString() ?? '', number: true),
        ]),
        TextSpec('description', 'Descrição', initial: a?.description ?? '', lines: 2),
        const NoteSpec('Com data definida, a atividade vira uma tarefa: aparece em '
            'Tarefas, nos prazos da Agenda e pode ser distribuída pelo Planejador.'),
      ],
      onDelete: assessment == null
          ? null
          : () => runAction(context,
              () => ref.read(academicRepositoryProvider).deleteAssessment(assessment.id)));
  if (v == null || !context.mounted) return;
  final due = v['due'] as DateTime?;
  await runAction(
      context,
      () => ref.read(academicRepositoryProvider).saveAssessment(
            AssessmentDraft(
              disciplineId: discipline.id,
              title: v['title']! as String,
              kind: v['kind']! as String,
              description: v['description']! as String,
              dueDate: due == null ? null : atTime(due, v['dueTime']! as TimeOfDay),
              maxScore: v['max']! as double,
              weight: (v['weight'] as double?) ?? 1,
              score: v['score'] as double?,
              priority: v['priority']! as Priority,
              difficulty: v['difficulty']! as int,
              estimatedMinutes: (v['estimate'] as double?)?.round(),
            ),
            id: assessment?.id,
          ),
      success: 'Atividade salva.');
}

Future<void> openStudyDialog(BuildContext context, WidgetRef ref,
    {String? disciplineId, DateTime? start, DateTime? end}) async {
  final discs = ref.read(disciplinesProvider).valueOrNull ?? const <Discipline>[];
  final s = start ?? DateTime.now().subtract(const Duration(hours: 1));
  final e = end ?? DateTime.now();
  final v = await showFormDialog(context,
      title: 'Registrar sessão de estudo',
      fields: [
        ChoiceSpec<String?>('disc', 'Disciplina', options: {
          null: 'Sem disciplina',
          for (final d in discs) d.id: d.name,
        }, initial: disciplineId),
        DateSpec('date', 'Data', initial: dateOnly(s), required: true),
        RowSpec([
          TimeSpec('start', 'Início', initial: TimeOfDay.fromDateTime(s)),
          TimeSpec('end', 'Fim', initial: TimeOfDay.fromDateTime(e)),
        ]),
        TextSpec('content', 'Conteúdo estudado', required: true),
        ChoiceSpec<String>('status', 'Status',
            options: const {'realizada': 'Realizada', 'parcial': 'Parcial', 'nao_realizada': 'Não realizada'},
            initial: 'realizada'),
        const TextSpec('notes', 'Observações', lines: 2),
      ]);
  if (v == null || !context.mounted) return;
  final date = v['date']! as DateTime;
  var startAt = atTime(date, v['start']! as TimeOfDay);
  var endAt = atTime(date, v['end']! as TimeOfDay);
  if (!endAt.isAfter(startAt)) endAt = endAt.add(const Duration(days: 1));
  await runAction(
      context,
      () => ref.read(academicRepositoryProvider).addStudySession(
            disciplineId: v['disc'] as String?,
            start: startAt,
            end: endAt,
            content: v['content']! as String,
            notes: v['notes']! as String,
            status: v['status']! as String,
          ),
      success: 'Sessão registrada.');
}

String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString().replaceAll('.', ',');


Future<void> openStudyPlanDialog(BuildContext context, WidgetRef ref,
    {StudyPlan? plan, String? disciplineId, AssessmentRow? fromAssessment}) async {
  final discs = ref.read(disciplinesProvider).valueOrNull ?? const <Discipline>[];
  final allAssessments = ref.read(assessmentsProvider).valueOrNull ?? const <AssessmentRow>[];
  if (discs.isEmpty) {
    await runAction(context, () async => throw ArgumentError('Cadastre uma disciplina primeiro.'));
    return;
  }
  final d = plan == null ? null : StudyPlanDraft.fromRow(plan);
  final a = fromAssessment;
  final initialDisc = d?.disciplineId ?? a?.disciplineId ?? disciplineId ?? discs.first.id;
  final v = await showFormDialog(context,
      title: plan == null ? 'Novo plano de estudos' : 'Editar plano de estudos',
      width: 620,
      fields: [
        RowSpec([
          ChoiceSpec<String>('disc', 'Disciplina',
              options: {for (final x in discs) x.id: x.name}, initial: initialDisc),
          ChoiceSpec<String?>('assessment', 'Avaliação (opcional)', options: {
            null: 'Nenhuma',
            for (final x in allAssessments) x.id: '${x.title} (${discs.where((dd) => dd.id == x.disciplineId).map((dd) => dd.name).firstOrNull ?? ''})',
          }, initial: d?.assessmentId ?? a?.id),
        ]),
        TextSpec('content', 'Conteúdo', initial: d?.content ?? (a == null ? '' : 'Revisão para ${a.title}'), required: true),
        RowSpec([
          TextSpec('hours', 'Horas necessárias',
              initial: d == null ? (a?.estimatedMinutes == null ? '6' : (a!.estimatedMinutes! / 60).toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')) : (d.requiredMinutes / 60).toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ','),
              number: true, required: true),
          DateSpec('deadline', 'Prazo desejado', initial: d?.deadline ?? a?.dueDate ?? addDays(DateTime.now(), 14), required: true),
          TimeSpec('time', 'Até às', initial: TimeOfDay.fromDateTime(d?.deadline ?? a?.dueDate ?? DateTime(2000, 1, 1, 23, 59))),
        ]),
        RowSpec([
          ChoiceSpec<Priority>('priority', 'Prioridade',
              options: {for (final p in Priority.values) p: p.label},
              initial: d?.priority ?? (a == null ? Priority.normal : Priority.fromName(a.priority))),
          ChoiceSpec<int>('difficulty', 'Dificuldade',
              options: {for (var i = 1; i <= 5; i++) i: '$i/5'}, initial: d?.difficulty ?? a?.difficulty ?? 3),
        ]),
        WeekdaysSpec('days', 'Disponibilidade semanal (dias para estudar; vazio = qualquer dia livre)',
            initial: d?.weekdays ?? const {}),
        RowSpec([
          TextSpec('min', 'Sessão mínima (min)', initial: '${d?.minSessionMinutes ?? 30}', number: true, required: true),
          TextSpec('max', 'Sessão máxima (min)', initial: '${d?.maxSessionMinutes ?? 90}', number: true, required: true),
        ]),
        if (plan != null)
          ChoiceSpec<String>('status', 'Situação',
              options: const {'ativo': 'Ativo', 'concluido': 'Concluído', 'pausado': 'Pausado'},
              initial: d!.status),
        const NoteSpec('O Planejador distribui as sessões nos horários livres, priorizando '
            'proximidade da avaliação, peso, dificuldade, horas restantes e o que já foi estudado. '
            'Cada sessão aprovada aparece no calendário.'),
      ],
      onDelete: plan == null
          ? null
          : () => runAction(context, () => ref.read(academicRepositoryProvider).deletePlan(plan.id)));
  if (v == null || !context.mounted) return;
  final disc = discs.firstWhere((x) => x.id == v['disc']);
  final assessmentId = v['assessment'] as String?;
  final assess = allAssessments.where((x) => x.id == assessmentId).firstOrNull;
  await runAction(
      context,
      () => ref.read(academicRepositoryProvider).savePlan(
            StudyPlanDraft(
              disciplineId: disc.id,
              assessmentId: assessmentId,
              content: v['content']! as String,
              requiredMinutes: ((v['hours']! as double) * 60).round(),
              deadline: atTime(v['deadline']! as DateTime, v['time']! as TimeOfDay),
              priority: v['priority']! as Priority,
              difficulty: v['difficulty']! as int,
              weight: assess == null ? 0 : assessmentWeight(disc, assess, allAssessments),
              weekdays: v['days']! as Set<int>,
              minSessionMinutes: (v['min']! as double).round(),
              maxSessionMinutes: (v['max']! as double).round(),
              status: (v['status'] as String?) ?? 'ativo',
            ),
            id: plan?.id,
          ),
      success: 'Plano de estudos salvo.');
}
