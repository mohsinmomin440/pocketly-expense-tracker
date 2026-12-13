# Changelog

## 1.1.0 (build 1) — first release

Pocketly: a private, offline expense tracker by Mohsinali Momin.

### Features
- Home dashboard: total balance, month summary, spent today, daily average,
  month-end projection, comparison with last month, budgets, top categories,
  upcoming recurring items, recent transactions.
- Multiple accounts (cash, bank, cards) with starting balances, transfers
  between accounts and net worth.
- Budgets (overall or per category; weekly/monthly/yearly) with a pace marker
  and "per day left" guidance.
- Recurring transactions (daily/weekly/monthly/yearly) created automatically,
  including catch-up after the app was closed.
- Search (notes, categories, amounts) and filters (type, account, category,
  amount range); day/week/month/quarter/year/custom periods.
- Calculator keypad, quick-pick frequent categories, note suggestions,
  duplicate transaction, swipe to delete with undo.
- Analysis: category breakdown, daily spending chart, 6-month income vs
  expense, insights, change vs previous period, category drill-down with a
  12-month trend.
- CSV export and full backup/restore through the share sheet.
- App lock with a 4-digit passcode (salted hash) and fingerprint/face unlock.
  Wrong-PIN lockouts grow (30 s, 1 min, 5 min, 15 min), survive restarts and
  cannot be skipped by changing the clock.
- Dark mode, 8 accent colors, privacy mode (hide amounts), first day of week,
  14 languages (all written fresh for Pocketly), 43 currencies, 6 date
  formats.
- "Open-source licenses" page under More → About.

### Design
- Logo: a wallet with a card and a rising trend line, used for the launcher
  icon (adaptive on Android), splash, lock screen and website.
- Animated startup: the wallet pops in, the card slides out, the trend line
  draws itself and the name fades up while data loads in the background.
- Floating, frosted bottom navigation with a compact highlight that fits
  the selected tab's label; pages scroll underneath.
- About card with the logo, version and developer credit.

### Privacy
- No internet permission, no accounts, no analytics, no ads. All data stays
  on the device. Privacy policy: https://pocketly-98p.pages.dev/privacy
