import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/icons.dart';
import '../../core/l10n.dart';
import '../../data/models.dart';
import '../../state/data_store.dart';
import '../widgets/common.dart';
import '../widgets/pickers.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key, this.initialType = TxType.expense});
  final TxType initialType;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DefaultTabController(
      length: 2,
      initialIndex: initialType == TxType.income ? 1 : 0,
      child: Builder(
        builder: (context) {
          return Scaffold(
            appBar: AppBar(
              title: Text(l10n.tr('Categories')),
              bottom: TabBar(
                tabs: [
                  Tab(text: l10n.tr('Expense')),
                  Tab(text: l10n.tr('Income')),
                ],
              ),
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () {
                final type = DefaultTabController.of(context).index == 1
                    ? TxType.income
                    : TxType.expense;
                CategoryEditor.open(context, type: type);
              },
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.tr('New category')),
            ),
            body: const TabBarView(
              children: [
                _CategoryList(type: TxType.expense),
                _CategoryList(type: TxType.income),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CategoryList extends StatelessWidget {
  const _CategoryList({required this.type});
  final TxType type;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DataStore>();
    final l10n = context.l10n;
    final parents = store.parents(type, includeArchived: true);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        for (final p in parents)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: Column(
                children: [
                  ListTile(
                    leading: CategoryAvatar.of(p, size: 40),
                    title: Text(
                      store.categoryName(l10n, p),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        decoration: p.archived
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: l10n.tr('Add sub-category'),
                      icon: const Icon(Icons.add_rounded),
                      onPressed: () => CategoryEditor.open(
                        context,
                        type: type,
                        parentId: p.id,
                      ),
                    ),
                    onTap: () => CategoryEditor.open(context, category: p),
                  ),
                  for (final c in store.children(p.id!, includeArchived: true))
                    ListTile(
                      contentPadding: const EdgeInsetsDirectional.only(
                        start: 40,
                        end: 16,
                      ),
                      dense: true,
                      leading: Icon(iconFor(c.icon), color: Color(c.color)),
                      title: Text(
                        store.categoryName(l10n, c),
                        style: TextStyle(
                          decoration: c.archived
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                      ),
                      onTap: () => CategoryEditor.open(context, category: c),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class CategoryEditor extends StatefulWidget {
  const CategoryEditor({
    super.key,
    this.category,
    required this.type,
    this.parentId,
  });
  final TxCategory? category;
  final TxType type;
  final int? parentId;

  static Future<void> open(
    BuildContext context, {
    TxCategory? category,
    TxType type = TxType.expense,
    int? parentId,
  }) => Navigator.push(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => CategoryEditor(
        category: category,
        type: category?.type ?? type,
        parentId: parentId,
      ),
    ),
  );

  @override
  State<CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<CategoryEditor> {
  final _name = TextEditingController();
  late String _icon;
  late int _color;
  int? _parentId;
  bool _archived = false;

  bool get _isEdit => widget.category != null;

  @override
  void initState() {
    super.initState();
    final c = widget.category;
    final store = context.read<DataStore>();
    final parent = store.category(c?.parentId ?? widget.parentId);
    _icon = c?.icon ?? 'category';
    _color = c?.color ?? parent?.color ?? kPalette[5];
    _parentId = c?.parentId ?? widget.parentId;
    _archived = c?.archived ?? false;
    if (c != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _name.text = store.categoryName(context.l10n, c);
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = context.read<DataStore>();
    final l10n = context.l10n;
    final name = _name.text.trim();
    if (name.isEmpty) {
      showSnack(context, l10n.tr('Give the category a name'));
      return;
    }
    final dup = store.categories.any(
      (c) =>
          c.id != widget.category?.id &&
          c.type == widget.type &&
          store.categoryName(l10n, c).toLowerCase() == name.toLowerCase(),
    );
    if (dup) {
      showSnack(context, l10n.tr('A category with this name already exists'));
      return;
    }
    final c = widget.category;
    // A renamed built-in category becomes a custom one (no translation).
    final keepDefault =
        c != null && c.isDefault && store.categoryName(l10n, c) == name;
    // Hidden sub-categories count too: moving their parent under another
    // one would create a third level that totals and budgets cannot handle.
    final children = c == null
        ? const <TxCategory>[]
        : store.children(c.id!, includeArchived: true);
    if (_parentId != null && children.isNotEmpty) {
      showSnack(
        context,
        l10n.tr(
          'A category with sub-categories cannot be moved under another one',
        ),
      );
      return;
    }
    await store.saveCategory(
      TxCategory(
        id: c?.id,
        name: keepDefault ? c.name : name,
        type: widget.type,
        parentId: _parentId,
        icon: _icon,
        color: _color,
        isDefault: keepDefault,
        sortOrder: c?.sortOrder ?? 999,
        archived: _archived,
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final store = context.read<DataStore>();
    final l10n = context.l10n;
    final c = widget.category!;
    final count = await store.repo.categoryTxnCount(c.id!);
    if (!mounted) return;
    int? moveTo;
    if (count > 0) {
      final choice = await showDialog<int>(
        context: context,
        builder: (ctx) {
          final candidates = store.categories
              .where(
                (x) =>
                    x.type == c.type &&
                    x.id != c.id &&
                    x.parentId != c.id &&
                    !x.archived,
              )
              .toList();
          return SimpleDialog(
            title: Text(
              l10n.tr('{n} transactions use this category. Move them to:', {
                'n': count,
              }),
            ),
            children: [
              SizedBox(
                height: 360,
                width: 320,
                child: ListView(
                  children: [
                    for (final x in candidates)
                      ListTile(
                        leading: CategoryAvatar.of(x, size: 32),
                        title: Text(store.categoryPath(l10n, x)),
                        onTap: () => Navigator.pop(ctx, x.id),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      );
      if (choice == null) return;
      moveTo = choice;
    } else {
      if (!mounted) return;
      final ok = await confirm(
        context,
        title: l10n.tr('Delete'),
        message: l10n.tr('Delete this category?'),
        confirmLabel: l10n.tr('Delete'),
        destructive: true,
      );
      if (!ok) return;
    }
    await store.deleteCategory(c.id!, moveTo: moveTo);
    if (mounted) {
      Navigator.pop(context);
      showSnack(context, l10n.tr('Category deleted'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final l10n = context.l10n;
    // Hidden parents are not offered, except the current one: the dropdown
    // needs an item matching its value, or it throws.
    final parents = store
        .parents(widget.type, includeArchived: true)
        .where(
          (p) =>
              p.id != widget.category?.id && (!p.archived || p.id == _parentId),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tr(_isEdit ? 'Edit category' : 'New category')),
        actions: [
          if (_isEdit)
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
            autofocus: !_isEdit,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 40,
            decoration: InputDecoration(labelText: l10n.tr('Category name')),
          ),
          if (widget.type == TxType.expense || parents.isNotEmpty) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<int?>(
              initialValue: _parentId,
              // Fill the field and ellipsize long names instead of overflowing.
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.tr('Parent category'),
              ),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(
                    l10n.tr('None (top level)'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final p in parents)
                  DropdownMenuItem(
                    value: p.id,
                    child: Text(
                      store.categoryName(l10n, p),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _parentId = v),
            ),
          ],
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
          const SizedBox(height: 20),
          Text(
            l10n.tr('Icon'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          IconGridPicker(
            selected: _icon,
            color: Color(_color),
            onChanged: (i) => setState(() => _icon = i),
          ),
          if (_isEdit) ...[
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.tr('Hide category')),
              subtitle: Text(
                l10n.tr('Keeps history but hides it when adding transactions'),
              ),
              value: _archived,
              onChanged: (v) => setState(() => _archived = v),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: Text(l10n.tr('Save'))),
          SizedBox(height: MediaQuery.of(context).padding.bottom),
        ],
      ),
    );
  }
}
