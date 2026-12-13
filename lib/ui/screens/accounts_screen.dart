import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/icons.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/data_store.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import '../widgets/pickers.dart';
import 'tx_editor_screen.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tr('Accounts')),
        actions: [
          IconButton(
            tooltip: l10n.tr('Transfer'),
            onPressed: () =>
                TxEditorScreen.open(context, type: TxType.transfer),
            icon: const Icon(Icons.swap_horiz_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => AccountEditor.open(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.tr('New account')),
      ),
      body: DataBuilder<Map<int, int>>(
        load: (s) => s.repo.accountBalances(),
        builder: (context, balances) {
          final store = context.watch<DataStore>();
          final money = context.watch<SettingsController>().money;
          final active = store.accounts.where((a) => !a.archived);
          final total = active.fold<int>(
            0,
            (s, a) => s + (balances[a.id] ?? 0),
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.tr('Net worth'),
                        style: TextStyle(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        money.format(total),
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: total < 0 ? context.finance.expense : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    for (final a in store.accounts)
                      ListTile(
                        leading: CategoryAvatar(
                          icon: iconFor(a.icon),
                          color: Color(a.color),
                          size: 40,
                        ),
                        title: Text(
                          store.accountName(l10n, a),
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            decoration: a.archived
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        trailing: Text(
                          money.format(balances[a.id] ?? 0),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: (balances[a.id] ?? 0) < 0
                                ? context.finance.expense
                                : null,
                          ),
                        ),
                        onTap: () => AccountEditor.open(context, account: a),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class AccountEditor extends StatefulWidget {
  const AccountEditor({super.key, this.account});
  final Account? account;

  static Future<void> open(BuildContext context, {Account? account}) =>
      Navigator.push(
        context,
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => AccountEditor(account: account),
        ),
      );

  @override
  State<AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<AccountEditor> {
  final _name = TextEditingController();
  final _initial = TextEditingController();
  late String _icon;
  late int _color;
  bool _archived = false;

  static const _accountIcons = [
    'wallet',
    'bank',
    'card',
    'savings',
    'payments',
    'phone',
    'business',
    'trending_up',
    'home',
    'money',
  ];

  @override
  void initState() {
    super.initState();
    final a = widget.account;
    _icon = a?.icon ?? 'bank';
    _color = a?.color ?? kPalette[4];
    _archived = a?.archived ?? false;
    if (a != null) {
      _initial.text = Money.toMajor(a.initialBalance).toStringAsFixed(2);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _name.text = context.read<DataStore>().accountName(context.l10n, a);
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _initial.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = context.read<DataStore>();
    final l10n = context.l10n;
    final name = _name.text.trim();
    if (name.isEmpty) {
      showSnack(context, l10n.tr('Please enter a name'));
      return;
    }
    final initialText = _initial.text.trim();
    final initial = initialText.isEmpty
        ? 0
        : Money.parse(initialText.replaceFirst('-', ''));
    if (initial == null) {
      showSnack(context, l10n.tr('Enter an amount'));
      return;
    }
    final a = widget.account;
    if (_archived && store.activeAccounts.where((x) => x.id != a?.id).isEmpty) {
      showSnack(context, l10n.tr('You need at least one active account'));
      return;
    }
    final keepDefault =
        a != null && a.isDefault && store.accountName(l10n, a) == name;
    await store.saveAccount(
      Account(
        id: a?.id,
        name: keepDefault ? a.name : name,
        icon: _icon,
        color: _color,
        initialBalance: initialText.startsWith('-') ? -initial : initial,
        archived: _archived,
        sortOrder: a?.sortOrder ?? store.accounts.length,
        isDefault: keepDefault,
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final store = context.read<DataStore>();
    final l10n = context.l10n;
    final a = widget.account!;
    final others = store.accounts.where((x) => x.id != a.id).toList();
    if (others.isEmpty) {
      showSnack(context, l10n.tr('You need at least one account'));
      return;
    }
    final count = await store.repo.accountTxnCount(a.id!);
    final rules = await store.repo.accountRecurringCount(a.id!);
    if (!mounted) return;
    int? moveTo;
    // Recurring rules count too: deleting the account would otherwise
    // cascade-delete them without warning.
    if (count > 0 || rules > 0) {
      moveTo = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text(
            count > 0
                ? l10n.tr('{n} transactions use this account. Move them to:', {
                    'n': count,
                  })
                : l10n.tr(
                    'Recurring transactions use this account. Move them to:',
                  ),
          ),
          children: [
            for (final x in others)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, x.id),
                child: Text(store.accountName(l10n, x)),
              ),
          ],
        ),
      );
      if (moveTo == null) return;
    } else {
      final ok = await confirm(
        context,
        title: l10n.tr('Delete'),
        message: l10n.tr('Delete this account?'),
        confirmLabel: l10n.tr('Delete'),
        destructive: true,
      );
      if (!ok) return;
    }
    await store.deleteAccount(a.id!, moveTo: moveTo);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final symbol = context.read<SettingsController>().money.symbol;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.tr(widget.account == null ? 'New account' : 'Edit account'),
        ),
        actions: [
          if (widget.account != null)
            IconButton(
              tooltip: l10n.tr('Delete'),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: CategoryAvatar(
              icon: iconFor(_icon),
              color: Color(_color),
              size: 72,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: widget.account == null,
            textCapitalization: TextCapitalization.words,
            maxLength: 30,
            decoration: InputDecoration(labelText: l10n.tr('Account name')),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _initial,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            decoration: InputDecoration(
              labelText: l10n.tr('Starting balance'),
              prefixText: '$symbol ',
              helperText: l10n.tr(
                'Balance before the first transaction recorded here',
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            l10n.tr('Icon'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in _accountIcons)
                ChoiceChip(
                  label: Icon(iconFor(k), size: 22),
                  selected: _icon == k,
                  onSelected: (_) => setState(() => _icon = k),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            l10n.tr('Color'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          ColorRowPicker(
            selected: _color,
            onChanged: (c) => setState(() => _color = c),
          ),
          if (widget.account != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.tr('Archive account')),
              subtitle: Text(
                l10n.tr('Hidden from pickers and the total balance'),
              ),
              value: _archived,
              onChanged: (v) => setState(() => _archived = v),
            ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: Text(l10n.tr('Save'))),
        ],
      ),
    );
  }
}
