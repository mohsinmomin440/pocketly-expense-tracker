import 'package:flutter/material.dart';

/// Semantic finance colors exposed through the theme so both light and dark
/// modes stay readable.
@immutable
class FinanceColors extends ThemeExtension<FinanceColors> {
  const FinanceColors({
    required this.income,
    required this.expense,
    required this.transfer,
    required this.incomeContainer,
    required this.expenseContainer,
    required this.warning,
  });

  final Color income;
  final Color expense;
  final Color transfer;
  final Color incomeContainer;
  final Color expenseContainer;
  final Color warning;

  static const light = FinanceColors(
    income: Color(0xFF16A34A),
    expense: Color(0xFFDC2626),
    transfer: Color(0xFF2563EB),
    incomeContainer: Color(0xFFDCFCE7),
    expenseContainer: Color(0xFFFEE2E2),
    warning: Color(0xFFD97706),
  );

  static const dark = FinanceColors(
    income: Color(0xFF4ADE80),
    expense: Color(0xFFF87171),
    transfer: Color(0xFF60A5FA),
    incomeContainer: Color(0xFF14532D),
    expenseContainer: Color(0xFF7F1D1D),
    warning: Color(0xFFFBBF24),
  );

  @override
  FinanceColors copyWith({
    Color? income,
    Color? expense,
    Color? transfer,
    Color? incomeContainer,
    Color? expenseContainer,
    Color? warning,
  }) => FinanceColors(
    income: income ?? this.income,
    expense: expense ?? this.expense,
    transfer: transfer ?? this.transfer,
    incomeContainer: incomeContainer ?? this.incomeContainer,
    expenseContainer: expenseContainer ?? this.expenseContainer,
    warning: warning ?? this.warning,
  );

  @override
  FinanceColors lerp(FinanceColors? other, double t) {
    if (other == null) return this;
    return FinanceColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      transfer: Color.lerp(transfer, other.transfer, t)!,
      incomeContainer: Color.lerp(incomeContainer, other.incomeContainer, t)!,
      expenseContainer: Color.lerp(
        expenseContainer,
        other.expenseContainer,
        t,
      )!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

extension FinanceTheme on BuildContext {
  FinanceColors get finance => Theme.of(this).extension<FinanceColors>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}

const List<int> kAccentColors = [
  0xFF4F46E5, // indigo (default)
  0xFF0EA5E9, // sky
  0xFF0D9488, // teal
  0xFF16A34A, // green
  0xFFF59E0B, // amber
  0xFFEA580C, // orange
  0xFFE11D48, // rose
  0xFF9333EA, // purple
];

ThemeData buildTheme(Brightness brightness, Color seed) {
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  final isDark = brightness == Brightness.dark;
  final radius = BorderRadius.circular(16);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: isDark ? scheme.surface : const Color(0xFFF6F7FB),
    extensions: [isDark ? FinanceColors.dark : FinanceColors.light],
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: isDark ? scheme.surface : const Color(0xFFF6F7FB),
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isDark ? scheme.surfaceContainer : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? scheme.surfaceContainerHigh : Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: isDark ? scheme.surfaceContainer : Colors.white,
      indicatorColor: scheme.primaryContainer,
      elevation: 0,
      labelTextStyle: WidgetStatePropertyAll(
        const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 16),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
