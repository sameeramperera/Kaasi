# Kasi

**Make every cent count.**

A calm, modern expense tracker for Android, built with Flutter. Accounts, income, expenses, transfers, loans and clear analytics, in light and dark mode. It works anywhere in the world: no country-specific shops, banks or defaults, and the currency starts from the phone's region.

The screens follow the Kasi design canvas: https://claude.ai/artifact/Xd2uqZL15LPseUdimpYKSH
The app uses the Inter font and Material Symbols icons in place of the canvas's Plus Jakarta Sans and Phosphor icons.

## What works now

| Screen | Features |
|---|---|
| **First run** | Welcome → currency → your accounts (tick Cash, Bank, Savings, Mobile wallet or Credit card, rename each one right where its name shows, enter today's balance, or add your own) → Smart capture (Android: what it does, Turn on or Not now) → net worth summary. No accounts are made automatically. |
| **Home** | Total balance card with hide-amounts eye, money in and out this month, swipeable accounts row, today's entries |
| **+ menu** | Add expense, Add income, Scan a bill |
| **New entry** | Expense / Income / Transfer, "Paid to" / "Received from" (saved as the entry's title, with suggestions from your past entries), amount with quick sums (`1000+250`, `3×2.75`) and digit grouping as you type, category pages, New category and sub-categories, account and date tiles, an optional charge (saved as a Fees expense), note |
| **History** | Everything by month and day with totals and a summary card; search; filter sheets for period, type, category and account with a live "Show N entries" button |
| **Analytics** | Week / Month / Year, Spent and Saved, "Where it went" category tiles, 6-month income vs spent chart |
| **Accounts** | Add account (bank, cash & wallet or credit card, with icon, colour and starting balance), edit an account (tap it), archive an empty account and bring it back, delete an account no entry uses, credit card payment due day ("Due 15 Dec"), net worth (you have / you owe), Transfer, Lend & borrow (offers your own past names), Fix balance, Paid back in full or in parts |
| **Review** | Smart capture: payments read from bank, card and wallet notifications. Works for most banks worldwide: amounts in any currency and number style (1,234.56 · 1.234,56 · 1 234,56 · 12,34,567), money words in English, Spanish, Portuguese, French, German, Italian, Russian, Indonesian and Turkish. Each card shows the message; its name and amount can be fixed (pencil, or tap them), it can be flipped between money in and out or made a transfer between your accounts, moved to another account, given a charge, and an app can be marked "not a payment app". Nothing is added until you tap Add. |
| **Scan a bill** | + → Scan a bill: Google's document scanner, text read on the phone (ML Kit), total, date and shop found, then the Add screen opens filled in to check. |
| **Entries** | Tap any entry to edit it (amount, kind, category, accounts, date, note) or delete it; balances follow. Times show in your 12/24-hour format. |
| **Categories** | Settings → Categories: rename; Material icon (~310), emoji or your own photo; any colour; sub-categories (e.g. Bills › Electricity); archive and unarchive; delete a category or sub-category no entry uses (a main category goes with its sub-categories). Built-in ones too; Other, Other income and Fees always stay. |
| **Settings** | Preferences (theme, 12- or 24-hour time), General (categories, currency, Smart capture and the apps it skips), Your data, Connectivity (browser version), About |
| **Your data** | Daily automatic backup to a file you pick with Android's Save dialog, Back up now, Restore from a Kasi backup (.json) or an Excel file (.xlsx), export entries as CSV, Delete all data. Also in the browser version. |
| **In a browser** | Settings → Connectivity: open Kasi on a computer over your home Wi-Fi. A desktop layout with Overview, Transactions (with CSV export), Analytics, Accounts, Review and Settings, and an entry dialog. The phone serves it and keeps the data. |

## Offline and private

Kasi has no cloud account and sends nothing to any server. Release builds have the internet permission only for the opt-in browser version: it is off until you turn it on, listens on the Wi-Fi address only, answers home-network addresses only, checks the Host header, and asks for a 6-digit PIN that changes after 5 wrong tries. The page is served from the phone (no CDN).

Bills are read with ML Kit's on-device text model (bundled in the app); ML Kit's usage logging is removed. The document scanner screen comes from Google Play services on the phone. Smart capture reads notifications on the phone and keeps only the ones that look like payments. Categories are suggested from your own past entries (word by word), then from general shop words in several languages built into the app.

## Saved on the phone

Accounts, entries (with charges), loans, payments waiting in Review, and your categories and sub-categories are saved in a local SQLite database (`lib/data/kasi_db.dart`, tables `accounts`, `entries`, `categories`, `detections`; version 5). A deleted category keeps a `deleted` flag so a deleted built-in doesn't come back. Settings (theme, currency, time format, hidden amounts, skipped apps) are in shared preferences.

## Run it

```sh
flutter pub get
flutter run            # with an Android phone connected or an emulator running
flutter test           # store, database, parsers and screens
sh tool/build_apk.sh   # release APK with the browser version inside; in build/app/outputs/flutter-apk/
```

Release builds keep ML Kit's classes with R8 rules in `android/app/proguard-rules.pro`. Plugins' `lintVital` is skipped in `android/build.gradle.kts` (lint crashes on `image_picker`).

Other tools:

- `tool/gen_launcher_icons.sh` makes the launcher icons from `assets/brand/source/kasi-light.svg` and `kasi-dark.svg`.
- `tool/make_emoji_font.py` cuts `assets/fonts/KasiEmoji.ttf` from Noto Color Emoji.

## Project layout

```
lib/
  main.dart, app.dart        app start, theme mode, first run or the app
  theme/kasi_theme.dart      colours, light and dark tokens, text styles
  platform/                  phone or browser (platform_phone.dart / platform_browser.dart)
  data/
    models.dart              accounts, categories, entries, payments found, currencies
    kasi_store.dart          app state and calculations; writes every change to storage
    storage.dart, rows.dart  storage interface and table rows
    kasi_db.dart             SQLite tables on the phone
    remote_storage.dart      the browser version's storage: the phone's data over Wi-Fi
    kasi_data.dart           backup files
    spreadsheet_import.dart  restoring from Excel
    entries_csv.dart         CSV export
    history_filter.dart      History's filters
    bill_parser.dart         total, date and shop from a scanned bill
    notice_parser.dart       amounts and parties from bank notifications
    icon_catalog.dart, emoji_catalog.dart
  services/
    bill_scanner.dart, notification_capture.dart, icon_picture.dart
    lan_server.dart          the browser version's server on the phone
    backup_control.dart      automatic backup
  widgets/                   cards, buttons, sheets, amount keypad and parsing, colour picker, spending tiles
  screens/                   one file per phone screen; shell.dart has the bottom bar and + menu;
                             onboarding_screen.dart is the first run
  screens/web/               the browser version's desktop pages
tool/                        build_apk.sh, gen_launcher_icons.sh, make_emoji_font.py
assets/
  brand/                     app icon and logo
  icons/material/            Google Material Symbols SVGs (Rounded, filled, weight 400); licence in icons/LICENSE.txt
  flags/                     round country flags for currencies (circle-flags, MIT)
  fonts/                     Inter, 400–800, and KasiEmoji (a Noto Color Emoji cut); their SIL Open Font Licences
```

## Credits

- Icons: [Google Material Symbols](https://fonts.google.com/icons), Rounded filled, Apache License 2.0
- Flags: [circle-flags](https://github.com/HatScripts/circle-flags), MIT licence
- Font: [Inter](https://rsms.me/inter/), SIL Open Font Licence 1.1
- Emoji: [Noto Color Emoji](https://github.com/googlefonts/noto-emoji), SIL Open Font Licence 1.1

The Inter, Material Symbols and circle-flags licences are shown in the app under Settings → Open-source licences. The emoji font's licence is in `assets/fonts/NotoEmoji-OFL.txt` but not yet listed in the app.
