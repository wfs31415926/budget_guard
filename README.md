# budget_guard · 预算管家

A 28-day cycle budget keeper for personal spending, built with Flutter (Android).

[中文说明](README.zh-CN.md) · [Changelog](CHANGELOG.md)

## What it does

Money arrives monthly but is spent weekly. This app turns a monthly allowance into a
**28-day cycle** with fixed category limits, so you always know how much is left today and
whether you are spending faster than planned.

Two ledgers are kept apart and never mixed:

| Ledger | Per cycle | Per week | Notes |
| --- | --- | --- | --- |
| Transport | ¥260 | ¥65 | Separate book, not part of pocket money |
| Pocket money | ¥500 | ¥85 | Breakfast / daily goods / snacks / games / buffer |
| **Total** | **¥760** | | |

Pocket money splits into nine categories (breakfast 120, weekend eating-out 120, daily
goods 40, snacks 40, phone 29, data 10, games 49, buffer 92). Categories are editable:
limits can be moved from the buffer, or squeezed proportionally out of every other
category, always rounded to whole yuan so the sum stays exact.

## Features

- **Home** — remaining budget with a progress bar that turns amber above your warning
  threshold and red when overspent; weekly pocket money and transport balance; a two-column
  "daily budget vs daily spent" table for pocket money and transport; per-category progress.
- **Add record** — category, amount, note, and an optional back-dated timestamp (past only).
- **Refunds** — refund any expense from the records page, including partial refunds several
  times; all statistics use the signed net amount.
- **Records** — grouped by cycle (current cycle highlighted) and by day; each entry can be
  refunded or deleted.
- **Statistics** — donut chart with week / whole-cycle / previous-cycle ranges, tap a slice to
  focus one category (and expand its transactions for that window), colour-coded legend.
- **Settings** — cycle start date (with confirmation), total limits (recalculated
  proportionally), create / rename / delete categories, warning threshold slider, and a
  separate destructive-actions section with typed confirmation.

## Build and install

```bash
flutter pub get
flutter analyze
flutter test                       # 32 widget tests
powershell -File tool/build_release.ps1
adb install -r dist/budget_guard-<version>-arm64.apk
```

`tool/build_release.ps1` reads the version from `lib/models.dart`, builds an arm64-only
release APK (~16.5 MB instead of ~49 MB for the fat APK) and archives it to `dist/`.
For 32-bit devices build with `--target-platform android-arm`.

## Layout

```
lib/
  main.dart
  models.dart          # CategoryDef, SpendRecord, palette, version
  store.dart           # cycle, categories, records, all roll-up maths
  typography.dart      # AppType type scale
  widgets/section_header.dart
  pages/
    home_page.dart
    add_record_page.dart
    records_page.dart
    stats_page.dart
    settings_page.dart
    budget_dialogs.dart
test/widget_test.dart
tool/build_release.ps1 # arm64 release + archive
tool/make_icon.py      # generates the adaptive launcher icon
```

## Known limitations

- Data lives only in `shared_preferences` on the device: no export, no backup, lost on
  uninstall.
- Light theme only.
- Amounts are `double` and displayed with two decimals.

## License

No license file yet — all rights reserved until one is added.
