import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';

import '../../app/theme.dart';
import '../../data/database.dart';
import '../../data/event_repository.dart';
import '../../data/fitness_repository.dart';
import '../../data/work_repository.dart' show decodeIntList;
import '../../shared/form_dialog.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../../shared/responsive.dart';

Future<void> openRoutineDialog(BuildContext context, WidgetRef ref, {WorkoutRoutine? r}) async {
  final d = r == null ? null : RoutineDraft.fromRow(r);
  final v = await showFormDialog(context,
      title: r == null ? 'Nova rotina de treino' : 'Editar rotina',
      fields: [
        RowSpec([
          TextSpec('name', 'Nome', initial: d?.name ?? '', required: true, hint: 'Ex.: Jiu-jitsu'),
          ChoiceSpec<String>('modality', 'Modalidade',
              options: {for (final m in {...modalities, if (d != null) d.modality}) m: m},
              initial: d?.modality ?? 'Musculação'),
        ]),
        TextSpec('type', 'Tipo de exercício', initial: d?.exerciseType ?? '', hint: 'Ex.: treino A — superiores'),
        WeekdaysSpec('days', 'Dias da semana', initial: d?.weekdays ?? const {}),
        RowSpec([
          TimeSpec('start', 'Horário', initial: toTimeOfDay(d?.start ?? const LocalTime(19))),
          TextSpec('duration', 'Duração (min)', initial: '${d?.durationMinutes ?? 60}', number: true, required: true),
        ]),
        TextSpec('goal', 'Objetivo', initial: d?.goal ?? '', hint: 'Ex.: 3 treinos por semana'),
        BoolSpec('active', 'Rotina ativa (aparece na agenda)', initial: d?.active ?? true),
      ],
      validate: (v) => (v['days']! as Set<int>).isEmpty ? 'Escolha ao menos um dia.' : null,
      onDelete: r == null
          ? null
          : () => runAction(context, () => ref.read(fitnessRepositoryProvider).deleteRoutine(r.id)));
  if (v == null || !context.mounted) return;
  await runAction(
      context,
      () => ref.read(fitnessRepositoryProvider).saveRoutine(
            RoutineDraft(
              name: v['name']! as String,
              modality: v['modality']! as String,
              exerciseType: v['type']! as String,
              weekdays: v['days']! as Set<int>,
              start: toLocalTime(v['start']! as TimeOfDay),
              durationMinutes: (v['duration']! as double).round(),
              goal: v['goal']! as String,
              active: v['active']! as bool,
            ),
            id: r?.id,
          ),
      success: 'Rotina salva e integrada à agenda.');
}

Future<void> openWorkoutLogDialog(BuildContext context, WidgetRef ref, {WorkoutRoutine? routine}) async {
  final routines = ref.read(routinesProvider).valueOrNull ?? const <WorkoutRoutine>[];
  final v = await showFormDialog(context, title: 'Registrar exercício', fields: [
    ChoiceSpec<String?>('routine', 'Rotina',
        options: {null: 'Avulso', for (final r in routines) r.id: r.name}, initial: routine?.id),
    RowSpec([
      DateSpec('date', 'Data', initial: dateOnly(DateTime.now()), required: true),
      ChoiceSpec<String>('modality', 'Modalidade',
          options: {for (final m in {...modalities, if (routine != null) routine.modality}) m: m},
          initial: routine?.modality ?? 'Musculação'),
    ]),
    RowSpec([
      TextSpec('duration', 'Duração (min)', initial: '${routine?.durationMinutes ?? 60}', number: true, required: true),
      const ChoiceSpec<String>('status', 'Status',
          options: {'realizado': 'Realizado', 'parcial': 'Parcial', 'nao_realizado': 'Não realizado'},
          initial: 'realizado'),
    ]),
    const TextSpec('exercises', 'Exercícios realizados', lines: 3),
    const TextSpec('notes', 'Observações'),
  ]);
  if (v == null || !context.mounted) return;
  await runAction(
      context,
      () => ref.read(fitnessRepositoryProvider).addLog(
            routineId: v['routine'] as String?,
            date: v['date']! as DateTime,
            modality: v['modality']! as String,
            durationMinutes: (v['duration']! as double).round(),
            exercises: v['exercises']! as String,
            notes: v['notes']! as String,
            status: v['status']! as String,
          ),
      success: 'Exercício registrado.');
}

class FitnessPage extends ConsumerWidget {
  const FitnessPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider).valueOrNull ?? DateTime.now();
    final settings = ref.watch(settingsProvider);
    final routines = ref.watch(routinesProvider).valueOrNull ?? const <WorkoutRoutine>[];
    final logs = ref.watch(workoutLogsProvider).valueOrNull ?? const <WorkoutLog>[];
    final ws = startOfWeek(now, firstWeekday: settings.firstWeekday);
    final week = DateRange(ws, addDays(ws, 7));
    final planned = (ref.watch(calendarEntriesProvider(week)).valueOrNull ?? const <CalendarEntry>[])
        .where((e) => e.sourceType == 'treino' && e.status != EventStatus.cancelado)
        .toList();
    bool inWeek(DateTime t) => !t.isBefore(week.start) && t.isBefore(week.end);
    final weekDone = logs.where((l) => inWeek(l.date) && l.status != 'nao_realizado').toList();
    final weekMinutes = weekDone.fold<int>(0, (s, l) => s + l.durationMinutes);
    final weeklyTarget = routines
        .where((r) => r.active)
        .fold<int>(0, (s, r) => s + decodeIntList(r.weekdays).length);

    // Evolução mensal (últimos 6 meses)
    final months = [for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i)];
    final monthMinutes = [
      for (final m in months)
        logs
            .where((l) =>
                l.status != 'nao_realizado' && l.date.year == m.year && l.date.month == m.month)
            .fold<int>(0, (s, l) => s + l.durationMinutes)
    ];
    final maxMonth = monthMinutes.fold<int>(1, (a, b) => a > b ? a : b);

    return Scaffold(
      body: ListView(padding: const EdgeInsets.only(bottom: 48), children: [
        PageHeader(title: 'Exercícios físicos', subtitle: 'Rotinas, histórico e estatísticas', actions: [
          OutlinedButton.icon(
              onPressed: () => openRoutineDialog(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Nova rotina')),
          FilledButton.icon(
              onPressed: () => openWorkoutLogDialog(context, ref),
              icon: const Icon(Icons.fitness_center),
              label: const Text('Registrar exercício')),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(children: [
            Wrap(spacing: 16, runSpacing: 16, children: [
              _stat(context, 'Planejados na semana', '${planned.length}'),
              _stat(context, 'Realizados na semana', '${weekDone.length}'),
              _stat(context, 'Tempo de atividade', formatMinutes(weekMinutes)),
              _stat(context, 'Meta semanal',
                  weeklyTarget == 0 ? '—' : '${weekDone.length}/$weeklyTarget ${weekDone.length >= weeklyTarget ? '✓' : ''}'),
            ]),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Rotinas semanais',
              icon: Icons.event_repeat,
              child: routines.isEmpty
                  ? const EmptyHint('Nenhuma rotina. Crie uma para que os treinos apareçam na agenda.')
                  : Column(children: [
                      for (final r in routines)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: () => openRoutineDialog(context, ref, r: r),
                          leading: CircleAvatar(
                            backgroundColor: areaColor(LifeArea.exercicios).withValues(alpha: r.active ? 0.2 : 0.06),
                            child: Icon(Icons.fitness_center, color: areaColor(LifeArea.exercicios), size: 18),
                          ),
                          title: Text(r.name),
                          subtitle: Text([
                            r.modality,
                            decodeIntList(r.weekdays).map((d) => weekdayShortPt[d]).join(', '),
                            '${r.startTime} · ${formatMinutes(r.durationMinutes)}',
                            if (r.goal.isNotEmpty) 'objetivo: ${r.goal}',
                            if (!r.active) 'inativa',
                          ].join(' · ')),
                          trailing: TextButton(
                            onPressed: () => openWorkoutLogDialog(context, ref, routine: r),
                            child: const Text('Registrar'),
                          ),
                        ),
                    ]),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Evolução mensal',
              icon: Icons.bar_chart,
              child: Column(children: [
                for (var i = 0; i < months.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      SizedBox(width: cw(context, 140, 96), child: Text(formatMonthYear(months[i]))),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: monthMinutes[i] / maxMonth,
                          minHeight: 10,
                          color: areaColor(LifeArea.exercicios),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      SizedBox(width: 80, child: Text(formatMinutes(monthMinutes[i]), textAlign: TextAlign.end)),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Histórico',
              icon: Icons.history,
              child: logs.isEmpty
                  ? const EmptyHint('Nenhum exercício registrado.')
                  : Column(children: [
                      for (final l in logs.take(50))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text('${formatDate(l.date)} · ${l.modality} · ${formatMinutes(l.durationMinutes)}'),
                          subtitle: Text([
                            l.status == 'realizado' ? 'realizado' : (l.status == 'parcial' ? 'parcial' : 'não realizado'),
                            if (l.exercises.isNotEmpty) l.exercises,
                            if (l.notes.isNotEmpty) l.notes,
                          ].join(' · ')),
                          trailing: IconButton(
                            tooltip: 'Excluir',
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: () => runAction(context, () => ref.read(fitnessRepositoryProvider).deleteLog(l.id)),
                          ),
                        ),
                    ]),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _stat(BuildContext context, String label, String value) => SizedBox(
        width: statWidth(context, 210),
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
