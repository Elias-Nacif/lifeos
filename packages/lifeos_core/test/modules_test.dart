import 'package:lifeos_core/lifeos_core.dart';
import 'package:test/test.dart';

void main() {
  group('Notas', () {
    test('soma de pontos (UFMG)', () {
      final s = GradeCalculator.summarize(GradingScheme.ufmg, const [
        Assessment(id: 'p1', title: 'Prova 1', maxScore: 30, score: 24),
        Assessment(id: 'p2', title: 'Prova 2', maxScore: 30, score: 18),
        Assessment(id: 'tf', title: 'Trabalho final', maxScore: 40),
      ]);
      expect(s.accumulated, closeTo(42, 1e-9));
      expect(s.currentAverage, closeTo(70, 1e-9));
      expect(s.neededFractionOnRemaining, closeTo(0.45, 1e-9));
      // 45% de 40 pontos = 18 pontos no trabalho final.
      expect(s.neededFractionOnRemaining! * 40, closeTo(18, 1e-9));
      expect(s.projectedFinal, closeTo(70, 1e-9));
      expect(s.guaranteedPass, isFalse);
      expect(s.impossibleToPass, isFalse);
    });

    test('média ponderada na escala 0–10', () {
      final s = GradeCalculator.summarize(
        const GradingScheme(
            method: GradingMethod.weightedAverage,
            passingGrade: 6,
            scaleMax: 10),
        const [
          Assessment(id: 'p1', title: 'P1', maxScore: 10, weight: 2, score: 6),
          Assessment(id: 'p2', title: 'P2', maxScore: 10, weight: 3, score: 8),
          Assessment(id: 'p3', title: 'P3', maxScore: 10, weight: 5),
        ],
      );
      expect(s.accumulated, closeTo(3.6, 1e-9));
      expect(s.neededScoreOnRemainingScale, closeTo(4.8, 1e-9));
    });

    test('média aritmética ignora pesos', () {
      final s = GradeCalculator.summarize(
        const GradingScheme(
            method: GradingMethod.arithmeticMean, passingGrade: 6, scaleMax: 10),
        const [
          Assessment(id: 'a', title: 'A', maxScore: 10, weight: 9, score: 10),
          Assessment(id: 'b', title: 'B', maxScore: 10, weight: 1, score: 4),
        ],
      );
      expect(s.accumulated, closeTo(7, 1e-9));
      expect(s.guaranteedPass, isTrue);
    });

    test('aprovação impossível', () {
      final s = GradeCalculator.summarize(GradingScheme.ufmg, const [
        Assessment(id: 'a', title: 'A', maxScore: 50, score: 5),
        Assessment(id: 'b', title: 'B', maxScore: 50),
      ]);
      expect(s.maxReachable, closeTo(55, 1e-9));
      expect(s.impossibleToPass, isTrue);
    });
  });

  group('Frequência', () {
    test('limite de faltas com 75%', () {
      final s = AttendanceCalculator.summarize(
        totalUnits: 60,
        records: [
          for (var i = 0; i < 10; i++)
            const AttendanceRecord(AttendanceStatus.ausente),
          for (var i = 0; i < 4; i++)
            const AttendanceRecord(AttendanceStatus.justificada),
          for (var i = 0; i < 20; i++)
            const AttendanceRecord(AttendanceStatus.presente),
        ],
      );
      expect(s.maxAllowedAbsences, 15);
      expect(s.countedAbsences, 14);
      expect(s.remainingAllowedAbsences, 1);
      expect(s.atRisk, isTrue);
      expect(s.exceeded, isFalse);
    });

    test('falta justificada pode contar como presença', () {
      final s = AttendanceCalculator.summarize(
        totalUnits: 60,
        justifiedCountsAsPresence: true,
        records: const [
          AttendanceRecord(AttendanceStatus.justificada, units: 2),
        ],
      );
      expect(s.countedAbsences, 0);
    });
  });

  group('Ponto e contratos', () {
    final day = DateTime(2026, 3, 2);
    Punch p(String id, int h, int m, PunchType t) =>
        Punch(id: id, at: DateTime(2026, 3, 2, h, m), type: t);
    final punches = [
      p('1', 8, 0, PunchType.entrada),
      p('2', 12, 0, PunchType.saidaIntervalo),
      p('3', 13, 0, PunchType.retornoIntervalo),
      p('4', 17, 30, PunchType.saida),
    ];

    test('jornada com intervalo', () {
      final w = TimeClock.computeDay(day, punches);
      expect(w.workedMinutes, 510);
      expect(w.breakMinutes, 60);
      expect(w.issues, isEmpty);
    });

    test('próxima batida esperada', () {
      expect(TimeClock.nextExpected(const []), PunchType.entrada);
      expect(TimeClock.nextExpected(punches.take(1).toList()),
          PunchType.saidaIntervalo);
      expect(TimeClock.nextExpected(punches.take(3).toList()), PunchType.saida);
    });

    test('expediente aberto conta até agora', () {
      final w = TimeClock.computeDay(day, punches.take(1).toList(),
          now: DateTime(2026, 3, 2, 9, 30));
      expect(w.workedMinutes, 90);
      expect(w.openSince, DateTime(2026, 3, 2, 8));
    });

    final contracts = [
      WorkContract(
        id: 'estagio',
        name: 'Estágio',
        type: 'Estágio',
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 3, 15),
        weeklyMinutes: 1800,
        dailyExpectedMinutes: const {1: 360, 2: 360, 3: 360, 4: 360, 5: 360},
      ),
      WorkContract(
        id: 'efetivo',
        name: 'Efetivação',
        type: 'CLT',
        startDate: DateTime(2026, 3, 16),
        weeklyMinutes: 2400,
        dailyExpectedMinutes: const {1: 480, 2: 480, 3: 480, 4: 480, 5: 480},
      ),
    ];

    test('troca de contrato preserva o histórico', () {
      expect(WorkLedger.contractOn(contracts, DateTime(2026, 3, 13))!.id,
          'estagio');
      expect(WorkLedger.contractOn(contracts, DateTime(2026, 3, 16))!.id,
          'efetivo');
      expect(WorkLedger.expectedOn(contracts, DateTime(2026, 3, 13), null), 360);
      expect(WorkLedger.expectedOn(contracts, DateTime(2026, 3, 16), null), 480);
    });

    test('saldo com feriado', () {
      final s = WorkLedger.summarize(
        contracts: contracts,
        punches: punches,
        exceptions: [
          WorkException(date: DateTime(2026, 3, 3), kind: WorkExceptionKind.feriado),
        ],
        from: DateTime(2026, 3, 2),
        to: DateTime(2026, 3, 3),
      );
      expect(s.expectedMinutes, 360);
      expect(s.workedMinutes, 510);
      expect(s.overtimeMinutes, 150);
      expect(s.balanceMinutes, 150);
      expect(s.averageEntry, const LocalTime(8));
      expect(s.averageExit, const LocalTime(17, 30));
    });
  });

  group('Oração', () {
    test('sete pessoas 1×/semana → uma por dia', () {
      final d = PrayerDistributor.distribute([
        for (var i = 0; i < 7; i++) PrayerSubject(id: 'p$i', name: 'Pessoa $i'),
      ]);
      expect(d.values.every((l) => l.length == 1), isTrue);
    });

    test('frequência e dias fixos', () {
      final d = PrayerDistributor.distribute(const [
        PrayerSubject(id: 'fam', name: 'Família', timesPerWeek: 3),
        PrayerSubject(id: 'pastor', name: 'Pastor', fixedWeekdays: {7}),
        PrayerSubject(id: 'amigo', name: 'Amigo', timesPerWeek: 2),
      ]);
      int count(String id) => d.values.where((l) => l.contains(id)).length;
      expect(count('fam'), 3);
      expect(count('amigo'), 2);
      expect(d[7], contains('pastor'));
      final total = d.values.fold<int>(0, (s, l) => s + l.length);
      expect(total, 6);
    });
  });

  group('Convites', () {
    final received = DateTime(2026, 3, 2, 15);
    final event = DateTime(2026, 3, 10, 19);

    test('primeiro lembrete no dia seguinte', () {
      expect(
          InviteRules.nextReminder(
              status: InviteStatus.recebido,
              receivedAt: received,
              eventStart: event,
              remindersSent: 0),
          DateTime(2026, 3, 3, 9));
    });

    test('repete enquanto pendente', () {
      expect(
          InviteRules.nextReminder(
              status: InviteStatus.pendente,
              receivedAt: received,
              eventStart: event,
              remindersSent: 1,
              lastReminderAt: DateTime(2026, 3, 3, 9)),
          DateTime(2026, 3, 4, 9));
    });

    test('confirmado não gera lembrete e bloqueia agenda', () {
      expect(
          InviteRules.nextReminder(
              status: InviteStatus.confirmado,
              receivedAt: received,
              eventStart: event,
              remindersSent: 0),
          isNull);
      expect(InviteStatus.confirmado.blocksCalendar, isTrue);
      expect(InviteStatus.pendente.blocksCalendar, isFalse);
    });

    test('sem lembrete depois do evento', () {
      expect(
          InviteRules.nextReminder(
              status: InviteStatus.pendente,
              receivedAt: received,
              eventStart: DateTime(2026, 3, 3, 8),
              remindersSent: 0),
          isNull);
    });

    test('transições', () {
      expect(InviteRules.canTransition(
          InviteStatus.recebido, InviteStatus.confirmado), isTrue);
      expect(InviteRules.canTransition(
          InviteStatus.cancelado, InviteStatus.confirmado), isFalse);
    });
  });
}
