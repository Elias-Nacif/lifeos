import 'package:lifeos_core/lifeos_core.dart';
import 'package:test/test.dart';

void main() {
  // 02/03/2026 é uma segunda-feira.
  final mon = DateTime(2026, 3, 2, 8);

  group('RecurrenceRule', () {
    test('diária com quantidade', () {
      final occ = RecurrenceRule.daily(count: 5).occurrences(mon).toList();
      expect(occ.length, 5);
      expect(occ.last, DateTime(2026, 3, 6, 8));
    });

    test('diária com data de término inclusiva', () {
      final occ = RecurrenceRule.daily(until: DateTime(2026, 3, 4))
          .occurrences(mon)
          .toList();
      expect(occ, [
        DateTime(2026, 3, 2, 8),
        DateTime(2026, 3, 3, 8),
        DateTime(2026, 3, 4, 8),
      ]);
    });

    test('semanal em dias específicos começando no meio da semana', () {
      final start = DateTime(2026, 3, 4, 10); // quarta
      final occ = RecurrenceRule.weekly(
              weekdays: {DateTime.monday, DateTime.wednesday, DateTime.friday},
              count: 4)
          .occurrences(start)
          .toList();
      expect(occ, [
        DateTime(2026, 3, 4, 10),
        DateTime(2026, 3, 6, 10),
        DateTime(2026, 3, 9, 10),
        DateTime(2026, 3, 11, 10),
      ]);
    });

    test('quinzenal', () {
      final occ = RecurrenceRule.biweekly(count: 3).occurrences(mon).toList();
      expect(occ, [
        DateTime(2026, 3, 2, 8),
        DateTime(2026, 3, 16, 8),
        DateTime(2026, 3, 30, 8),
      ]);
    });

    test('mensal no dia 31 pula meses sem esse dia', () {
      final occ = RecurrenceRule.monthly(count: 4)
          .occurrences(DateTime(2026, 1, 31, 9))
          .toList();
      expect(occ.map((d) => d.month).toList(), [1, 3, 5, 7]);
    });

    test('anual em 29/02 só em anos bissextos', () {
      final occ = RecurrenceRule.yearly(count: 2)
          .occurrences(DateTime(2028, 2, 29))
          .toList();
      expect(occ, [DateTime(2028, 2, 29), DateTime(2032, 2, 29)]);
    });

    test('ocorrências que intersectam uma janela', () {
      final rule = RecurrenceRule.weekly();
      final occ = rule.occurrencesOverlapping(mon, const Duration(hours: 2),
          DateTime(2026, 3, 9, 9), DateTime(2026, 3, 9, 12));
      expect(occ, [DateTime(2026, 3, 9, 8)]);
    });

    test('dividir série ("esta e as seguintes") preserva a contagem', () {
      final rule = RecurrenceRule.daily(count: 10);
      final split = DateTime(2026, 3, 5, 8);
      final before = rule.truncatedBefore(mon, split)!;
      final after = rule.remainderFrom(mon, split);
      expect(before.occurrences(mon).length, 3);
      expect(after.occurrences(split).length, 7);
    });

    test('serialização JSON ida e volta', () {
      final rule = RecurrenceRule.weekly(
          weekdays: {1, 3}, interval: 2, until: DateTime(2026, 12, 1));
      expect(RecurrenceRule.fromJson(rule.toJson()), rule);
      expect(rule.describe(), startsWith('Quinzenal (Seg, Qua)'));
    });
  });

  group('SeriesExpander', () {
    final rule = RecurrenceRule.daily(count: 5);
    final start = mon;
    final end = DateTime(2026, 3, 2, 9);

    test('exclusão de uma única ocorrência', () {
      final occ = SeriesExpander.expand(
        start: start,
        end: end,
        rule: rule,
        exceptions: [
          OccurrenceException(
              originalStart: DateTime(2026, 3, 3, 8), cancelled: true)
        ],
        from: DateTime(2026, 3, 1),
        to: DateTime(2026, 3, 10),
      );
      expect(occ.length, 4);
      expect(occ.any((o) => o.originalStart == DateTime(2026, 3, 3, 8)),
          isFalse);
    });

    test('ocorrência movida para fora e para dentro da janela', () {
      final ex = OccurrenceException(
        originalStart: DateTime(2026, 3, 6, 8),
        newStart: DateTime(2026, 3, 2, 14),
        newEnd: DateTime(2026, 3, 2, 15),
      );
      final day2 = SeriesExpander.expand(
          start: start,
          end: end,
          rule: rule,
          exceptions: [ex],
          from: DateTime(2026, 3, 2),
          to: DateTime(2026, 3, 3));
      expect(day2.length, 2);
      expect(day2.last.interval.start, DateTime(2026, 3, 2, 14));
      expect(day2.last.isException, isTrue);

      final day6 = SeriesExpander.expand(
          start: start,
          end: end,
          rule: rule,
          exceptions: [ex],
          from: DateTime(2026, 3, 6),
          to: DateTime(2026, 3, 7));
      expect(day6, isEmpty);
    });

    test('evento único', () {
      final occ = SeriesExpander.expand(
          start: start,
          end: end,
          from: DateTime(2026, 3, 2),
          to: DateTime(2026, 3, 3));
      expect(occ.single.interval, TimeInterval(start, end));
    });
  });

  group('ConflictDetector', () {
    ScheduledItem item(String id, int h1, int h2, {bool tentative = false}) =>
        ScheduledItem(
            id: id,
            title: id,
            tentative: tentative,
            interval: TimeInterval(
                DateTime(2026, 3, 2, h1), DateTime(2026, 3, 2, h2)));

    test('intervalos que se tocam não conflitam', () {
      expect(ConflictDetector.against(item('a', 8, 10), [item('b', 10, 11)]),
          isEmpty);
    });

    test('detecta sobreposição e marca itens tentativos', () {
      final c = ConflictDetector.against(
          item('a', 8, 10), [item('b', 9, 11, tentative: true)]);
      expect(c.single.overlap.minutes, 60);
      expect(c.single.involvesTentative, isTrue);
    });

    test('todos os pares', () {
      final c = ConflictDetector.allPairs(
          [item('a', 8, 12), item('b', 9, 10), item('c', 11, 13), item('d', 13, 14)]);
      expect(c.length, 2);
    });
  });

  group('Disponibilidade e horários livres', () {
    test('subtrai ocupados e aplica margem', () {
      final free = FreeTimeCalculator.freeSlots(
        availability:
            WeeklyAvailability.uniform(const LocalTime(8), const LocalTime(12)),
        busy: [TimeInterval(DateTime(2026, 3, 2, 9), DateTime(2026, 3, 2, 10))],
        from: DateTime(2026, 3, 2),
        to: DateTime(2026, 3, 3),
        bufferAroundBusy: const Duration(minutes: 15),
      );
      expect(free, [
        TimeInterval(DateTime(2026, 3, 2, 8), DateTime(2026, 3, 2, 8, 45)),
        TimeInterval(DateTime(2026, 3, 2, 10, 15), DateTime(2026, 3, 2, 12)),
      ]);
    });

    test('janela até 24:00', () {
      final a = WeeklyAvailability.uniform(const LocalTime(22), const LocalTime(24));
      final w = a.windowsBetween(DateTime(2026, 3, 2), DateTime(2026, 3, 3));
      expect(w.single.minutes, 120);
    });

    test('JSON ida e volta', () {
      final a = WeeklyAvailability.defaults;
      final b = WeeklyAvailability.fromJson(a.toJson());
      expect(b.weeklyMinutes(), a.weeklyMinutes());
    });
  });

  group('Status de tarefa', () {
    test('atrasada é derivada do prazo', () {
      final now = DateTime(2026, 3, 2, 12);
      expect(
          effectiveTaskStatus(
              TaskStatus.emAndamento, DateTime(2026, 3, 1), now),
          TaskStatus.atrasada);
      expect(
          effectiveTaskStatus(TaskStatus.concluida, DateTime(2026, 3, 1), now),
          TaskStatus.concluida);
    });
  });
}
