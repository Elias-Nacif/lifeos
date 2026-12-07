import '../time/date_utils.dart';

enum InviteStatus {
  recebido('Recebido'),
  pendente('Pendente'),
  confirmado('Confirmado'),
  recusado('Recusado'),
  cancelado('Cancelado');

  const InviteStatus(this.label);
  final String label;

  /// Convites só entram na agenda como compromisso quando confirmados.
  bool get blocksCalendar => this == confirmado;

  /// Convites ainda abertos geram lembretes e alertas de possível conflito.
  bool get isOpen => this == recebido || this == pendente;
}

class InvitePolicy {
  const InvitePolicy({
    this.firstReminderNextDay = true,
    this.reminderTime = const LocalTime(9),
    this.firstReminderDelay = const Duration(hours: 24),
    this.repeatEvery = const Duration(days: 1),
    this.maxReminders = 5,
  });

  /// Padrão pedido: lembrete no dia seguinte ao recebimento, em [reminderTime].
  final bool firstReminderNextDay;
  final LocalTime reminderTime;

  /// Usado quando [firstReminderNextDay] é falso.
  final Duration firstReminderDelay;
  final Duration repeatEvery;
  final int maxReminders;
}

class InviteRules {
  const InviteRules._();

  static const _transitions = <InviteStatus, Set<InviteStatus>>{
    InviteStatus.recebido: {
      InviteStatus.pendente,
      InviteStatus.confirmado,
      InviteStatus.recusado,
      InviteStatus.cancelado,
    },
    InviteStatus.pendente: {
      InviteStatus.confirmado,
      InviteStatus.recusado,
      InviteStatus.cancelado,
    },
    InviteStatus.confirmado: {InviteStatus.recusado, InviteStatus.cancelado},
    InviteStatus.recusado: {InviteStatus.pendente, InviteStatus.confirmado},
    InviteStatus.cancelado: {},
  };

  static bool canTransition(InviteStatus from, InviteStatus to) =>
      _transitions[from]!.contains(to);

  /// Próximo lembrete de um convite aberto, ou `null` se não houver.
  static DateTime? nextReminder({
    required InviteStatus status,
    required DateTime receivedAt,
    required DateTime eventStart,
    required int remindersSent,
    DateTime? lastReminderAt,
    InvitePolicy policy = const InvitePolicy(),
  }) {
    if (!status.isOpen) return null;
    if (remindersSent >= policy.maxReminders) return null;
    final DateTime next;
    if (remindersSent == 0 || lastReminderAt == null) {
      next = policy.firstReminderNextDay
          ? policy.reminderTime.on(addDays(dateOnly(receivedAt), 1))
          : receivedAt.add(policy.firstReminderDelay);
    } else {
      next = lastReminderAt.add(policy.repeatEvery);
    }
    if (!next.isBefore(eventStart)) return null;
    return next;
  }
}
