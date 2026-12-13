import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketly/app.dart';
import 'package:pocketly/data/database.dart';
import 'package:pocketly/data/models.dart';
import 'package:pocketly/data/repository.dart';
import 'package:pocketly/state/data_store.dart';
import 'package:pocketly/state/settings_controller.dart';
import 'package:pocketly/ui/screens/categories_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Lets real async work (SQLite via FFI, asset loading) finish between frames.
Future<void> settle(WidgetTester tester, [int rounds = 8]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  sqfliteFfiInit();

  late DataStore store;
  late SettingsController settings;
  late AppDatabase db;

  Future<void> boot(WidgetTester tester) async {
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        'currencyCode': 'USD',
        'languageCode': 'en',
      });
      settings = await SettingsController.load();
      db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      store = DataStore(FinanceRepository(db));
      await store.init();
    });
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: store),
      ],
      child: const PocketlyApp(),
    ));
    await settle(tester);
  }

  testWidgets('add an expense with the calculator and see it everywhere', (tester) async {
    await boot(tester);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Total balance'), findsOneWidget);

    await tester.tap(find.byTooltip('Add transaction'));
    await settle(tester);
    expect(find.text('New transaction'), findsOneWidget);

    // 12 + 3 = 15.00
    for (final k in ['1', '2', '+', '3']) {
      await tester.tap(find.text(k).last);
      await tester.pump();
    }
    expect(find.textContaining(r'= $15.00'), findsOneWidget);
    await tester.tap(find.text('=').last);
    await tester.pump();

    // Saving without a category is refused.
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester, 3);
    expect(find.text('Choose a category'), findsWidgets);

    // Quick-pick chip for a default category.
    await tester.tap(find.widgetWithText(ChoiceChip, 'Food & Beverages'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);

    expect(find.text('New transaction'), findsNothing);
    final txns = await tester.runAsync(() => store.repo.transactions(const TxFilter()));
    expect(txns!.single.amount, 1500);
    expect(txns.single.type, TxType.expense);

    // Dashboard shows it in recent transactions.
    expect(find.text('Recent transactions'), findsOneWidget);
    expect(find.text(r'-$15.00'), findsWidgets);

    // Analysis tab renders the breakdown.
    await tester.tap(find.byTooltip('Analysis'));
    await settle(tester);
    expect(find.text('Income vs expense'), findsOneWidget);

    // Transactions tab lists it.
    await tester.tap(find.byTooltip('Transactions'));
    await settle(tester);
    expect(find.text('Today'), findsWidgets);

    await tester.runAsync(() => db.close());
  });

  testWidgets('More tab and theme switch render', (tester) async {
    await boot(tester);
    await tester.tap(find.byTooltip('More'));
    await settle(tester);
    expect(find.text('Accounts'), findsOneWidget);
    await tester.tap(find.text('Theme'));
    await settle(tester, 3);
    await tester.tap(find.text('Dark').last);
    await settle(tester, 3);
    expect(settings.themeMode, ThemeMode.dark);
    await tester.runAsync(() => db.close());
  });

  testWidgets("editing a sub-category of a hidden parent does not crash",
      (tester) async {
    await boot(tester);
    final parent =
        store.categories.firstWhere((c) => c.name == "Food & Beverages");
    final child = store.categories.firstWhere((c) => c.name == "Food");
    await tester.runAsync(
        () => store.saveCategory(parent.copyWith(archived: true)));
    await settle(tester);

    Navigator.of(tester.element(find.text("Overview"))).push(MaterialPageRoute(
        builder: (_) =>
            CategoryEditor(category: child, type: TxType.expense)));
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text("Parent category"), findsOneWidget);
    await tester.runAsync(() => db.close());
  });

  testWidgets("rapid tab switching never overflows the floating bar",
      (tester) async {
    await boot(tester);
    for (final tab in ["Transactions", "More", "Analysis", "Budgets", "Home",
        "Transactions", "Analysis"]) {
      await tester.tap(find.byTooltip(tab));
      // Tap again mid-animation (the bar animates for 300 ms).
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull, reason: "switching to $tab");
    }
    await settle(tester);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => db.close());
  });
}
