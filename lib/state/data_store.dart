import 'package:flutter/foundation.dart';

import '../core/l10n.dart';
import '../data/models.dart';
import '../data/repository.dart';

/// Holds the repository plus in-memory caches of categories and accounts
/// (small, read constantly). Every write bumps [revision] so screens that
/// show query results know to reload — one cheap signal for every screen.
class DataStore extends ChangeNotifier {
  DataStore(this.repo);

  final FinanceRepository repo;

  int _revision = 0;
  int get revision => _revision;

  List<TxCategory> _categories = const [];
  Map<int, TxCategory> _categoryById = const {};
  List<Account> _accounts = const [];
  Map<int, Account> _accountById = const {};

  List<TxCategory> get categories => _categories;
  List<Account> get accounts => _accounts;
  List<Account> get activeAccounts =>
      _accounts.where((a) => !a.archived).toList();

  TxCategory? category(int? id) => id == null ? null : _categoryById[id];
  Account? account(int? id) => id == null ? null : _accountById[id];

  Future<void> init() => _reloadCaches();

  Future<void> _reloadCaches() async {
    _categories = await repo.categories();
    _categoryById = {for (final c in _categories) c.id!: c};
    _accounts = await repo.accounts();
    _accountById = {for (final a in _accounts) a.id!: a};
  }

  /// Call after any write.
  Future<void> changed({bool caches = false}) async {
    if (caches) await _reloadCaches();
    _revision++;
    notifyListeners();
  }

  // ------------------------------------------------------------- categories

  List<TxCategory> parents(TxType type, {bool includeArchived = false}) =>
      _categories
          .where(
            (c) =>
                c.type == type &&
                c.parentId == null &&
                (includeArchived || !c.archived),
          )
          .toList();

  List<TxCategory> children(int parentId, {bool includeArchived = false}) =>
      _categories
          .where(
            (c) => c.parentId == parentId && (includeArchived || !c.archived),
          )
          .toList();

  /// Parent plus all its children (for filters and budgets).
  Set<int> withChildren(int id) => {
    id,
    ..._categories.where((c) => c.parentId == id).map((c) => c.id!),
  };

  String categoryName(L10n l10n, TxCategory? c) {
    if (c == null) return l10n.tr('Uncategorized');
    return c.isDefault ? l10n.tr(c.name) : c.name;
  }

  /// "Food & Beverages › Food" style label.
  String categoryPath(L10n l10n, TxCategory? c) {
    if (c == null) return l10n.tr('Uncategorized');
    final parent = category(c.parentId);
    final name = categoryName(l10n, c);
    return parent == null ? name : '${categoryName(l10n, parent)} › $name';
  }

  String accountName(L10n l10n, Account? a) {
    if (a == null) return '—';
    return a.isDefault ? l10n.tr(a.name) : a.name;
  }

  /// Ids of categories whose (translated) name matches a search query.
  Set<int> categoriesMatching(L10n l10n, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const {};
    return _categories
        .where((c) => categoryName(l10n, c).toLowerCase().contains(q))
        .expand((c) => withChildren(c.id!))
        .toSet();
  }

  Future<void> saveCategory(TxCategory c) async {
    await repo.saveCategory(c);
    await changed(caches: true);
  }

  Future<void> deleteCategory(int id, {int? moveTo}) async {
    await repo.deleteCategory(id, moveTo: moveTo);
    await changed(caches: true);
  }

  Future<void> resetCategories() async {
    await repo.resetCategories();
    await changed(caches: true);
  }

  // --------------------------------------------------------------- accounts

  Future<void> saveAccount(Account a) async {
    await repo.saveAccount(a);
    await changed(caches: true);
  }

  Future<void> deleteAccount(int id, {int? moveTo}) async {
    await repo.deleteAccount(id, moveTo: moveTo);
    await changed(caches: true);
  }

  // ----------------------------------------------------------- transactions

  Future<int> saveTxn(Txn t) async {
    final id = await repo.saveTxn(t);
    await changed();
    return id;
  }

  Future<void> deleteTxn(int id) async {
    await repo.deleteTxn(id);
    await changed();
  }

  Future<void> restoreTxns(List<Txn> txns) async {
    await repo.restoreTxns(txns);
    await changed();
  }

  // ---------------------------------------------------- budgets & recurring

  Future<void> saveBudget(Budget b) async {
    await repo.saveBudget(b);
    await changed();
  }

  Future<void> deleteBudget(int id) async {
    await repo.deleteBudget(id);
    await changed();
  }

  Future<int> saveRecurring(RecurringRule r) async {
    final id = await repo.saveRecurring(r);
    await processRecurring();
    await changed();
    return id;
  }

  Future<void> deleteRecurring(int id) async {
    await repo.deleteRecurring(id);
    await changed();
  }

  Future<int> processRecurring() async {
    final n = await repo.processDueRecurring(DateTime.now());
    if (n > 0) await changed();
    return n;
  }

  // ------------------------------------------------------------------- misc

  Future<void> deleteAllData() async {
    await repo.database.wipe(keepCategories: true);
    await changed(caches: true);
  }

  Future<void> importBackup(Map<String, Object?> data) async {
    await repo.importAll(data);
    await changed(caches: true);
  }
}
