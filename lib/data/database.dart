import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/dates.dart';
import 'models.dart';

class _Seed {
  const _Seed(this.name, this.icon, this.color, [this.children = const []]);
  final String name;
  final String icon;
  final int color;
  final List<(String, String)> children;
}

const _expenseSeeds = [
  _Seed('Food & Beverages', 'restaurant', 0xFFFF8A65, [
    ('Food', 'fastfood'),
    ('Beverages', 'local_bar'),
    ('Daily Necessities', 'grocery'),
  ]),
  _Seed('Transport', 'commute', 0xFF64B5F6, [
    ('Fuel', 'fuel'),
    ('Parking', 'parking'),
    ('Services & Maintenance', 'build'),
    ('Taxi', 'taxi'),
  ]),
  _Seed('Personal Development', 'person', 0xFF9575CD, [
    ('Business', 'business'),
    ('Education', 'school'),
    ('InvestmentExpense', 'trending_up'),
  ]),
  _Seed('Shopping', 'shopping_cart', 0xFFF06292, [
    ('Clothes', 'checkroom'),
    ('Accessories', 'watch'),
    ('Electronic Devices', 'devices'),
  ]),
  _Seed('Entertainment', 'celebration', 0xFFBA68C8, [
    ('Movies', 'movie'),
    ('Games', 'games'),
    ('Music', 'music'),
    ('Travel', 'travel'),
  ]),
  _Seed('Home', 'home', 0xFF4DB6AC, [
    ('Pets', 'pets'),
    ('Furnishings', 'chair'),
    ('Home Services', 'handyman'),
    ('Mortgage & Rent', 'key'),
  ]),
  _Seed('Utility Bills', 'receipt', 0xFFFFB74D, [
    ('Electricity', 'bolt'),
    ('Internet', 'wifi'),
    ('Mobile Phone', 'phone'),
    ('Water', 'water'),
  ]),
  _Seed('Health', 'health', 0xFFE57373, [
    ('Sports', 'sports'),
    ('Health Insurance', 'insurance'),
    ('Doctor', 'doctor'),
    ('Medicine', 'medicine'),
  ]),
  _Seed('Gifts & Donations', 'volunteer', 0xFFFFD54F, [
    ('GiftsExpense', 'gift'),
    ('Wedding', 'favorite'),
    ('Funeral', 'church'),
    ('Charity', 'groups'),
  ]),
  _Seed('Kids', 'child', 0xFF4FC3F7, [
    ('Pocket Money', 'payments'),
    ('Baby Products', 'stroller'),
    ('Babysitter & Daycare', 'baby'),
    ('Tuition', 'backpack'),
  ]),
  _Seed('OtherExpense', 'more', 0xFF90A4AE),
];

const _incomeSeeds = [
  _Seed('Salary', 'payments', 0xFF81C784),
  _Seed('InvestmentIncome', 'trending_up', 0xFF4DB6AC),
  _Seed('Bonus', 'redeem', 0xFFAED581),
  _Seed('Side job', 'work_history', 0xFF4DD0E1),
  _Seed('GiftsIncome', 'gift', 0xFFFFD54F),
  _Seed('OtherIncome', 'more', 0xFF90A4AE),
];

class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const fileName = 'pocketly.db';
  static const version = 1;

  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, v) async {
          await _createSchema(db);
          await seedDefaults(db);
        },
      ),
    );
    return AppDatabase._(db);
  }

  Future<void> close() => db.close();

  static Future<void> _createSchema(DatabaseExecutor db) async {
    final batch = db.batch();
    batch.execute('''
      CREATE TABLE accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        icon TEXT NOT NULL DEFAULT 'wallet',
        color INTEGER NOT NULL DEFAULT 0,
        initial_balance INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_default INTEGER NOT NULL DEFAULT 0
      )''');
    batch.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        parent_id INTEGER REFERENCES categories(id) ON DELETE CASCADE,
        icon TEXT NOT NULL DEFAULT 'category',
        color INTEGER NOT NULL DEFAULT 0,
        is_default INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0
      )''');
    batch.execute('''
      CREATE TABLE recurring (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        amount INTEGER NOT NULL,
        category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
        account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        to_account_id INTEGER REFERENCES accounts(id) ON DELETE CASCADE,
        note TEXT NOT NULL DEFAULT '',
        frequency TEXT NOT NULL,
        interval INTEGER NOT NULL DEFAULT 1,
        start_date INTEGER NOT NULL,
        next_date INTEGER NOT NULL,
        end_date INTEGER,
        active INTEGER NOT NULL DEFAULT 1
      )''');
    batch.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        amount INTEGER NOT NULL CHECK (amount >= 0),
        category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
        account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
        to_account_id INTEGER REFERENCES accounts(id) ON DELETE CASCADE,
        note TEXT NOT NULL DEFAULT '',
        date INTEGER NOT NULL,
        day INTEGER NOT NULL,
        recurring_id INTEGER REFERENCES recurring(id) ON DELETE SET NULL
      )''');
    batch.execute('''
      CREATE TABLE budgets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category_id INTEGER UNIQUE REFERENCES categories(id) ON DELETE CASCADE,
        amount INTEGER NOT NULL,
        period TEXT NOT NULL DEFAULT 'monthly'
      )''');
    // Indexes for range scans and grouping (the old app scanned everything).
    batch.execute('CREATE INDEX idx_tx_date ON transactions(date)');
    batch.execute('CREATE INDEX idx_tx_day ON transactions(day)');
    batch.execute(
        'CREATE INDEX idx_tx_cat_day ON transactions(category_id, day)');
    batch.execute('CREATE INDEX idx_tx_account ON transactions(account_id)');
    batch.execute('CREATE INDEX idx_tx_to_account ON transactions(to_account_id)');
    batch.execute('CREATE INDEX idx_cat_parent ON categories(parent_id)');
    await batch.commit(noResult: true);
  }

  /// Inserts default categories and the Cash account. Also used by
  /// "Reset categories" (categories only).
  static Future<void> seedDefaults(DatabaseExecutor db,
      {bool categoriesOnly = false}) async {
    if (!categoriesOnly) {
      await db.insert(
          'accounts',
          const Account(
                  name: 'Cash', icon: 'wallet', color: 0xFF16A34A, isDefault: true)
              .toMap());
    }
    var order = 0;
    for (final s in _expenseSeeds) {
      final pid = await db.insert(
          'categories',
          TxCategory(
                  name: s.name,
                  type: TxType.expense,
                  icon: s.icon,
                  color: s.color,
                  isDefault: true,
                  sortOrder: order++)
              .toMap());
      var childOrder = 0;
      for (final (name, icon) in s.children) {
        await db.insert(
            'categories',
            TxCategory(
                    name: name,
                    type: TxType.expense,
                    parentId: pid,
                    icon: icon,
                    color: s.color,
                    isDefault: true,
                    sortOrder: childOrder++)
                .toMap());
      }
    }
    order = 0;
    for (final s in _incomeSeeds) {
      await db.insert(
          'categories',
          TxCategory(
                  name: s.name,
                  type: TxType.income,
                  icon: s.icon,
                  color: s.color,
                  isDefault: true,
                  sortOrder: order++)
              .toMap());
    }
  }

  /// Used by backup restore & "delete all data".
  Future<void> wipe({bool keepCategories = false}) async {
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('budgets');
      await txn.delete('recurring');
      if (!keepCategories) {
        await txn.delete('categories');
        await txn.delete('accounts');
      }
    });
  }

  static DateRange get everything => DateRange(Period.allStart, Period.allEnd);
}
