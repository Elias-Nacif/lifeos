import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';

const _uuid = Uuid();

const financeCategories = [
  'Moradia', 'Alimentação', 'Transporte', 'Saúde', 'Educação', 'Lazer',
  'Igreja e doações', 'Contas', 'Salário', 'Bolsa/Estágio', 'Investimentos', 'Outros',
];

/// Módulo financeiro opcional — dados só locais; sem integração bancária.
class FinanceRepository {
  FinanceRepository(this._db);
  final AppDatabase _db;

  Stream<List<FinTransaction>> watchTransactions() => (_db.select(_db.finTransactions)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)]))
      .watch();

  Future<void> saveTransaction({
    String? id,
    required String kind,
    required String description,
    required int amountCents,
    required String category,
    required DateTime date,
    DateTime? dueDate,
    bool paid = true,
    String? recurringId,
  }) async {
    if (description.trim().isEmpty) throw ArgumentError('Informe a descrição.');
    if (amountCents <= 0) throw ArgumentError('O valor deve ser maior que zero.');
    await _db.into(_db.finTransactions).insertOnConflictUpdate(
          FinTransactionsCompanion.insert(
            id: id ?? _uuid.v4(),
            kind: kind,
            description: description.trim(),
            amountCents: amountCents,
            category: Value(category),
            date: date,
            dueDate: Value(dueDate),
            paid: Value(paid),
            recurringId: Value(recurringId),
            createdAt: DateTime.now(),
          ),
        );
  }

  Future<void> setPaid(String id, bool paid) =>
      (_db.update(_db.finTransactions)..where((t) => t.id.equals(id)))
          .write(FinTransactionsCompanion(paid: Value(paid)));

  Future<void> deleteTransaction(String id) =>
      (_db.update(_db.finTransactions)..where((t) => t.id.equals(id)))
          .write(FinTransactionsCompanion(deletedAt: Value(DateTime.now())));

  Stream<List<FinRecurring>> watchRecurring() =>
      (_db.select(_db.finRecurrings)..orderBy([(r) => OrderingTerm(expression: r.dayOfMonth)]))
          .watch();

  Future<void> saveRecurring({
    String? id,
    required String kind,
    required String description,
    required int amountCents,
    required String category,
    required int dayOfMonth,
    bool active = true,
  }) async {
    if (description.trim().isEmpty) throw ArgumentError('Informe a descrição.');
    if (amountCents <= 0) throw ArgumentError('O valor deve ser maior que zero.');
    await _db.into(_db.finRecurrings).insertOnConflictUpdate(FinRecurringsCompanion.insert(
          id: id ?? _uuid.v4(),
          kind: kind,
          description: description.trim(),
          amountCents: amountCents,
          category: Value(category),
          dayOfMonth: Value(dayOfMonth.clamp(1, 31)),
          active: Value(active),
          createdAt: DateTime.now(),
        ));
  }

  Future<void> deleteRecurring(String id) =>
      (_db.delete(_db.finRecurrings)..where((r) => r.id.equals(id))).go();

  /// Cria os lançamentos do mês para as contas recorrentes ativas que ainda
  /// não foram lançadas (vencimento no dia configurado). Devolve a quantidade.
  Future<int> generateMonth(int year, int month) async {
    final start = DateTime(year, month);
    final end = DateTime(year, month + 1);
    final recurring = await (_db.select(_db.finRecurrings)..where((r) => r.active.equals(true))).get();
    final existing = await (_db.select(_db.finTransactions)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.recurringId.isNotNull() &
              t.date.isBiggerOrEqualValue(start) &
              t.date.isSmallerThanValue(end)))
        .get();
    final done = existing.map((t) => t.recurringId).toSet();
    var created = 0;
    for (final r in recurring) {
      if (done.contains(r.id)) continue;
      final day = r.dayOfMonth.clamp(1, daysInMonth(year, month));
      final due = DateTime(year, month, day);
      await saveTransaction(
        kind: r.kind,
        description: r.description,
        amountCents: r.amountCents,
        category: r.category,
        date: due,
        dueDate: due,
        paid: false,
        recurringId: r.id,
      );
      created++;
    }
    return created;
  }

  Stream<List<FinGoal>> watchGoals() => _db.select(_db.finGoals).watch();

  Future<void> saveGoal({String? id, required String name, required int targetCents,
      int savedCents = 0, DateTime? deadline}) async {
    if (name.trim().isEmpty) throw ArgumentError('Informe o nome da meta.');
    if (targetCents <= 0) throw ArgumentError('O valor da meta deve ser positivo.');
    await _db.into(_db.finGoals).insertOnConflictUpdate(FinGoalsCompanion.insert(
          id: id ?? _uuid.v4(),
          name: name.trim(),
          targetCents: targetCents,
          savedCents: Value(savedCents),
          deadline: Value(deadline),
          createdAt: DateTime.now(),
        ));
  }

  Future<void> addToGoal(String id, int cents) => _db.customUpdate(
        'UPDATE fin_goals SET saved_cents = MAX(0, saved_cents + ?) WHERE id = ?',
        variables: [Variable.withInt(cents), Variable.withString(id)],
        updates: {_db.finGoals},
      );

  Future<void> deleteGoal(String id) =>
      (_db.delete(_db.finGoals)..where((g) => g.id.equals(id))).go();
}

String formatMoney(int cents) {
  final neg = cents < 0;
  final abs = cents.abs();
  final reais = abs ~/ 100;
  final cent = (abs % 100).toString().padLeft(2, '0');
  final s = reais.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return '${neg ? '−' : ''}R\$ $buf,$cent';
}

/// "1.234,56" ou "1234.56" → centavos. `null` se inválido.
int? parseMoney(String raw) {
  var s = raw.trim().replaceAll('R\$', '').replaceAll(' ', '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  }
  final v = double.tryParse(s);
  if (v == null || v < 0) return null;
  return (v * 100).round();
}
