import '../core/dates.dart';

enum TxType {
  expense,
  income,
  transfer;

  static TxType parse(String? s) =>
      TxType.values.firstWhere((t) => t.name == s, orElse: () => TxType.expense);
}

enum Frequency {
  daily,
  weekly,
  monthly,
  yearly;

  static Frequency parse(String? s) => Frequency.values
      .firstWhere((f) => f.name == s, orElse: () => Frequency.monthly);
}

enum BudgetPeriod {
  weekly,
  monthly,
  yearly;

  static BudgetPeriod parse(String? s) => BudgetPeriod.values
      .firstWhere((p) => p.name == s, orElse: () => BudgetPeriod.monthly);

  PeriodType get periodType => switch (this) {
        BudgetPeriod.weekly => PeriodType.week,
        BudgetPeriod.monthly => PeriodType.month,
        BudgetPeriod.yearly => PeriodType.year,
      };
}

bool _b(Object? v) => v == 1 || v == true;

class TxCategory {
  const TxCategory({
    this.id,
    required this.name,
    required this.type,
    this.parentId,
    this.icon = 'category',
    this.color = 0xFF90A4AE,
    this.isDefault = false,
    this.sortOrder = 0,
    this.archived = false,
  });

  final int? id;

  /// For built-in categories this is a translation key (e.g. "Food").
  final String name;
  final TxType type;
  final int? parentId;
  final String icon;
  final int color;
  final bool isDefault;
  final int sortOrder;
  final bool archived;

  bool get isParent => parentId == null;

  TxCategory copyWith({
    int? id,
    String? name,
    TxType? type,
    int? Function()? parentId,
    String? icon,
    int? color,
    bool? isDefault,
    int? sortOrder,
    bool? archived,
  }) =>
      TxCategory(
        id: id ?? this.id,
        name: name ?? this.name,
        type: type ?? this.type,
        parentId: parentId != null ? parentId() : this.parentId,
        icon: icon ?? this.icon,
        color: color ?? this.color,
        isDefault: isDefault ?? this.isDefault,
        sortOrder: sortOrder ?? this.sortOrder,
        archived: archived ?? this.archived,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'type': type.name,
        'parent_id': parentId,
        'icon': icon,
        'color': color,
        'is_default': isDefault ? 1 : 0,
        'sort_order': sortOrder,
        'archived': archived ? 1 : 0,
      };

  factory TxCategory.fromMap(Map<String, Object?> m) => TxCategory(
        id: m['id'] as int?,
        name: m['name'] as String,
        type: TxType.parse(m['type'] as String?),
        parentId: m['parent_id'] as int?,
        icon: (m['icon'] as String?) ?? 'category',
        color: (m['color'] as int?) ?? 0xFF90A4AE,
        isDefault: _b(m['is_default']),
        sortOrder: (m['sort_order'] as int?) ?? 0,
        archived: _b(m['archived']),
      );
}

class Account {
  const Account({
    this.id,
    required this.name,
    this.icon = 'wallet',
    this.color = 0xFF4F46E5,
    this.initialBalance = 0,
    this.archived = false,
    this.sortOrder = 0,
    this.isDefault = false,
  });

  final int? id;
  final String name;
  final String icon;
  final int color;
  final int initialBalance;
  final bool archived;
  final int sortOrder;

  /// Built-in account whose name is a translation key.
  final bool isDefault;

  Account copyWith({
    String? name,
    String? icon,
    int? color,
    int? initialBalance,
    bool? archived,
    int? sortOrder,
    bool? isDefault,
  }) =>
      Account(
        id: id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        color: color ?? this.color,
        initialBalance: initialBalance ?? this.initialBalance,
        archived: archived ?? this.archived,
        sortOrder: sortOrder ?? this.sortOrder,
        isDefault: isDefault ?? this.isDefault,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'icon': icon,
        'color': color,
        'initial_balance': initialBalance,
        'archived': archived ? 1 : 0,
        'sort_order': sortOrder,
        'is_default': isDefault ? 1 : 0,
      };

  factory Account.fromMap(Map<String, Object?> m) => Account(
        id: m['id'] as int?,
        name: m['name'] as String,
        icon: (m['icon'] as String?) ?? 'wallet',
        color: (m['color'] as int?) ?? 0xFF4F46E5,
        initialBalance: (m['initial_balance'] as int?) ?? 0,
        archived: _b(m['archived']),
        sortOrder: (m['sort_order'] as int?) ?? 0,
        isDefault: _b(m['is_default']),
      );
}

class Txn {
  const Txn({
    this.id,
    required this.type,
    required this.amount,
    this.categoryId,
    required this.accountId,
    this.toAccountId,
    this.note = '',
    required this.date,
    this.recurringId,
  });

  final int? id;
  final TxType type;

  /// Always positive, in minor units. [type] carries the sign.
  final int amount;
  final int? categoryId;
  final int accountId;
  final int? toAccountId;
  final String note;
  final DateTime date;
  final int? recurringId;

  /// Signed effect on net worth (transfers are neutral).
  int get signedAmount => switch (type) {
        TxType.income => amount,
        TxType.expense => -amount,
        TxType.transfer => 0,
      };

  Txn copyWith({
    int? Function()? id,
    TxType? type,
    int? amount,
    int? Function()? categoryId,
    int? accountId,
    int? Function()? toAccountId,
    String? note,
    DateTime? date,
    int? Function()? recurringId,
  }) =>
      Txn(
        id: id != null ? id() : this.id,
        type: type ?? this.type,
        amount: amount ?? this.amount,
        categoryId: categoryId != null ? categoryId() : this.categoryId,
        accountId: accountId ?? this.accountId,
        toAccountId: toAccountId != null ? toAccountId() : this.toAccountId,
        note: note ?? this.note,
        date: date ?? this.date,
        recurringId: recurringId != null ? recurringId() : this.recurringId,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'category_id': type == TxType.transfer ? null : categoryId,
        'account_id': accountId,
        'to_account_id': type == TxType.transfer ? toAccountId : null,
        'note': note,
        'date': date.millisecondsSinceEpoch,
        'day': dayKey(date),
        'recurring_id': recurringId,
      };

  factory Txn.fromMap(Map<String, Object?> m) => Txn(
        id: m['id'] as int?,
        type: TxType.parse(m['type'] as String?),
        amount: m['amount'] as int,
        categoryId: m['category_id'] as int?,
        accountId: m['account_id'] as int,
        toAccountId: m['to_account_id'] as int?,
        note: (m['note'] as String?) ?? '',
        date: DateTime.fromMillisecondsSinceEpoch(m['date'] as int),
        recurringId: m['recurring_id'] as int?,
      );
}

class Budget {
  const Budget({
    this.id,
    this.categoryId,
    required this.amount,
    this.period = BudgetPeriod.monthly,
  });

  final int? id;

  /// null = overall spending budget.
  final int? categoryId;
  final int amount;
  final BudgetPeriod period;

  Map<String, Object?> toMap() => {
        'id': id,
        'category_id': categoryId,
        'amount': amount,
        'period': period.name,
      };

  factory Budget.fromMap(Map<String, Object?> m) => Budget(
        id: m['id'] as int?,
        categoryId: m['category_id'] as int?,
        amount: m['amount'] as int,
        period: BudgetPeriod.parse(m['period'] as String?),
      );
}

class RecurringRule {
  const RecurringRule({
    this.id,
    required this.type,
    required this.amount,
    this.categoryId,
    required this.accountId,
    this.toAccountId,
    this.note = '',
    required this.frequency,
    this.interval = 1,
    required this.startDate,
    required this.nextDate,
    this.endDate,
    this.active = true,
  });

  final int? id;
  final TxType type;
  final int amount;
  final int? categoryId;
  final int accountId;
  final int? toAccountId;
  final String note;
  final Frequency frequency;
  final int interval;
  final DateTime startDate;
  final DateTime nextDate;
  final DateTime? endDate;
  final bool active;

  RecurringRule copyWith({
    DateTime? nextDate,
    bool? active,
  }) =>
      RecurringRule(
        id: id,
        type: type,
        amount: amount,
        categoryId: categoryId,
        accountId: accountId,
        toAccountId: toAccountId,
        note: note,
        frequency: frequency,
        interval: interval,
        startDate: startDate,
        nextDate: nextDate ?? this.nextDate,
        endDate: endDate,
        active: active ?? this.active,
      );

  /// Occurrence after [from], anchored on [startDate] so monthly rules on the
  /// 31st land on the last day of shorter months and then return to the 31st.
  DateTime occurrenceAfter(DateTime from) {
    final step = interval < 1 ? 1 : interval;
    switch (frequency) {
      case Frequency.daily:
        return DateTime(from.year, from.month, from.day + step, from.hour,
            from.minute);
      case Frequency.weekly:
        return DateTime(from.year, from.month, from.day + 7 * step, from.hour,
            from.minute);
      case Frequency.monthly:
        return addMonths(from, step, anchorDay: startDate.day);
      case Frequency.yearly:
        return addMonths(from, 12 * step, anchorDay: startDate.day);
    }
  }

  Txn toTxn(DateTime date) => Txn(
        type: type,
        amount: amount,
        categoryId: categoryId,
        accountId: accountId,
        toAccountId: toAccountId,
        note: note,
        date: date,
        recurringId: id,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'category_id': categoryId,
        'account_id': accountId,
        'to_account_id': toAccountId,
        'note': note,
        'frequency': frequency.name,
        'interval': interval,
        'start_date': startDate.millisecondsSinceEpoch,
        'next_date': nextDate.millisecondsSinceEpoch,
        'end_date': endDate?.millisecondsSinceEpoch,
        'active': active ? 1 : 0,
      };

  factory RecurringRule.fromMap(Map<String, Object?> m) => RecurringRule(
        id: m['id'] as int?,
        type: TxType.parse(m['type'] as String?),
        amount: m['amount'] as int,
        categoryId: m['category_id'] as int?,
        accountId: m['account_id'] as int,
        toAccountId: m['to_account_id'] as int?,
        note: (m['note'] as String?) ?? '',
        frequency: Frequency.parse(m['frequency'] as String?),
        interval: (m['interval'] as int?) ?? 1,
        startDate: DateTime.fromMillisecondsSinceEpoch(m['start_date'] as int),
        nextDate: DateTime.fromMillisecondsSinceEpoch(m['next_date'] as int),
        endDate: m['end_date'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m['end_date'] as int),
        active: _b(m['active']),
      );
}

/// Filter for the transaction list & search.
class TxFilter {
  const TxFilter({
    this.range,
    this.types = const {},
    this.categoryIds = const {},
    this.accountIds = const {},
    this.query = '',
    this.minAmount,
    this.maxAmount,
  });

  final DateRange? range;
  final Set<TxType> types;

  /// Includes children automatically when a parent is selected (resolved by
  /// the store before querying).
  final Set<int> categoryIds;
  final Set<int> accountIds;
  final String query;
  final int? minAmount;
  final int? maxAmount;

  bool get isEmpty =>
      types.isEmpty &&
      categoryIds.isEmpty &&
      accountIds.isEmpty &&
      query.trim().isEmpty &&
      minAmount == null &&
      maxAmount == null;

  int get activeCount =>
      (types.isEmpty ? 0 : 1) +
      (categoryIds.isEmpty ? 0 : 1) +
      (accountIds.isEmpty ? 0 : 1) +
      (minAmount == null && maxAmount == null ? 0 : 1);

  TxFilter copyWith({
    DateRange? Function()? range,
    Set<TxType>? types,
    Set<int>? categoryIds,
    Set<int>? accountIds,
    String? query,
    int? Function()? minAmount,
    int? Function()? maxAmount,
  }) =>
      TxFilter(
        range: range != null ? range() : this.range,
        types: types ?? this.types,
        categoryIds: categoryIds ?? this.categoryIds,
        accountIds: accountIds ?? this.accountIds,
        query: query ?? this.query,
        minAmount: minAmount != null ? minAmount() : this.minAmount,
        maxAmount: maxAmount != null ? maxAmount() : this.maxAmount,
      );
}
