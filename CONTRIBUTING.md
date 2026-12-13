# Contributing to Pocketly

Thanks for helping make Pocketly better! Every contribution counts: code,
translations, bug reports, design ideas and documentation.

## Ways to contribute

- 🌍 **Translate**: Pocketly speaks 14 languages, and many longer strings are
  still English-only. Look for issues labelled
  [`translation`](../../labels/translation) or `good first issue`.
- 🐛 **Report bugs** with the [bug report form](../../issues/new/choose).
- 💡 **Suggest features** in [Discussions](../../discussions) or with the
  feature request form.
- 🧑‍💻 **Write code**: pick an open issue, comment that you are working on it,
  and open a pull request.

## Development setup

1. Install [Flutter](https://docs.flutter.dev/get-started/install) 3.47+ (Dart 3.13+).
2. Fork and clone the repo, then:

   ```bash
   flutter pub get
   flutter analyze   # must report no issues
   flutter test      # all tests must pass
   flutter run       # on a device or emulator
   ```

## Project structure

| Path | What lives there |
|---|---|
| `lib/core/` | money (integer cents), dates, calculator, icons, l10n, theme |
| `lib/data/` | models, SQLite schema, every SQL query (`repository.dart`) |
| `lib/state/` | settings and the shared data store |
| `lib/ui/` | screens and widgets |
| `assets/lang/` | translations (`en.json` is the source of truth) |
| `test/` | unit, database and UI flow tests |
| `website/` | landing page and privacy policy |

## Adding or fixing a translation

1. Open `assets/lang/<code>.json` (for example `hi.json`).
2. Copy any missing key from `assets/lang/en.json` and translate the value.
   Keep placeholders such as `{n}` or `{s}` unchanged.
3. Missing keys fall back to English automatically, so partial
   translations are welcome.

## Pull request checklist

- [ ] `flutter analyze` reports no issues
- [ ] `flutter test` passes, with a test added for new logic or bug fixes
- [ ] User-facing text goes through `context.tr(...)`, with the key in `en.json`
- [ ] Privacy stays intact: no network calls, analytics or tracking

## Ground rules

Pocketly is **offline and private by design**. Pull requests that add
internet access, analytics, ads or tracking will not be accepted.

Please follow our [Code of Conduct](CODE_OF_CONDUCT.md).
