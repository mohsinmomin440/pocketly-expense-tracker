import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n.dart';
import '../data/models.dart';
import '../state/data_store.dart';
import '../state/settings_controller.dart';
import 'screens/activity_screen.dart';
import 'screens/budgets_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/more_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/tx_editor_screen.dart';
import 'widgets/floating_nav_bar.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  static void switchTab(BuildContext context, int index) =>
      context.findAncestorStateOfType<_HomeShellState>()?._select(index);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  /// Tabs are built lazily the first time they are opened, then kept alive.
  final Set<int> _visited = {0};

  void _select(int i) => setState(() {
    _index = i;
    _visited.add(i);
  });

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAskForReview());
  }

  /// Only asks engaged users, once, through the native in-app review sheet.
  Future<void> _maybeAskForReview() async {
    final settings = context.read<SettingsController>();
    final store = context.read<DataStore>();
    if (settings.launchCount < 8) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('reviewAsked') ?? false) return;
    final count = (await store.repo.filteredTotals(const TxFilter())).count;
    if (count < 20) return;
    await prefs.setBool('reviewAsked', true);
    final review = InAppReview.instance;
    if (await review.isAvailable()) await review.requestReview();
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const DashboardScreen(),
      const ActivityScreen(),
      const StatsScreen(),
      const BudgetsScreen(),
      const MoreScreen(),
    ];
    return Scaffold(
      // Pages scroll underneath the floating bar.
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: [
          for (var i = 0; i < pages.length; i++)
            _visited.contains(i) ? pages[i] : const SizedBox.shrink(),
        ],
      ),
      floatingActionButton: AnimatedScale(
        scale: _index == 4 ? 0 : 1,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutBack,
        child: FloatingActionButton(
          tooltip: context.tr('Add transaction'),
          onPressed: _index == 4 ? null : () => TxEditorScreen.open(context),
          child: const Icon(Icons.add_rounded, size: 30),
        ),
      ),
      bottomNavigationBar: FloatingNavBar(
        selectedIndex: _index,
        onSelected: _select,
        items: [
          FloatingNavItem(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home_rounded,
            label: context.tr('Home'),
          ),
          FloatingNavItem(
            icon: Icons.receipt_long_outlined,
            selectedIcon: Icons.receipt_long_rounded,
            label: context.tr('Transactions'),
          ),
          FloatingNavItem(
            icon: Icons.pie_chart_outline_rounded,
            selectedIcon: Icons.pie_chart_rounded,
            label: context.tr('Analysis'),
          ),
          FloatingNavItem(
            icon: Icons.savings_outlined,
            selectedIcon: Icons.savings_rounded,
            label: context.tr('Budgets'),
          ),
          FloatingNavItem(
            icon: Icons.more_horiz_rounded,
            selectedIcon: Icons.more_horiz_rounded,
            label: context.tr('More'),
          ),
        ],
      ),
    );
  }
}
