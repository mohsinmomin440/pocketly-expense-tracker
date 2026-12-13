
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketly/core/dates.dart';
import 'package:pocketly/data/database.dart';
import 'package:pocketly/data/models.dart';
import 'package:pocketly/data/repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;

  late AppDatabase database;
  late FinanceRepository repo;

  Future<int> catId(String name) async => (await repo.categories())
      .firstWhere((c) => c.name == name)
      .id!;

  setUp(() async {
    database = await AppDatabase.open(
        factory: factory, path: inMemoryDatabasePath);
    repo = FinanceRepository(database);
  });

  tearDown(() => database.close());

  test('fresh install seeds categories and a Cash account', () async {
    final accounts = await repo.accounts();
    expect(accounts, hasLength(1));
    expect(accounts.first.name, 'Cash');
    final cats = await repo.categories();
    expect(cats.where((c) => c.type == TxType.income), hasLength(6));
    final food = cats.firstWhere((c) => c.name == 'Food');
    expect(cats.firstWhere((c) => c.id == food.parentId).name,
        'Food & Beverages');
  });

  test('totals use exact integer cents and ignore transfers', () async {
    final cash = (await repo.accounts()).first.id!;
    final bank = await repo.saveAccount(const Account(name: 'Bank'));
    final food = await catId('Food');
    final salary = await catId('Salary');
    final d = DateTime(2026, 3, 10, 9);
    // 0.1 + 0.2 must equal exactly 0.3.
    await repo.saveTxn(Txn(type: TxType.expense, amount: 10, categoryId: food, accountId: cash, date: d));
    await repo.saveTxn(Txn(type: TxType.expense, amount: 20, categoryId: food, accountId: cash, date: d));
    await repo.saveTxn(Txn(type: TxType.income, amount: 500000, categoryId: salary, accountId: bank, date: d));
    await repo.saveTxn(Txn(type: TxType.transfer, amount: 10000, accountId: bank, toAccountId: cash, date: d));

    final t = await repo.totals(Period.of(PeriodType.month, d).range);
    expect(t.expense, 30);
    expect(t.income, 500000);
    expect(t.net, 499970);

    final balances = await repo.accountBalances();
    expect(balances[cash], 10000 - 30);
    expect(balances[bank], 500000 - 10000);

    // Outside the range.
    final april = await repo.totals(Period.of(PeriodType.month, DateTime(2026, 4)).range);
    expect(april.count, 0);
  });

  test('category totals roll children up into parents', () async {
    final cash = (await repo.accounts()).first.id!;
    final d = DateTime(2026, 5, 2);
    await repo.saveTxn(Txn(type: TxType.expense, amount: 1000, categoryId: await catId('Food'), accountId: cash, date: d));
    await repo.saveTxn(Txn(type: TxType.expense, amount: 500, categoryId: await catId('Beverages'), accountId: cash, date: d));
    await repo.saveTxn(Txn(type: TxType.expense, amount: 700, categoryId: await catId('Fuel'), accountId: cash, date: d));
    final r = Period.of(PeriodType.month, d).range;

    final rolled = await repo.categoryTotals(r, TxType.expense);
    expect(rolled.first.categoryId, await catId('Food & Beverages'));
    expect(rolled.first.total, 1500);
    expect(rolled[1].categoryId, await catId('Transport'));

    final leaf = await repo.categoryTotals(r, TxType.expense, rollUp: false);
    expect(leaf, hasLength(3));

    final budget = Budget(categoryId: await catId('Food & Beverages'), amount: 2000);
    expect(await repo.spentFor(budget, r), 1500);
    expect(await repo.spentFor(const Budget(amount: 1), r), 2200);
  });

  test('search matches notes, amounts and category names', () async {
    final cash = (await repo.accounts()).first.id!;
    final d = DateTime(2026, 5, 2);
    await repo.saveTxn(Txn(type: TxType.expense, amount: 25000, categoryId: await catId('Taxi'), accountId: cash, note: 'Airport ride', date: d));
    await repo.saveTxn(Txn(type: TxType.expense, amount: 1234, categoryId: await catId('Food'), accountId: cash, note: '100% juice', date: d));

    expect(await repo.transactions(const TxFilter(query: 'airport')), hasLength(1));
    expect(await repo.transactions(const TxFilter(query: '250')), hasLength(1));
    // % must be treated literally, not as a wildcard.
    expect(await repo.transactions(const TxFilter(query: '0%')), hasLength(1));
    expect(
        await repo.transactions(const TxFilter(query: 'xyz'),
            textCategoryIds: {await catId('Food')}),
        hasLength(1));
  });

  test('recurring monthly rule anchors on start day', () async {
    final cash = (await repo.accounts()).first.id!;
    final start = DateTime(2026, 1, 31, 8);
    await repo.saveRecurring(RecurringRule(
      type: TxType.expense,
      amount: 99900,
      categoryId: await catId('Mortgage & Rent'),
      accountId: cash,
      frequency: Frequency.monthly,
      startDate: start,
      nextDate: start,
    ));
    final created = await repo.processDueRecurring(DateTime(2026, 4, 29));
    expect(created, 3);
    final dates = (await repo.transactions(const TxFilter()))
        .map((t) => t.date)
        .toList()
        .reversed
        .toList();
    expect(dates, [
      DateTime(2026, 1, 31, 8),
      DateTime(2026, 2, 28, 8),
      DateTime(2026, 3, 31, 8),
    ]);
    final rule = (await repo.recurringRules()).single;
    expect(rule.nextDate, DateTime(2026, 4, 30, 8));
    // Running again creates nothing new.
    expect(await repo.processDueRecurring(DateTime(2026, 4, 29)), 0);
  });

  test('deleting a category can move its transactions', () async {
    final cash = (await repo.accounts()).first.id!;
    final d = DateTime(2026, 5, 2);
    final food = await catId('Food');
    final other = await catId('OtherExpense');
    await repo.saveTxn(Txn(type: TxType.expense, amount: 100, categoryId: food, accountId: cash, date: d));
    await repo.deleteCategory(await catId('Food & Beverages'), moveTo: other);
    final t = (await repo.transactions(const TxFilter())).single;
    expect(t.categoryId, other);
    expect((await repo.categories()).any((c) => c.name == 'Food'), isFalse);
  });

  test('reset categories keeps transactions mapped by name', () async {
    final cash = (await repo.accounts()).first.id!;
    final d = DateTime(2026, 5, 2);
    final custom = await repo.saveCategory(
        const TxCategory(name: 'Coffee shop', type: TxType.expense));
    await repo.saveTxn(Txn(type: TxType.expense, amount: 100, categoryId: await catId('Taxi'), accountId: cash, date: d));
    await repo.saveTxn(Txn(type: TxType.expense, amount: 200, categoryId: custom, accountId: cash, date: d));
    await repo.resetCategories();
    final cats = {for (final c in await repo.categories()) c.id: c.name};
    final names = (await repo.transactions(const TxFilter()))
        .map((t) => cats[t.categoryId])
        .toSet();
    expect(names, {'Taxi', 'OtherExpense'});
  });

  test('backup export/import round-trips', () async {
    final cash = (await repo.accounts()).first.id!;
    await repo.saveTxn(Txn(type: TxType.expense, amount: 4200, categoryId: await catId('Food'), accountId: cash, note: 'pizza', date: DateTime(2026, 2, 2)));
    await repo.saveBudget(const Budget(amount: 100000));
    final dump = await repo.exportAll();

    final other = await AppDatabase.open(factory: factory, path: inMemoryDatabasePath);
    final repo2 = FinanceRepository(other);
    await repo2.importAll(dump);
    final txns = await repo2.transactions(const TxFilter());
    expect(txns.single.note, 'pizza');
    expect(txns.single.amount, 4200);
    expect(await repo2.budgets(), hasLength(1));
    expect(() => repo2.importAll({'app': 'other'}), throwsFormatException);
    await other.close();
  });

  test("deleting an account moves recurring rules instead of dropping them",
      () async {
    final cash = (await repo.accounts()).first.id!;
    final bank = await repo.saveAccount(const Account(name: "Bank"));
    final savings = await repo.saveAccount(const Account(name: "Savings"));
    final start = DateTime(2026, 1, 1);
    // Bank -> Savings monthly transfer, and a Savings -> Cash one.
    await repo.saveRecurring(RecurringRule(
        type: TxType.transfer, amount: 1000, accountId: bank,
        toAccountId: savings, frequency: Frequency.monthly,
        startDate: start, nextDate: start));
    await repo.saveRecurring(RecurringRule(
        type: TxType.transfer, amount: 500, accountId: savings,
        toAccountId: cash, frequency: Frequency.monthly,
        startDate: start, nextDate: start));

    // No transactions, but the rules must still be counted.
    expect(await repo.accountTxnCount(savings), 0);
    expect(await repo.accountRecurringCount(savings), 2);

    await repo.deleteAccount(savings, moveTo: cash);
    final rules = await repo.recurringRules();
    // Bank -> Cash survives (target remapped); Cash -> Cash is meaningless
    // and removed.
    expect(rules, hasLength(1));
    expect(rules.single.accountId, bank);
    expect(rules.single.toAccountId, cash);
  });
}
