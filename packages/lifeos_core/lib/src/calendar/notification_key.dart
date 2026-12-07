/// Chave determinística de notificação, usada para NUNCA disparar a mesma
/// notificação duas vezes (persistida na tabela de notificações enviadas).
String notificationKey({
  required String sourceType,
  required String sourceId,
  required DateTime occurrenceStart,
  required int minutesBefore,
}) =>
    '$sourceType:$sourceId:${occurrenceStart.toIso8601String()}:$minutesBefore';
