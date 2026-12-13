<div align="center">

<img src="website/logo.svg" alt="Pocketly logo" width="112">

# Pocketly

**Track · Save · Grow**

A private, offline **expense tracker & budget app** built with Flutter.<br>
Budgets, multiple accounts, recurring payments, insights and an app lock.<br>
No sign-up, no ads, no tracking, no internet permission. Your money data never leaves your phone.

[![CI](https://github.com/mohsinmomin440/pocketly-expense-tracker/actions/workflows/ci.yml/badge.svg)](https://github.com/mohsinmomin440/pocketly-expense-tracker/actions/workflows/ci.yml)
[![Flutter](https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.13-0175C2?logo=dart&logoColor=white)](https://dart.dev)
![Platforms](https://img.shields.io/badge/platform-Android%20%7C%20iOS-4F46E5)
![Offline first](https://img.shields.io/badge/offline-first-34D399)
[![License: MIT](https://img.shields.io/badge/license-MIT-22C55E)](LICENSE)
[![Download APK](https://img.shields.io/github/v/release/mohsinmomin440/pocketly-expense-tracker?label=download%20APK&color=4F46E5)](https://github.com/mohsinmomin440/pocketly-expense-tracker/releases/latest)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-F59E0B)](CONTRIBUTING.md)
[![GitHub stars](https://img.shields.io/github/stars/mohsinmomin440/pocketly-expense-tracker?style=social)](https://github.com/mohsinmomin440/pocketly-expense-tracker/stargazers)
[![Privacy](https://img.shields.io/badge/privacy-no%20tracking-7C3AED)](https://pocketly-98p.pages.dev/privacy)

[Website](https://pocketly-98p.pages.dev) · [Privacy policy](https://pocketly-98p.pages.dev/privacy) · [Changelog](CHANGELOG.md)

<img src="docs/screenshots/splash.png" width="240" alt="Animated splash screen">&nbsp;
<img src="docs/screenshots/home.png" width="240" alt="Home dashboard">&nbsp;
<img src="docs/screenshots/more.png" width="240" alt="Settings and about">

</div>

## Why Pocketly?

- 🔒 **Private by design**: everything is stored locally in SQLite. The app does not even request internet access.
- ⚡ **Fast**: totals and charts are computed with indexed SQL queries; money is stored as integer cents (no rounding errors).
- 🎨 **Modern UI**: Material 3, dark mode, accent colors, animated startup and a floating, frosted bottom navigation.
- 🌍 **Global**: 14 languages (incl. Arabic RTL), 43 currencies, 6 date formats.

## Features

| Area | What you get |
|---|---|
| **Home** | Total balance across accounts, month income/expense, spent today, daily average, month-end projection, "vs last month" comparison, budget progress, top categories, upcoming recurring items, recent transactions, privacy mode (hide amounts) |
| **Transactions** | Day-grouped list with day totals, paging, swipe-to-delete with **Undo**, search (notes, category names, amounts), filters (type, account, category, amount range), any period (day/week/month/quarter/year/all/custom), calendar view with daily totals |
| **Add / edit** | Expense, income and **transfer** between accounts; calculator keypad (`12+3×4`), quick-pick frequent categories, note suggestions from history, date & time, **repeat** (daily/weekly/monthly/yearly), duplicate, delete |
| **Analysis** | Donut breakdown by category (sub-categories rolled up), % and counts, change vs previous period, daily spending chart with average line, 6-month income vs expense chart, insights (savings rate, biggest category, largest expense, pace); tap a category for its sub-category split, 12-month trend and transactions |
| **Budgets** | Overall or per-category budgets (weekly/monthly/yearly), progress with pace marker, "X left · Y/day for N days", over-budget warnings |
| **Accounts** | Cash, bank, cards…, starting balance, live balances, net worth, archive, delete with "move transactions to" |
| **Categories** | Parent/sub-categories, 80+ icons, colors, hide (archive), safe delete that moves transactions, reset to defaults without losing transaction history |
| **Recurring** | Auto-created on launch/resume (catches up after days offline), pause/resume, change amount; monthly rules on the 31st land on the last day of shorter months |
| **Data** | CSV export (opens in Excel/Sheets, UTF-8, formula-injection safe), full JSON backup & restore via the share sheet (Drive, email, Files) |
| **Security** | 4-digit app lock (salted SHA-256, never stored in plain text), fingerprint / Face ID, re-lock after 30 s in background, brute-force throttling |
| **Personalisation** | 14 languages (incl. Arabic RTL), 43 currencies, 6 date formats, first day of week, light/dark/system theme, 8 accent colors |

## Project layout

```
lib/
  main.dart                 starts StartupApp (ui/startup.dart): animated splash while settings,
                            database and recurring catch-up load
  app.dart                  MaterialApp, themes, localisation, LockGate
  core/                     app_info (name, developer, links), money (integer cents), dates/periods, calculator, icons, l10n, theme
  data/
    models.dart             Txn, TxCategory, Account, Budget, RecurringRule, TxFilter
    database.dart           schema, default seed data
    repository.dart         every SQL query (aggregations run in SQLite)
  state/
    settings_controller.dart  preferences, passcode, PIN lockout
    data_store.dart         category/account cache + single "data changed" signal
  services/backup_service.dart  CSV export, JSON backup/restore
  ui/                       home_shell, screens/, widgets/
assets/lang/*.json          translations (missing keys fall back to English)
assets/brand/               icon & splash PNGs rendered from the logo painter
website/                    landing page + privacy policy (Cloudflare Pages)
test/                       unit, database and end-to-end UI tests
```

## Build & run

Requires Flutter 3.47 / Dart 3.13 or newer.

```bash
flutter pub get
flutter test                 # unit, database and UI flow tests
flutter run                  # on a device/emulator
flutter build appbundle --release   # for Google Play
flutter build apk --release --split-per-abi   # ~20 MB APKs for sideloading
```

**Release signing:** create `android/key.properties` (git-ignored):

```
storeFile=C:/path/to/upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

Without it, release builds are signed with the debug key (fine for testing,
not for the Play Store). Keep the keystore safe: every future update must be signed
with the same key.

## Website & privacy policy

`website/` is deployed to Cloudflare Pages (project `pocketly`):

- Home: https://pocketly-98p.pages.dev/
- Privacy policy: https://pocketly-98p.pages.dev/privacy (opened from
  More → Privacy policy; URL in `lib/core/app_info.dart`)

Redeploy after editing:

```bash
npx wrangler pages deploy website --project-name pocketly --branch main
```

## Contributing

Contributions are welcome! Translations are the easiest way to start: missing keys fall back to English, so even a few translated lines help.

- Read the [contributing guide](CONTRIBUTING.md)
- Pick a [good first issue](https://github.com/mohsinmomin440/pocketly-expense-tracker/labels/good%20first%20issue)
- Ask questions in [Discussions](https://github.com/mohsinmomin440/pocketly-expense-tracker/discussions)

## Star history

[![Star History Chart](https://api.star-history.com/svg?repos=mohsinmomin440/pocketly-expense-tracker&type=Date)](https://star-history.com/#mohsinmomin440/pocketly-expense-tracker&Date)

## License

Pocketly is released under the [MIT License](LICENSE). © 2026 Mohsinali Momin.

## Author

Developed by **Mohsinali Momin** ([@mohsinmomin440](https://github.com/mohsinmomin440)) · Contact: mominmohsinali3245@gmail.com

Package id: `com.mohsinalimomin.pocketly`

If Pocketly helps you, please ⭐ star the repo. It helps others find it.
