import 'package:sqflite/sqflite.dart';

import '../core/dates.dart';
import 'database.dart';
import 'models.dart';

class Totals {
  const Totals({this.income = 0, this.expense = 0, this.count = 0});
  final int income;
  final int expense;
  final int count;
  int get net => income - expense;
}

class CategoryTotal {
  const CategoryTotal(this.categoryId, this.total, this.count);
  final int? categoryId;
  final int total;
  final int count;
}

class PeriodTotals {
  const PeriodTotals(this.key, this.income, this.expense);

  /// yyyyMMdd for daily rows, yyyyMM for monthly rows.
  final int key;
  final int income;
  final int expense;
}

/// All SQL lives here. Screens never touch the database directly.
class FinanceRepository {
  FinanceRepository(this.database);

  final AppDatabase database;
  Database get db => database.db;

  static const _sumCols = '''
    COALESCE(SUM(CASE WHEN type = 'income' THEN amount END), 0) AS income,
    COALESCE(SUM(CASE WHEN type = 'expense' THEN amount END), 0) AS expense''';

  // ---------------------------------------------------------------- accounts

  Future<List<Account>> accounts() async => (await db.query(
    'accounts',
    orderBy: 'archived, sort_order, id',
  )).map(Account.fromMap).toList();

  Future<int> saveAccount(Account a) async {
    if (a.id == null) {
      final map = a.toMap()..remove('id');
      return db.insert('accounts', map);
    }
    await db.update('accounts', a.toMap(), where: 'id = ?', whereArgs: [a.id]);
    return a.id!;
  }

  /// Deletes an account and (via cascade) its transactions. If [moveTo] is
  /// given, transactions are moved there first.
  Future<void> deleteAccount(int id, {int? moveTo}) async {
    await db.transaction((txn) async {
      if (moveTo != null) {
        await txn.update(
          'transactions',
          {'account_id': moveTo},
          where: 'account_id = ?',
          whereArgs: [id],
        );
        await txn.update(
          'transactions',
          {'to_account_id': moveTo},
          where: 'to_account_id = ?',
          whereArgs: [id],
        );
        // A transfer from an account to itself is meaningless.
        await txn.delete(
          'transactions',
          where: "type = 'transfer' AND account_id = to_account_id",
        );
        await txn.update(
          'recurring',
          {'account_id': moveTo},
          where: 'account_id = ?',
          whereArgs: [id],
        );
        await txn.update(
          'recurring',
          {'to_account_id': moveTo},
          where: 'to_account_id = ?',
          whereArgs: [id],
        );
        await txn.delete(
          'recurring',
          where: "type = 'transfer' AND account_id = to_account_id",
        );
      }
      await txn.delete('accounts', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Recurring rules that use the account (as source or transfer target).
  /// Deleting the account without moving them would cascade-delete them.
  Future<int> accountRecurringCount(int id) async =>
      Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COUNT(*) FROM recurring WHERE account_id = ? OR to_account_id = ?',
          [id, id],
        ),
      ) ??
      0;

  Future<int> accountTxnCount(int id) async =>
      Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COUNT(*) FROM transactions WHERE account_id = ? OR to_account_id = ?',
          [id, id],
        ),
      ) ??
      0;

  /// Current balance per account (initial balance + all movements).
  Future<Map<int, int>> accountBalances() async {
    final rows = await db.rawQuery('''
      SELECT a.id AS id, a.initial_balance + COALESCE((
        SELECT SUM(CASE
          WHEN t.type = 'income' AND t.account_id = a.id THEN t.amount
          WHEN t.type = 'expense' AND t.account_id = a.id THEN -t.amount
          WHEN t.type = 'transfer' AND t.account_id = a.id THEN -t.amount
          WHEN t.type = 'transfer' AND t.to_account_id = a.id THEN t.amount
          ELSE 0 END)
        FROM transactions t
        WHERE t.account_id = a.id OR t.to_account_id = a.id), 0) AS balance
      FROM accounts a''');
    return {
      for (final r in rows) r['id'] as int: (r['balance'] as num).toInt(),
    };
  }

  // -------------------------------------------------------------- categories

  Future<List<TxCategory>> categories() async => (await db.query(
    'categories',
    orderBy: 'type, archived, sort_order, id',
  )).map(TxCategory.fromMap).toList();

  Future<int> saveCategory(TxCategory c) async {
    if (c.id == null) {
      final map = c.toMap()..remove('id');
      return db.insert('categories', map);
    }
    await db.transaction((txn) async {
      await txn.update(
        'categories',
        c.toMap(),
        where: 'id = ?',
        whereArgs: [c.id],
      );
      // Keep children in the parent's color family when the parent changes.
      if (c.parentId == null) {
        await txn.update(
          'categories',
          {'type': c.type.name},
          where: 'parent_id = ?',
          whereArgs: [c.id],
        );
      }
    });
    return c.id!;
  }

  Future<int> categoryTxnCount(int id) async =>
      Sqflite.firstIntValue(
        await db.rawQuery(
          '''
      SELECT COUNT(*) FROM transactions WHERE category_id = ?
         OR category_id IN (SELECT id FROM categories WHERE parent_id = ?)''',
          [id, id],
        ),
      ) ??
      0;

  /// Deletes a category (and its children). Transactions are moved to
  /// [moveTo] if given, otherwise they become uncategorised.
  Future<void> deleteCategory(int id, {int? moveTo}) async {
    await db.transaction((txn) async {
      if (moveTo != null) {
        await txn.rawUpdate(
          '''
          UPDATE transactions SET category_id = ?
          WHERE category_id = ?
             OR category_id IN (SELECT id FROM categories WHERE parent_id = ?)''',
          [moveTo, id, id],
        );
        await txn.rawUpdate(
          '''
          UPDATE recurring SET category_id = ?
          WHERE category_id = ?
             OR category_id IN (SELECT id FROM categories WHERE parent_id = ?)''',
          [moveTo, id, id],
        );
      }
      await txn.delete('categories', where: 'parent_id = ?', whereArgs: [id]);
      await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Restores the default category set. Transactions keep their category
  /// when a default with the same name exists, otherwise they move to
  /// "Other". It never orphans existing transactions.
  Future<void> resetCategories() async {
    await db.transaction((txn) async {
      final old = <int, String>{};
      for (final r in await txn.query('categories')) {
        old[r['id'] as int] = '${r['type']}|${r['name']}';
      }
      final usage = await txn.rawQuery(
        'SELECT id, category_id FROM transactions WHERE category_id IS NOT NULL',
      );
      final ruleUsage = await txn.rawQuery(
        'SELECT id, category_id FROM recurring WHERE category_id IS NOT NULL',
      );

      await txn.execute('PRAGMA defer_foreign_keys = ON');
      await txn.update('transactions', {'category_id': null});
      await txn.update('recurring', {'category_id': null});
      await txn.delete('budgets', where: 'category_id IS NOT NULL');
      await txn.delete('categories');
      await AppDatabase.seedDefaults(txn, categoriesOnly: true);

      final fresh = <String, int>{};
      for (final r in await txn.query('categories')) {
        fresh['${r['type']}|${r['name']}'] = r['id'] as int;
      }
      int? remap(int oldId) {
        final key = old[oldId];
        if (key == null) return null;
        return fresh[key] ??
            (key.startsWith('income|')
                ? fresh['income|OtherIncome']
                : fresh['expense|OtherExpense']);
      }

      final batch = txn.batch();
      for (final r in usage) {
        batch.update(
          'transactions',
          {'category_id': remap(r['category_id'] as int)},
          where: 'id = ?',
          whereArgs: [r['id']],
        );
      }
      for (final r in ruleUsage) {
        batch.update(
          'recurring',
          {'category_id': remap(r['category_id'] as int)},
          where: 'id = ?',
          whereArgs: [r['id']],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  // ------------------------------------------------------------ transactions

  Future<int> saveTxn(Txn t) async {
    if (t.id == null) {
      final map = t.toMap()..remove('id');
      return db.insert('transactions', map);
    }
    await db.update(
      'transactions',
      t.toMap(),
      where: 'id = ?',
      whereArgs: [t.id],
    );
    return t.id!;
  }

  Future<void> deleteTxn(int id) =>
      db.delete('transactions', where: 'id = ?', whereArgs: [id]);

  /// Re-inserts previously deleted rows with their original ids (undo).
  Future<void> restoreTxns(List<Txn> txns) async {
    final batch = db.batch();
    for (final t in txns) {
      batch.insert(
        'transactions',
        t.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<Txn?> txn(int id) async {
    final rows = await db.query(
      'transactions',
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : Txn.fromMap(rows.first);
  }

  (String, List<Object?>) _where(TxFilter f, {Set<int>? textCategoryIds}) {
    final clauses = <String>[];
    final args = <Object?>[];
    if (f.range != null) {
      clauses.add('date >= ? AND date < ?');
      args
        ..add(f.range!.start.millisecondsSinceEpoch)
        ..add(f.range!.end.millisecondsSinceEpoch);
    }
    if (f.types.isNotEmpty) {
      clauses.add('type IN (${List.filled(f.types.length, '?').join(',')})');
      args.addAll(f.types.map((t) => t.name));
    }
    if (f.categoryIds.isNotEmpty) {
      clauses.add(
        'category_id IN (${List.filled(f.categoryIds.length, '?').join(',')})',
      );
      args.addAll(f.categoryIds);
    }
    if (f.accountIds.isNotEmpty) {
      final marks = List.filled(f.accountIds.length, '?').join(',');
      clauses.add('(account_id IN ($marks) OR to_account_id IN ($marks))');
      args
        ..addAll(f.accountIds)
        ..addAll(f.accountIds);
    }
    if (f.minAmount != null) {
      clauses.add('amount >= ?');
      args.add(f.minAmount);
    }
    if (f.maxAmount != null) {
      clauses.add('amount <= ?');
      args.add(f.maxAmount);
    }
    final q = f.query.trim();
    if (q.isNotEmpty) {
      final parts = <String>["note LIKE ? ESCAPE '\\'"];
      args.add(
        '%${q.replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_')}%',
      );
      // Amount search: "250" matches 250.00.
      final asNumber = double.tryParse(q.replaceAll(',', ''));
      if (asNumber != null) {
        parts.add('amount = ?');
        args.add((asNumber * 100).round());
      }
      if (textCategoryIds != null && textCategoryIds.isNotEmpty) {
        parts.add(
          'category_id IN (${List.filled(textCategoryIds.length, '?').join(',')})',
        );
        args.addAll(textCategoryIds);
      }
      clauses.add('(${parts.join(' OR ')})');
    }
    return (clauses.isEmpty ? '1 = 1' : clauses.join(' AND '), args);
  }

  /// Paged, filtered list. Newest first.
  Future<List<Txn>> transactions(
    TxFilter f, {
    int limit = 50,
    int offset = 0,
    Set<int>? textCategoryIds,
  }) async {
    final (where, args) = _where(f, textCategoryIds: textCategoryIds);
    final rows = await db.query(
      'transactions',
      where: where,
      whereArgs: args,
      orderBy: 'date DESC, id DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(Txn.fromMap).toList();
  }

  Future<Totals> filteredTotals(TxFilter f, {Set<int>? textCategoryIds}) async {
    final (where, args) = _where(f, textCategoryIds: textCategoryIds);
    final r = (await db.rawQuery(
      'SELECT $_sumCols, COUNT(*) AS n FROM transactions WHERE $where',
      args,
    )).first;
    return Totals(
      income: (r['income'] as num).toInt(),
      expense: (r['expense'] as num).toInt(),
      count: r['n'] as int,
    );
  }

  Future<Totals> totals(DateRange r) => filteredTotals(TxFilter(range: r));

  /// Spending per category. With [rollUp], children are summed into their
  /// parent (for the donut chart); otherwise per leaf category.
  Future<List<CategoryTotal>> categoryTotals(
    DateRange r,
    TxType type, {
    bool rollUp = true,
    int? parentId,
  }) async {
    final group = rollUp
        ? 'COALESCE(c.parent_id, t.category_id)'
        : 't.category_id';
    final parentClause = parentId == null
        ? ''
        : 'AND (c.parent_id = ? OR t.category_id = ?)';
    final rows = await db.rawQuery(
      '''
      SELECT $group AS cid, SUM(t.amount) AS total, COUNT(*) AS n
      FROM transactions t LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.type = ? AND t.date >= ? AND t.date < ? $parentClause
      GROUP BY cid ORDER BY total DESC''',
      [
        type.name,
        r.start.millisecondsSinceEpoch,
        r.end.millisecondsSinceEpoch,
        if (parentId != null) ...[parentId, parentId],
      ],
    );
    return rows
        .map(
          (m) => CategoryTotal(
            m['cid'] as int?,
            (m['total'] as num).toInt(),
            m['n'] as int,
          ),
        )
        .toList();
  }

  Future<List<PeriodTotals>> dailyTotals(
    DateRange r, {
    Set<int>? categoryIds,
  }) async {
    final cat = categoryIds == null || categoryIds.isEmpty
        ? ''
        : 'AND category_id IN (${categoryIds.join(',')})';
    final rows = await db.rawQuery(
      '''
      SELECT day AS k, $_sumCols FROM transactions
      WHERE date >= ? AND date < ? $cat
      GROUP BY day ORDER BY day''',
      [r.start.millisecondsSinceEpoch, r.end.millisecondsSinceEpoch],
    );
    return rows
        .map(
          (m) => PeriodTotals(
            m['k'] as int,
            (m['income'] as num).toInt(),
            (m['expense'] as num).toInt(),
          ),
        )
        .toList();
  }

  Future<List<PeriodTotals>> monthlyTotals(
    DateRange r, {
    Set<int>? categoryIds,
  }) async {
    final cat = categoryIds == null || categoryIds.isEmpty
        ? ''
        : 'AND category_id IN (${categoryIds.join(',')})';
    final rows = await db.rawQuery(
      '''
      SELECT day / 100 AS k, $_sumCols FROM transactions
      WHERE date >= ? AND date < ? $cat
      GROUP BY k ORDER BY k''',
      [r.start.millisecondsSinceEpoch, r.end.millisecondsSinceEpoch],
    );
    return rows
        .map(
          (m) => PeriodTotals(
            m['k'] as int,
            (m['income'] as num).toInt(),
            (m['expense'] as num).toInt(),
          ),
        )
        .toList();
  }

  Future<Txn?> largestExpense(DateRange r) async {
    final rows = await db.query(
      'transactions',
      where: "type = 'expense' AND date >= ? AND date < ?",
      whereArgs: [r.start.millisecondsSinceEpoch, r.end.millisecondsSinceEpoch],
      orderBy: 'amount DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : Txn.fromMap(rows.first);
  }

  Future<DateTime?> firstTxnDate() async {
    final v = Sqflite.firstIntValue(
      await db.rawQuery('SELECT MIN(date) FROM transactions'),
    );
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  /// Recently used notes for autocomplete.
  Future<List<String>> noteSuggestions(String prefix, {int? categoryId}) async {
    final rows = await db.rawQuery(
      '''
      SELECT note, COUNT(*) AS n FROM transactions
      WHERE note != '' AND note LIKE ? ${categoryId == null ? '' : 'AND category_id = ?'}
      GROUP BY note ORDER BY n DESC, MAX(date) DESC LIMIT 5''',
      ['$prefix%', ?categoryId],
    );
    return rows.map((r) => r['note'] as String).toList();
  }

  /// Categories the user picks most often recently (quick picks).
  Future<List<int>> frequentCategories(TxType type, {int limit = 8}) async {
    final since = DateTime.now().subtract(const Duration(days: 90));
    final rows = await db.rawQuery(
      '''
      SELECT category_id AS cid, COUNT(*) AS n FROM transactions
      WHERE type = ? AND category_id IS NOT NULL AND date >= ?
      GROUP BY category_id ORDER BY n DESC LIMIT ?''',
      [type.name, since.millisecondsSinceEpoch, limit],
    );
    return rows.map((r) => r['cid'] as int).toList();
  }

  // ----------------------------------------------------------------- budgets

  Future<List<Budget>> budgets() async => (await db.query(
    'budgets',
    orderBy: 'category_id IS NOT NULL, id',
  )).map(Budget.fromMap).toList();

  Future<int> saveBudget(Budget b) async {
    final map = b.toMap()..remove('id');
    if (b.id == null) {
      return db.insert(
        'budgets',
        map,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await db.update('budgets', map, where: 'id = ?', whereArgs: [b.id]);
    return b.id!;
  }

  Future<void> deleteBudget(int id) =>
      db.delete('budgets', where: 'id = ?', whereArgs: [id]);

  /// Spending against a budget in [r], including child categories.
  Future<int> spentFor(Budget b, DateRange r) async {
    final args = <Object?>[
      r.start.millisecondsSinceEpoch,
      r.end.millisecondsSinceEpoch,
    ];
    var cat = '';
    if (b.categoryId != null) {
      cat = 'AND (category_id = ? OR category_id IN (SELECT id FROM categories WHERE parent_id = ?))';
      args.addAll([b.categoryId, b.categoryId]);
    }
    return Sqflite.firstIntValue(
          await db.rawQuery('''
          SELECT COALESCE(SUM(amount), 0) FROM transactions
          WHERE type = 'expense' AND date >= ? AND date < ? $cat''', args),
        ) ??
        0;
  }

  // --------------------------------------------------------------- recurring

  Future<List<RecurringRule>> recurringRules() async => (await db.query(
    'recurring',
    orderBy: 'active DESC, next_date',
  )).map(RecurringRule.fromMap).toList();

  Future<int> saveRecurring(RecurringRule r) async {
    if (r.id == null) {
      final map = r.toMap()..remove('id');
      return db.insert('recurring', map);
    }
    await db.update('recurring', r.toMap(), where: 'id = ?', whereArgs: [r.id]);
    return r.id!;
  }

  Future<void> deleteRecurring(int id) =>
      db.delete('recurring', where: 'id = ?', whereArgs: [id]);

  /// Creates every transaction that came due up to [now]. Catches up after
  /// the app was closed for a while; capped to avoid runaway loops.
  Future<int> processDueRecurring(DateTime now) async {
    var created = 0;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'recurring',
        where: 'active = 1 AND next_date <= ?',
        whereArgs: [now.millisecondsSinceEpoch],
      );
      for (final row in rows) {
        final rule = RecurringRule.fromMap(row);
        var next = rule.nextDate;
        var guard = 0;
        final batch = txn.batch();
        bool ended() => rule.endDate != null && next.isAfter(rule.endDate!);
        while (!next.isAfter(now) && !ended() && guard < 1000) {
          batch.insert('transactions', rule.toTxn(next).toMap()..remove('id'));
          next = rule.occurrenceAfter(next);
          guard++;
        }
        created += guard;
        batch.update(
          'recurring',
          {'next_date': next.millisecondsSinceEpoch, 'active': ended() ? 0 : 1},
          where: 'id = ?',
          whereArgs: [rule.id],
        );
        await batch.commit(noResult: true);
      }
    });
    return created;
  }

  // ------------------------------------------------------------------ backup

  static const _tables = [
    'accounts',
    'categories',
    'recurring',
    'transactions',
    'budgets',
  ];

  Future<Map<String, Object?>> exportAll() async {
    final out = <String, Object?>{
      'app': 'pocketly',
      'schema': AppDatabase.version,
      'exportedAt': DateTime.now().toIso8601String(),
    };
    for (final t in _tables) {
      out[t] = await db.query(t, orderBy: 'id');
    }
    return out;
  }

  /// Replaces all data with a backup. Validates before touching anything.
  Future<void> importAll(Map<String, Object?> data) async {
    if (data['app'] != 'pocketly') {
      throw const FormatException('Not a Pocketly backup file');
    }
    final tables = <String, List<Map<String, Object?>>>{};
    for (final t in _tables) {
      final rows = data[t];
      if (rows is! List) throw FormatException('Missing "$t" in backup');
      tables[t] = rows
          .cast<Map>()
          .map((r) => r.cast<String, Object?>())
          .toList();
    }
    if (tables['accounts']!.isEmpty) {
      throw const FormatException('Backup has no accounts');
    }
    // Parents before children so foreign keys are satisfied.
    tables['categories']!.sort(
      (a, b) =>
          (a['parent_id'] == null ? 0 : 1) - (b['parent_id'] == null ? 0 : 1),
    );

    await db.transaction((txn) async {
      for (final t in _tables.reversed) {
        await txn.delete(t);
      }
      for (final t in _tables) {
        final batch = txn.batch();
        for (final row in tables[t]!) {
          if (t == 'transactions' && row['day'] == null && row['date'] is int) {
            row['day'] = dayKey(
              DateTime.fromMillisecondsSinceEpoch(row['date'] as int),
            );
          }
          batch.insert(t, row);
        }
        await batch.commit(noResult: true);
      }
    });
  }
}
