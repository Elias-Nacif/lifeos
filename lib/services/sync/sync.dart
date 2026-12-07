/// Arquitetura de sincronização desacoplada (seção 17.3–17.4).
///
/// O LifeOS é offline-first: a sincronização é OPCIONAL e só funciona depois
/// que o usuário escolhe um provedor e consente explicitamente. Nenhum
/// provedor está ativo nesta versão; esta camada define o contrato para que
/// provedores futuros (pasta sincronizada do OneDrive/Google Drive, servidor
/// próprio etc.) possam ser adicionados sem mudar o restante do app.
///
/// Bases já existentes no banco:
/// * IDs estáveis (UUID) em todas as entidades;
/// * `updated_at` e exclusão lógica (`deleted_at`);
/// * tabela `change_log` (alterações locais pendentes, com `synced`).
library;

/// Uma alteração de uma linha, pronta para ser enviada a outro dispositivo.
class ChangeRecord {
  const ChangeRecord({
    required this.entity,
    required this.entityId,
    required this.op,
    required this.at,
    required this.deviceId,
    this.row,
  });

  final String entity;
  final String entityId;

  /// insert | update | delete
  final String op;
  final DateTime at;
  final String deviceId;

  /// Conteúdo completo da linha (para insert/update).
  final Map<String, Object?>? row;

  Map<String, Object?> toJson() => {
        'entity': entity,
        'entityId': entityId,
        'op': op,
        'at': at.toUtc().toIso8601String(),
        'deviceId': deviceId,
        if (row != null) 'row': row,
      };

  factory ChangeRecord.fromJson(Map<String, Object?> j) => ChangeRecord(
        entity: j['entity']! as String,
        entityId: j['entityId']! as String,
        op: j['op']! as String,
        at: DateTime.parse(j['at']! as String),
        deviceId: j['deviceId']! as String,
        row: (j['row'] as Map<String, Object?>?),
      );
}

/// Provedor de sincronização (implementações futuras).
abstract class SyncTarget {
  String get name;

  /// Envia alterações locais. Deve ser idempotente.
  Future<void> push(List<ChangeRecord> changes);

  /// Recebe alterações de outros dispositivos posteriores a [since].
  Future<List<ChangeRecord>> pull(DateTime? since);
}

enum ConflictWinner { local, remote }

/// Regras explícitas de resolução de conflitos — nunca sobrescrever dados
/// sem regra (seção 17.4):
/// 1. Exclusão vence edição feita ANTES dela; edição feita DEPOIS da exclusão
///    restaura o registro.
/// 2. Entre duas edições, vence a de `at` mais recente (relógio UTC).
/// 3. Empate exato: vence o dispositivo de `deviceId` lexicograficamente
///    maior (determinístico em todos os dispositivos).
class ConflictPolicy {
  const ConflictPolicy();

  ConflictWinner resolve(ChangeRecord local, ChangeRecord remote) {
    final c = local.at.compareTo(remote.at);
    if (c != 0) return c > 0 ? ConflictWinner.local : ConflictWinner.remote;
    return local.deviceId.compareTo(remote.deviceId) >= 0
        ? ConflictWinner.local
        : ConflictWinner.remote;
  }
}
