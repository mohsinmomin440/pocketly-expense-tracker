import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/calculator.dart';
import '../../core/icons.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/data_store.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import '../widgets/pickers.dart';

class TxEditorScreen extends StatefulWidget {
  const TxEditorScreen({
    super.key,
    this.initial,
    this.initialType,
    this.initialDate,
  });

  /// Existing transaction (edit) or a template without id (duplicate).
  final Txn? initial;
  final TxType? initialType;
  final DateTime? initialDate;

  static Future<void> open(
    BuildContext context, {
    Txn? txn,
    TxType? type,
    DateTime? date,
  }) {
    return Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            TxEditorScreen(initial: txn, initialType: type, initialDate: date),
      ),
    );
  }

  @override
  State<TxEditorScreen> createState() => _TxEditorScreenState();
}

class _TxEditorScreenState extends State<TxEditorScreen> {
  late TxType _type;
  String _expr = '';
  int? _categoryId;
  int? _accountId;
  int? _toAccountId;
  late DateTime _date;
  final _note = TextEditingController();
  final _noteFocus = FocusNode();
  Frequency? _repeat;
  bool _keypad = true;
  List<int> _quick = const [];
  List<String> _suggestions = const [];
  Timer? _debounce;
  bool _saving = false;
  String? _error;

  /// Clears the validation message on any edit.
  @override
  void setState(VoidCallback fn) {
    super.setState(() {
      _error = null;
      fn();
    });
  }

  bool get _isEdit => widget.initial?.id != null;

  @override
  void initState() {
    super.initState();
    final store = context.read<DataStore>();
    final t = widget.initial;
    _type = t?.type ?? widget.initialType ?? TxType.expense;
    _categoryId = t?.categoryId;
    _accountId =
        t?.accountId ??
        (store.activeAccounts.isNotEmpty
            ? store.activeAccounts.first.id
            : null);
    _toAccountId = t?.toAccountId;
    final now = DateTime.now();
    final d = widget.initialDate;
    _date =
        t?.date ??
        (d == null
            ? now
            : DateTime(d.year, d.month, d.day, now.hour, now.minute));
    if (t != null) {
      _expr = _formatExpr(t.amount);
      _note.text = t.note;
      _keypad = false;
    }
    _noteFocus.addListener(() {
      if (_noteFocus.hasFocus) setState(() => _keypad = false);
    });
    _note.addListener(_loadSuggestions);
    _loadQuick();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  static String _formatExpr(int minor) {
    final v = Money.toMajor(minor);
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  }

  Future<void> _loadQuick() async {
    if (_type == TxType.transfer) {
      setState(() => _quick = const []);
      return;
    }
    final ids = await context.read<DataStore>().repo.frequentCategories(_type);
    if (!mounted) return;
    final store = context.read<DataStore>();
    setState(() {
      _quick = ids.where((id) => store.category(id) != null).toList();
      if (_quick.isEmpty) {
        _quick = store.parents(_type).take(8).map((c) => c.id!).toList();
      }
    });
  }

  void _loadSuggestions() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      final text = _note.text;
      final s = await context.read<DataStore>().repo.noteSuggestions(
        text,
        categoryId: _categoryId,
      );
      if (!mounted) return;
      setState(() => _suggestions = s.where((x) => x != text).toList());
    });
  }

  double? get _value => Calculator.evaluate(_expr);

  int get _amount {
    final v = _value;
    // A negative result (e.g. "50-60") is invalid, not silently flipped.
    return v == null || v < 0 ? 0 : Money.toMinor(v);
  }

  void _key(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      if (k == '⌫') {
        if (_expr.isNotEmpty) _expr = _expr.substring(0, _expr.length - 1);
        return;
      }
      if (k == '=') {
        final v = _value;
        if (v != null && v >= 0) _expr = _formatExpr(Money.toMinor(v));
        return;
      }
      if (Calculator.operators.contains(k)) {
        if (_expr.isEmpty) return;
        final last = _expr[_expr.length - 1];
        if (Calculator.operators.contains(last) || last == '.') {
          _expr = _expr.substring(0, _expr.length - 1);
        }
        _expr += k;
        return;
      }
      // Current number segment (after the last operator).
      final seg = _expr.split(RegExp('[+\\-×÷]')).last;
      if (k == '.') {
        if (seg.contains('.')) return;
        _expr += seg.isEmpty ? '0.' : '.';
        return;
      }
      final dot = seg.indexOf('.');
      if (dot >= 0 && seg.length - dot > 2) return; // max 2 decimals
      if (seg.replaceAll('.', '').length >= 12) return;
      if (seg == '0') _expr = _expr.substring(0, _expr.length - 1);
      _expr += k;
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(DateTime.now().year + 10),
    );
    if (d != null) {
      setState(
        () =>
            _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute),
      );
    }
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (t != null) {
      setState(
        () => _date = DateTime(
          _date.year,
          _date.month,
          _date.day,
          t.hour,
          t.minute,
        ),
      );
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final store = context.read<DataStore>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    String? error;
    if ((_value ?? 0) < 0) {
      error = 'The amount cannot be negative';
    } else if (_amount <= 0) {
      error = 'Enter an amount';
    } else if (_accountId == null) {
      error = 'Choose an account';
    } else if (_type != TxType.transfer && _categoryId == null) {
      error = 'Choose a category';
    } else if (_type == TxType.transfer &&
        (_toAccountId == null || _toAccountId == _accountId)) {
      error = 'Choose a different destination account';
    }
    if (error != null) {
      HapticFeedback.heavyImpact();
      setState(() => _error = error);
      return;
    }
    setState(() => _saving = true);

    int? recurringId = widget.initial?.recurringId;
    if (!_isEdit && _repeat != null) {
      final rule = RecurringRule(
        type: _type,
        amount: _amount,
        categoryId: _type == TxType.transfer ? null : _categoryId,
        accountId: _accountId!,
        toAccountId: _type == TxType.transfer ? _toAccountId : null,
        note: _note.text.trim(),
        frequency: _repeat!,
        startDate: _date,
        nextDate: _date,
      );
      // This transaction is the first occurrence; the rule continues after it.
      recurringId = await store.repo.saveRecurring(
        rule.copyWith(nextDate: rule.occurrenceAfter(_date)),
      );
    }

    await store.saveTxn(
      Txn(
        id: widget.initial?.id,
        type: _type,
        amount: _amount,
        categoryId: _type == TxType.transfer ? null : _categoryId,
        accountId: _accountId!,
        toAccountId: _type == TxType.transfer ? _toAccountId : null,
        note: _note.text.trim(),
        date: _date,
        recurringId: recurringId,
      ),
    );
    if (!mounted) return;
    Navigator.pop(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          l10n.tr(_isEdit ? 'Transaction updated' : 'Transaction saved'),
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final t = widget.initial!;
    final store = context.read<DataStore>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    await store.deleteTxn(t.id!);
    if (!mounted) return;
    Navigator.pop(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.tr('Transaction deleted')),
        action: SnackBarAction(
          label: l10n.tr('Undo'),
          onPressed: () => store.restoreTxns([t]),
        ),
      ),
    );
  }

  void _duplicate() {
    final t = widget.initial!;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => TxEditorScreen(
          initial: t.copyWith(
            id: () => null,
            recurringId: () => null,
            date: DateTime.now(),
          ),
        ),
      ),
    );
  }

  void _setType(TxType t) {
    if (t == _type) return;
    final store = context.read<DataStore>();
    setState(() {
      _type = t;
      if (store.category(_categoryId)?.type != t) _categoryId = null;
      if (t == TxType.transfer && _toAccountId == null) {
        final others = store.activeAccounts
            .where((a) => a.id != _accountId)
            .toList();
        _toAccountId = others.isEmpty ? null : others.first.id;
      }
    });
    _loadQuick();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DataStore>();
    final settings = context.watch<SettingsController>();
    final l10n = context.l10n;
    final f = context.finance;
    final typeColor = switch (_type) {
      TxType.expense => f.expense,
      TxType.income => f.income,
      TxType.transfer => f.transfer,
    };
    final cat = store.category(_categoryId);
    final lang = l10n.locale.languageCode;
    final preview = Calculator.hasOperator(_expr) && _value != null
        ? '= ${settings.money.format(Money.toMinor(_value!))}'
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tr(_isEdit ? 'Edit transaction' : 'New transaction')),
        actions: [
          if (_isEdit) ...[
            IconButton(
              tooltip: l10n.tr('Duplicate'),
              onPressed: _duplicate,
              icon: const Icon(Icons.copy_rounded),
            ),
            IconButton(
              tooltip: l10n.tr('Delete'),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<TxType>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: TxType.expense,
                    label: Text(l10n.tr('Expense')),
                  ),
                  ButtonSegment(
                    value: TxType.income,
                    label: Text(l10n.tr('Income')),
                  ),
                  ButtonSegment(
                    value: TxType.transfer,
                    label: Text(l10n.tr('Transfer')),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (s) => _setType(s.first),
              ),
            ),
            // Amount display
            InkWell(
              onTap: () {
                _noteFocus.unfocus();
                setState(() => _keypad = true);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${settings.money.symbol} ${_expr.isEmpty ? '0' : _expr}',
                        style: TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w800,
                          color: typeColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 20,
                      // Inline validation: a snackbar would cover the keypad.
                      child: _error != null
                          ? Text(
                              l10n.tr(_error!),
                              style: TextStyle(
                                color: context.colors.error,
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          : preview == null
                          ? null
                          : Text(
                              preview,
                              style: TextStyle(
                                color: context.colors.onSurfaceVariant,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            if (_quick.isNotEmpty)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final id in _quick)
                      if (store.category(id) case final c?)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            showCheckmark: false,
                            avatar: Icon(
                              iconFor(c.icon),
                              size: 18,
                              color: Color(c.color),
                            ),
                            label: Text(store.categoryName(l10n, c)),
                            selected: _categoryId == c.id,
                            onSelected: (_) =>
                                setState(() => _categoryId = c.id),
                          ),
                        ),
                  ],
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                children: [
                  Card(
                    child: Column(
                      children: [
                        if (_type != TxType.transfer)
                          ListTile(
                            leading: CategoryAvatar.of(cat, size: 40),
                            title: Text(l10n.tr('Category')),
                            subtitle: Text(
                              cat == null
                                  ? l10n.tr('Choose a category')
                                  : store.categoryPath(l10n, cat),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () async {
                              final id = await pickCategory(
                                context,
                                _type,
                                selected: _categoryId,
                              );
                              if (id != null) setState(() => _categoryId = id);
                            },
                          ),
                        ListTile(
                          leading: CategoryAvatar(
                            icon: iconFor(
                              store.account(_accountId)?.icon ?? 'wallet',
                            ),
                            color: Color(
                              store.account(_accountId)?.color ?? 0xFF4F46E5,
                            ),
                            size: 40,
                          ),
                          title: Text(
                            l10n.tr(
                              _type == TxType.transfer
                                  ? 'From account'
                                  : 'Account',
                            ),
                          ),
                          subtitle: Text(
                            store.accountName(l10n, store.account(_accountId)),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () async {
                            final id = await pickAccount(
                              context,
                              selected: _accountId,
                            );
                            if (id != null) setState(() => _accountId = id);
                          },
                        ),
                        if (_type == TxType.transfer)
                          ListTile(
                            leading: CategoryAvatar(
                              icon: iconFor(
                                store.account(_toAccountId)?.icon ?? 'bank',
                              ),
                              color: Color(
                                store.account(_toAccountId)?.color ??
                                    0xFF2563EB,
                              ),
                              size: 40,
                            ),
                            title: Text(l10n.tr('To account')),
                            subtitle: Text(
                              _toAccountId == null
                                  ? l10n.tr('Add another account first')
                                  : store.accountName(
                                      l10n,
                                      store.account(_toAccountId),
                                    ),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () async {
                              final id = await pickAccount(
                                context,
                                selected: _toAccountId,
                                exclude: _accountId,
                              );
                              if (id != null) setState(() => _toAccountId = id);
                            },
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: ListTile(
                                leading: const Icon(Icons.event_rounded),
                                title: Text(dayLabel(context, _date)),
                                onTap: _pickDate,
                              ),
                            ),
                            Expanded(
                              child: ListTile(
                                leading: const Icon(Icons.schedule_rounded),
                                title: Text(DateFormat.jm(lang).format(_date)),
                                onTap: _pickTime,
                              ),
                            ),
                          ],
                        ),
                        if (!_isEdit)
                          ListTile(
                            leading: const Icon(Icons.repeat_rounded),
                            title: Text(l10n.tr('Repeat')),
                            trailing: DropdownButton<Frequency?>(
                              value: _repeat,
                              underline: const SizedBox(),
                              items: [
                                DropdownMenuItem(
                                  value: null,
                                  child: Text(l10n.tr('Never')),
                                ),
                                for (final fr in Frequency.values)
                                  DropdownMenuItem(
                                    value: fr,
                                    child: Text(l10n.tr(_freqLabel(fr))),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _repeat = v),
                            ),
                          )
                        else if (widget.initial?.recurringId != null)
                          ListTile(
                            leading: const Icon(Icons.repeat_rounded),
                            title: Text(l10n.tr('Created by a recurring rule')),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _note,
                    focusNode: _noteFocus,
                    textCapitalization: TextCapitalization.sentences,
                    maxLength: 200,
                    decoration: InputDecoration(
                      hintText: l10n.tr('Add a note'),
                      prefixIcon: const Icon(Icons.notes_rounded),
                      counterText: '',
                    ),
                  ),
                  if (_suggestions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 6,
                        children: [
                          for (final s in _suggestions)
                            ActionChip(
                              label: Text(s),
                              onPressed: () {
                                _note.text = s;
                                _note.selection = TextSelection.collapsed(
                                  offset: s.length,
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (_keypad)
              _Keypad(
                onKey: _key,
                onSave: _saving ? null : _save,
                showEquals: Calculator.hasOperator(_expr),
                saveLabel: l10n.tr('Save'),
                color: typeColor,
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(l10n.tr('Save')),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _freqLabel(Frequency f) => switch (f) {
  Frequency.daily => 'Daily',
  Frequency.weekly => 'Weekly',
  Frequency.monthly => 'Monthly',
  Frequency.yearly => 'Yearly',
};

String frequencyLabel(L10n l10n, Frequency f) => l10n.tr(_freqLabel(f));

class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.onKey,
    required this.onSave,
    required this.showEquals,
    required this.saveLabel,
    required this.color,
  });

  final ValueChanged<String> onKey;
  final VoidCallback? onSave;
  final bool showEquals;
  final String saveLabel;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const rows = [
      ['7', '8', '9', '÷'],
      ['4', '5', '6', '×'],
      ['1', '2', '3', '-'],
      ['.', '0', '⌫', '+'],
    ];
    return Container(
      color: context.colors.surfaceContainerLow,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Column(
        children: [
          for (final row in rows)
            Row(
              children: [
                for (final k in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Material(
                        color: Calculator.operators.contains(k)
                            ? context.colors.secondaryContainer
                            : context.colors.surface,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => onKey(k),
                          onLongPress: k == '⌫'
                              ? () {
                                  for (var i = 0; i < 20; i++) {
                                    onKey('⌫');
                                  }
                                }
                              : null,
                          child: SizedBox(
                            height: 50,
                            child: Center(
                              child: k == '⌫'
                                  ? const Icon(
                                      Icons.backspace_outlined,
                                      size: 22,
                                    )
                                  : Text(
                                      k,
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                ),
                onPressed: showEquals ? () => onKey('=') : onSave,
                child: Text(showEquals ? '=' : saveLabel),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
