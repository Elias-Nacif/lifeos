import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'event_repository.dart';
import 'work_repository.dart' show decodeIntList;

const _uuid = Uuid();

const modalities = [
  'Musculação', 'Corrida', 'Caminhada', 'Ciclismo', 'Alongamento',
  'Jiu-jitsu', 'Natação', 'Funcional', 'Outra',
];

class RoutineDraft {
  const RoutineDraft({
    required this.name,
    required this.modality,
    this.exerciseType = '',
    required this.weekdays,
    required this.start,
    required this.durationMinutes,
    this.goal = '',
    this.active = true,
  });

  factory RoutineDraft.fromRow(WorkoutRoutine r) => RoutineDraft(
        name: r.name,
        modality: r.modality,
        exerciseType: r.exerciseType,
        weekdays: decodeIntList(r.weekdays).toSet(),
        start: LocalTime.parse(r.startTime),
        durationMinutes: r.durationMinutes,
        goal: r.goal,
        active: r.active,
      );

  final String name;
  final String modality;
  final String exerciseType;
  final Set<int> weekdays;
  final LocalTime start;
  final int durationMinutes;
  final String goal;
  final bool active;

  RoutineDraft copyWithActive(bool value) => RoutineDraft(
        name: name,
        modality: modality,
        exerciseType: exerciseType,
        weekdays: weekdays,
        start: start,
        durationMinutes: durationMinutes,
        goal: goal,
        active: value,
      );
}

class FitnessRepository {
  FitnessRepository(this._db, this._events);
  final AppDatabase _db;
  final EventRepository _events;

  Stream<List<WorkoutRoutine>> watchRoutines() => (_db.select(_db.workoutRoutines)
        ..where((r) => r.deletedAt.isNull())
        ..orderBy([(r) => OrderingTerm(expression: r.name)]))
      .watch();

  /// Rotina semanal → série no calendário (source_type = 'treino').
  Future<void> saveRoutine(RoutineDraft d, {String? id}) async {
    if (d.name.trim().isEmpty) throw ArgumentError('Informe o nome da rotina.');
    if (d.weekdays.isEmpty) throw ArgumentError('Escolha ao menos um dia da semana.');
    if (d.durationMinutes <= 0) throw ArgumentError('Duração inválida.');
    final now = DateTime.now();
    final routineId = id ?? _uuid.v4();
    final c = WorkoutRoutinesCompanion(
      name: Value(d.name.trim()),
      modality: Value(d.modality),
      exerciseType: Value(d.exerciseType.trim()),
      weekdays: Value(jsonEncode(d.weekdays.toList()..sort())),
      startTime: Value(d.start.format()),
      durationMinutes: Value(d.durationMinutes),
      goal: Value(d.goal),
      active: Value(d.active),
      updatedAt: Value(now),
    );
    if (id == null) {
      await _db.into(_db.workoutRoutines)
          .insert(c.copyWith(id: Value(routineId), createdAt: Value(now)));
    } else {
      await (_db.update(_db.workoutRoutines)..where((r) => r.id.equals(id))).write(c);
    }
    if (!d.active) {
      await _events.deleteBySource('treino', routineId);
    } else {
      var first = dateOnly(now);
      while (!d.weekdays.contains(first.weekday)) {
        first = addDays(first, 1);
      }
      final s = d.start.on(first);
      await _events.upsertBySource(EventDraft(
        title: d.name.trim(),
        area: LifeArea.exercicios,
        start: s,
        end: s.add(Duration(minutes: d.durationMinutes)),
        description: [d.modality, if (d.exerciseType.isNotEmpty) d.exerciseType].join(' · '),
        rule: RecurrenceRule.weekly(weekdays: d.weekdays),
        reminders: const [30],
        sourceType: 'treino',
        sourceId: routineId,
      ));
    }
    await _db.logChange('routine', routineId, id == null ? 'insert' : 'update');
  }

  Future<void> deleteRoutine(String id) async {
    await _events.deleteBySource('treino', id);
    await (_db.update(_db.workoutRoutines)..where((r) => r.id.equals(id)))
        .write(WorkoutRoutinesCompanion(deletedAt: Value(DateTime.now())));
  }

  Stream<List<WorkoutLog>> watchLogs() => (_db.select(_db.workoutLogs)
        ..orderBy([(l) => OrderingTerm(expression: l.date, mode: OrderingMode.desc)]))
      .watch();

  Future<void> addLog({
    String? routineId,
    required DateTime date,
    required String modality,
    required int durationMinutes,
    String exercises = '',
    String notes = '',
    String status = 'realizado',
  }) async {
    if (durationMinutes <= 0) throw ArgumentError('Duração inválida.');
    final id = _uuid.v4();
    await _db.into(_db.workoutLogs).insert(WorkoutLogsCompanion.insert(
          id: id,
          routineId: Value(routineId),
          date: date,
          modality: modality,
          durationMinutes: durationMinutes,
          exercises: Value(exercises),
          notes: Value(notes),
          status: Value(status),
          createdAt: DateTime.now(),
        ));
    await _db.logChange('workout', id, 'insert');
  }

  Future<void> deleteLog(String id) =>
      (_db.delete(_db.workoutLogs)..where((l) => l.id.equals(id))).go();
}
