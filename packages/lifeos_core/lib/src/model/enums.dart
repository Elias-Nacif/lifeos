/// Áreas da vida. Os nomes (`name`) são persistidos no banco: NÃO renomear
/// valores existentes; apenas acrescentar novos.
enum LifeArea {
  faculdade('Faculdade', 0xFF2F6FDE),
  trabalho('Trabalho', 0xFF6B7280),
  igreja('Igreja', 0xFF2E9E5B),
  devocional('Devocional', 0xFF7C4DCC),
  pessoal('Vida pessoal', 0xFFC4673F),
  exercicios('Exercícios', 0xFFF08A24),
  financas('Finanças', 0xFFC9A227);

  const LifeArea(this.label, this.colorValue);

  final String label;

  /// Cor ARGB fixa da categoria (consistente em todo o app).
  final int colorValue;

  static LifeArea fromName(String? name, {LifeArea fallback = LifeArea.pessoal}) =>
      LifeArea.values.firstWhere((a) => a.name == name, orElse: () => fallback);
}

enum Priority {
  baixa('Baixa', 1),
  normal('Normal', 2),
  alta('Alta', 3),
  urgente('Urgente', 4);

  const Priority(this.label, this.weight);
  final String label;
  final int weight;

  static Priority fromName(String? name) => Priority.values
      .firstWhere((p) => p.name == name, orElse: () => Priority.normal);
}

enum TaskStatus {
  naoIniciada('Não iniciada'),
  emAndamento('Em andamento'),
  concluida('Concluída'),
  pausada('Pausada'),
  cancelada('Cancelada'),
  atrasada('Atrasada');

  const TaskStatus(this.label);
  final String label;

  bool get isClosed => this == concluida || this == cancelada;

  static TaskStatus fromName(String? name) => TaskStatus.values
      .firstWhere((s) => s.name == name, orElse: () => TaskStatus.naoIniciada);
}

/// Status de um compromisso no calendário.
enum EventStatus {
  confirmado('Confirmado'),
  tentativo('A confirmar'),
  cancelado('Cancelado'),
  realizado('Realizado');

  const EventStatus(this.label);
  final String label;

  /// Apenas compromissos confirmados ocupam a agenda para o planejador.
  bool get blocksTime => this == confirmado || this == realizado;

  static EventStatus fromName(String? name) => EventStatus.values
      .firstWhere((s) => s.name == name, orElse: () => EventStatus.confirmado);
}

/// Calcula o status efetivo de uma tarefa: "atrasada" é derivado
/// automaticamente quando o prazo expira sem conclusão (não é gravado).
TaskStatus effectiveTaskStatus(
    TaskStatus stored, DateTime? deadline, DateTime now) {
  if (stored.isClosed) return stored;
  if (deadline != null && deadline.isBefore(now)) return TaskStatus.atrasada;
  return stored == TaskStatus.atrasada ? TaskStatus.naoIniciada : stored;
}
