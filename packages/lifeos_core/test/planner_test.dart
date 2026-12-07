import 'package:lifeos_core/lifeos_core.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 3, 2, 7); // segunda, 07:00
  final morning =
      WeeklyAvailability.uniform(const LocalTime(8), const LocalTime(12));
  const prefs = PlannerPreferences(
    bufferMinutes: 0,
    maxPlannedMinutesPerDay: 240,
    defaultMinSessionMinutes: 30,
    defaultMaxSessionMinutes: 60,
  );

  group('Planner', () {
    test('distribui sessões em dias diferentes (equilíbrio)', () {
      final p = const Planner(prefs).plan(
        items: [
          PlanningItem(
              id: 'a',
              title: 'Estudar Otimização',
              remainingMinutes: 120,
              deadline: DateTime(2026, 3, 5, 12)),
        ],
        busy: const [],
        availability: morning,
        now: now,
      );
      expect(p.unplaced, isEmpty);
      expect(p.plannedMinutes, 120);
      expect(p.blocks.map((b) => b.interval.start).toList(), [
        DateTime(2026, 3, 2, 8),
        DateTime(2026, 3, 3, 8),
      ]);
      expect(p.blocks.first.reasons, isNotEmpty);
    });

    test('é reproduzível (mesma entrada → mesma saída)', () {
      PlanProposal run() => const Planner(prefs).plan(
            items: [
              PlanningItem(
                  id: 'a',
                  title: 'A',
                  remainingMinutes: 180,
                  deadline: DateTime(2026, 3, 6)),
              PlanningItem(
                  id: 'b',
                  title: 'B',
                  remainingMinutes: 90,
                  deadline: DateTime(2026, 3, 4),
                  priority: Priority.alta),
            ],
            busy: [
              TimeInterval(DateTime(2026, 3, 3, 9), DateTime(2026, 3, 3, 11))
            ],
            availability: morning,
            now: now,
          );
      final a = run(), b = run();
      expect(a.blocks.map((x) => '${x.itemId}${x.interval}'),
          b.blocks.map((x) => '${x.itemId}${x.interval}'));
    });

    test('nunca sobrepõe compromissos e respeita a margem', () {
      final busy = [
        TimeInterval(DateTime(2026, 3, 2, 8), DateTime(2026, 3, 2, 9)),
      ];
      final p = Planner(prefs.copyWith(bufferMinutes: 10)).plan(
        items: [
          PlanningItem(
              id: 'a',
              title: 'A',
              remainingMinutes: 60,
              deadline: DateTime(2026, 3, 2, 12)),
        ],
        busy: busy,
        availability: morning,
        now: now,
      );
      final block = p.blocks.single.interval;
      expect(block.start, DateTime(2026, 3, 2, 9, 15));
      expect(block.overlaps(busy.first.expand(const Duration(minutes: 10))),
          isFalse);
    });

    test('nenhum par de blocos se sobrepõe', () {
      final p = const Planner(prefs).plan(
        items: [
          for (var i = 0; i < 5; i++)
            PlanningItem(
                id: 'i$i',
                title: 'Item $i',
                remainingMinutes: 90,
                deadline: DateTime(2026, 3, 7)),
        ],
        busy: const [],
        availability: morning,
        now: now,
      );
      final items = [
        for (final b in p.blocks)
          ScheduledItem(id: '${b.interval}', title: b.title, interval: b.interval)
      ];
      expect(ConflictDetector.allPairs(items), isEmpty);
      // Limite diário respeitado.
      final perDay = <DateTime, int>{};
      for (final b in p.blocks) {
        final d = dateOnly(b.interval.start);
        perDay[d] = (perDay[d] ?? 0) + b.interval.minutes;
      }
      expect(perDay.values.every((m) => m <= 240), isTrue);
    });

    test('informa o que não coube antes do prazo', () {
      final p = Planner(const PlannerPreferences(
        bufferMinutes: 0,
        maxPlannedMinutesPerDay: 480,
        defaultMaxSessionMinutes: 240,
      )).plan(
        items: [
          PlanningItem(
              id: 'a',
              title: 'Trabalho grande',
              remainingMinutes: 600,
              deadline: DateTime(2026, 3, 3, 12),
              maxSessionsPerDay: 10),
        ],
        busy: const [],
        availability: morning,
        now: now,
      );
      expect(p.plannedMinutes, 480);
      expect(p.unplaced.single.missingMinutes, 120);
    });

    test('prioridade decide quem fica com o único horário', () {
      final p = const Planner(prefs).plan(
        items: [
          PlanningItem(
              id: 'baixa',
              title: 'Baixa',
              remainingMinutes: 60,
              deadline: DateTime(2026, 3, 2, 9),
              priority: Priority.baixa),
          PlanningItem(
              id: 'urgente',
              title: 'Urgente',
              remainingMinutes: 60,
              deadline: DateTime(2026, 3, 2, 9),
              priority: Priority.urgente),
        ],
        busy: const [],
        availability: morning,
        now: now,
      );
      expect(p.blocks.single.itemId, 'urgente');
      expect(p.unplaced.single.itemId, 'baixa');
      expect(p.scores['urgente']! > p.scores['baixa']!, isTrue);
    });

    test('peso e dificuldade elevam a pontuação acadêmica', () {
      const planner = Planner(prefs);
      final base = PlanningItem(
          id: 'x', title: 'x', remainingMinutes: 60, deadline: DateTime(2026, 3, 9));
      final prova = PlanningItem(
          id: 'y',
          title: 'y',
          remainingMinutes: 60,
          deadline: DateTime(2026, 3, 9),
          weight: 0.4,
          difficulty: 5);
      final s1 = planner.priorityScore(base, freeMinutesBeforeDeadline: 600, now: now);
      final s2 = planner.priorityScore(prova, freeMinutesBeforeDeadline: 600, now: now);
      expect(s2, greaterThan(s1));
    });

    test('respeita períodos de descanso', () {
      final p = const Planner(prefs).plan(
        items: [
          PlanningItem(
              id: 'a',
              title: 'A',
              remainingMinutes: 60,
              deadline: DateTime(2026, 3, 2, 12)),
        ],
        busy: const [],
        availability: morning,
        restPeriods:
            WeeklyAvailability.uniform(const LocalTime(8), const LocalTime(10)),
        now: now,
      );
      expect(p.blocks.single.interval.start, DateTime(2026, 3, 2, 10));
    });
  });

  test('respeita os dias permitidos do item (disponibilidade semanal)', () {
    final p = const Planner(prefs).plan(
      items: [
        PlanningItem(
            id: 'estudo',
            title: 'Estudo',
            remainingMinutes: 120,
            deadline: DateTime(2026, 3, 9),
            allowedWeekdays: const {DateTime.wednesday, DateTime.saturday}),
      ],
      busy: const [],
      availability: morning,
      now: now,
    );
    expect(p.blocks.map((b) => b.interval.start.weekday).toSet(),
        {DateTime.wednesday, DateTime.saturday});
    expect(p.plannedMinutes, 120);
  });

  group('Replanner', () {
    test('sessão perdida: mantém o que é válido e replaneja só o déficit', () {
      final r = const Replanner(prefs).replan(
        items: [
          PlanningItem(
              id: 'a',
              title: 'Estudo',
              remainingMinutes: 120,
              deadline: DateTime(2026, 3, 6)),
        ],
        existing: [
          ExistingBlock(
              id: 'b1',
              itemId: 'a',
              title: 'Estudo',
              state: BlockState.perdido,
              interval: TimeInterval(
                  DateTime(2026, 3, 2, 8), DateTime(2026, 3, 2, 9))),
          ExistingBlock(
              id: 'b2',
              itemId: 'a',
              title: 'Estudo',
              interval: TimeInterval(
                  DateTime(2026, 3, 3, 8), DateTime(2026, 3, 3, 9))),
        ],
        fixedBusy: const [],
        availability: morning,
        now: DateTime(2026, 3, 2, 10),
      );
      expect(r.unchanged.single.id, 'b2');
      expect(r.added.single.interval.minutes, 60);
      expect(r.moved, isEmpty);
      expect(r.removed, isEmpty);
      expect(r.hasChanges, isTrue);
    });

    test('novo compromisso fixo força a mudança de um bloco', () {
      final r = const Replanner(prefs).replan(
        items: [
          PlanningItem(
              id: 'a',
              title: 'Estudo',
              remainingMinutes: 60,
              deadline: DateTime(2026, 3, 6)),
        ],
        existing: [
          ExistingBlock(
              id: 'b2',
              itemId: 'a',
              title: 'Estudo',
              interval: TimeInterval(
                  DateTime(2026, 3, 3, 8), DateTime(2026, 3, 3, 9))),
        ],
        fixedBusy: [
          TimeInterval(DateTime(2026, 3, 3, 8), DateTime(2026, 3, 3, 10)),
        ],
        availability: morning,
        now: DateTime(2026, 3, 2, 10),
      );
      expect(r.moved.single.from.id, 'b2');
      expect(
          r.moved.single.to.interval.overlaps(TimeInterval(
              DateTime(2026, 3, 3, 8), DateTime(2026, 3, 3, 10))),
          isFalse);
      expect(r.justification, isNotEmpty);
    });
  });
}
