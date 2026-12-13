import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/icons.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/data_store.dart';
import '../screens/categories_screen.dart';
import 'common.dart';

/// Bottom sheet: parents with their sub-categories as chips.
Future<int?> pickCategory(BuildContext context, TxType type, {int? selected}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (ctx, scroll) =>
          _CategorySheet(type: type, selected: selected, controller: scroll),
    ),
  );
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({
    required this.type,
    required this.selected,
    required this.controller,
  });
  final TxType type;
  final int? selected;
  final ScrollController controller;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DataStore>();
    final l10n = context.l10n;
    final q = _query.toLowerCase();
    bool match(TxCategory c) =>
        q.isEmpty || store.categoryName(l10n, c).toLowerCase().contains(q);

    final parents = store.parents(widget.type);
    final rows = <Widget>[];
    for (final p in parents) {
      final kids = store.children(p.id!);
      final visibleKids = kids.where(match).toList();
      if (!match(p) && visibleKids.isEmpty) continue;
      final kidsToShow = match(p) ? kids : visibleKids;
      rows.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.pop(context, p.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      CategoryAvatar.of(p, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          store.categoryName(l10n, p),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      if (widget.selected == p.id)
                        Icon(
                          Icons.check_circle_rounded,
                          color: context.colors.primary,
                        ),
                    ],
                  ),
                ),
              ),
              if (kidsToShow.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 52, top: 4),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final c in kidsToShow)
                        ChoiceChip(
                          showCheckmark: false,
                          avatar: Icon(iconFor(c.icon), size: 18),
                          label: Text(store.categoryName(l10n, c)),
                          selected: widget.selected == c.id,
                          onSelected: (_) => Navigator.pop(context, c.id),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: context.tr('Search categories'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                    fillColor: context.colors.surfaceContainerHighest,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              IconButton(
                tooltip: context.tr('Edit categories'),
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CategoriesScreen(initialType: widget.type),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: widget.controller,
            children: [
              ...rows,
              if (rows.isEmpty)
                EmptyState(
                  icon: Icons.search_off_rounded,
                  message: context.tr('No categories found'),
                ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ],
    );
  }
}

Future<int?> pickAccount(
  BuildContext context, {
  int? selected,
  int? exclude,
  String? title,
}) {
  return showModalBottomSheet<int>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) {
      final store = ctx.read<DataStore>();
      final l10n = ctx.l10n;
      final accounts = store.activeAccounts
          .where((a) => a.id != exclude)
          .toList();
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(title, style: ctx.text.titleMedium),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final a in accounts)
                    ListTile(
                      leading: CategoryAvatar(
                        icon: iconFor(a.icon),
                        color: Color(a.color),
                        size: 40,
                      ),
                      title: Text(store.accountName(l10n, a)),
                      trailing: a.id == selected
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: ctx.colors.primary,
                            )
                          : null,
                      onTap: () => Navigator.pop(ctx, a.id),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      );
    },
  );
}

class IconGridPicker extends StatelessWidget {
  const IconGridPicker({
    super.key,
    required this.selected,
    required this.color,
    required this.onChanged,
  });
  final String selected;
  final Color color;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in kIcons.entries)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onChanged(e.key),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: e.key == selected
                    ? color.withValues(alpha: 0.25)
                    : context.colors.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                border: e.key == selected
                    ? Border.all(color: color, width: 2)
                    : null,
              ),
              child: Icon(
                e.value,
                color: e.key == selected
                    ? color
                    : context.colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class ColorRowPicker extends StatelessWidget {
  const ColorRowPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.colors = kPalette,
  });
  final int selected;
  final ValueChanged<int> onChanged;
  final List<int> colors;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final c in colors)
          GestureDetector(
            onTap: () => onChanged(c),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Color(c),
                shape: BoxShape.circle,
                border: c == selected
                    ? Border.all(color: context.colors.onSurface, width: 3)
                    : null,
              ),
              child: c == selected
                  ? const Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 20,
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}
