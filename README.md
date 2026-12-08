<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/brand/kasi-dark.png">
  <img src="assets/brand/kasi-light.png" width="112" alt="Kasi">
</picture>

# Kasi

<sub><i>Kasi (කාසි)</i> · "coins" in Sinhala</sub>

**Make every cent count.**

Kasi is a free, open-source, local-first personal finance app designed to help you track, organize, and understand your finances while keeping your financial data on your device.

[![Version](https://img.shields.io/github/v/release/sameeramperera/Kasi?label=version&color=2F6BFF)](https://github.com/sameeramperera/Kasi/releases/latest)
[![Android](https://img.shields.io/badge/Android-7%2B%20(API%2024)-3DDC84)](#phones-and-browsers)
[![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)](#building-from-source)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow)](LICENSE)
[![Built with Claude Code](https://img.shields.io/badge/Built%20with-Claude%20Code-D97757?logo=claude&logoColor=white)](https://claude.com/claude-code)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/home-light.png">
    <img src="docs/screens/home-dark.png" width="30%" alt="Home: total balance, money in and out this month, accounts and today's entries">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/new-entry-light.png">
    <img src="docs/screens/new-entry-dark.png" width="30%" alt="New entry: Expense, Income or Transfer, who it was paid to, the amount on the keypad and the category">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/review-light.png">
    <img src="docs/screens/review-dark.png" width="30%" alt="Review: a payment found in a bank notification, with its suggested category, waiting to be added">
  </picture>
  <br>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/analytics-light.png">
    <img src="docs/screens/analytics-dark.png" width="30%" alt="Analytics: spent and saved this month, your accounts, where the money went by category, and the last six months">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/habits-light.png">
    <img src="docs/screens/habits-dark.png" width="30%" alt="Your money habits: Spendable until payday after bills, essentials, the savings goal and a safety buffer, and the Spending fingerprint">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/accounts-light.png">
    <img src="docs/screens/accounts-dark.png" width="30%" alt="Accounts: net worth split into cash and assets, what you have and what you owe, and every account">
  </picture>
  <br>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/subscriptions-light.png">
    <img src="docs/screens/subscriptions-dark.png" width="30%" alt="Subscriptions: what they cost a month, a bubble per service with its logo and price, and the next payment">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/quick-split-light.png">
    <img src="docs/screens/quick-split-dark.png" width="30%" alt="Quick split: the bill, what each person had and pays with tax and service shared in proportion, and what Kasi will record">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/history-light.png">
    <img src="docs/screens/history-dark.png" width="30%" alt="History: every entry by month and day with totals, search and filters">
  </picture>
</p>

<details>
<summary><b>Show the desktop screenshots</b></summary>

<br>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/desktop-overview-light.png">
    <img src="docs/screens/desktop-overview-dark.png" width="49%" alt="Browser Overview: balance, month totals, cash flow chart, where it went, recent entries and accounts">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/desktop-transactions-light.png">
    <img src="docs/screens/desktop-transactions-dark.png" width="49%" alt="Browser Transactions: every entry in one table with filters, totals and CSV export">
  </picture>
  <br>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/desktop-analytics-light.png">
    <img src="docs/screens/desktop-analytics-dark.png" width="49%" alt="Browser Analytics: income, spent, saved and daily average, accounts, income and spending by month">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/desktop-accounts-light.png">
    <img src="docs/screens/desktop-accounts-dark.png" width="49%" alt="Browser Accounts: net worth, what you have split into cash and assets, each account and its activity">
  </picture>
  <br>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/desktop-review-light.png">
    <img src="docs/screens/desktop-review-dark.png" width="49%" alt="Browser Review: found payments on the left, the selected one on the right with name, amount, type, category and account">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/screens/desktop-subscriptions-light.png">
    <img src="docs/screens/desktop-subscriptions-dark.png" width="49%" alt="Browser Subscriptions: the monthly cost, a bubble per service and the next payment">
  </picture>
</p>

</details>

</div>

## Why Kasi?

Knowing where your money goes shouldn't mean handing your finances to someone
else. Kasi works without sign-up or a bank login, and your data stays on your
phone. With Kasi, you can:

- **Quick entries:** Quickly record expenses, income, and transfers, even from a home-screen widget, and undo a save right from its message.
- **Smart capture:** Automatically detect payment notifications and review them before adding. Teach Kasi your bank's messages with templates (money out, money in or transfers), link card and account numbers to accounts, set rules that rename shops and pick categories, and test any message before it arrives.
- **Scan a bill:** Scan bills to automatically fill in amounts, dates, and shop details, with the open-source PaddleOCR reader you turn on in Settings.
- **Manage everything:** Track bank accounts, savings accounts, cash, wallets, credit cards, loans with due dates, and assets such as property, vehicles and gold, all adding up to your net worth. Kasi asks before a save takes an account below zero.
- **Subscriptions:** See what renews and when, pick popular services by their logo, get a reminder before a renewal, and add a month's payment to your spending in one tap.
- **Quick split:** Split a bill with friends, equally or by what each person had with tax and service shared fairly, share it as a picture, and keep track of who owes whom.
- **Stay on track:** A morning check of your balances, plus optional reminders: an evening nudge when nothing was written, a daily balance check, loan due dates, and payments waiting for review. Every reminder and backup is also listed under the bell in Kasi.
- **Understand your money:** Explore spending, savings, categories, and income through clear insights. Spendable shows what you can spend until payday after bills, essentials and your savings goal, and Spending fingerprint shows how you spend.
- **Find anything:** Search and filter your financial history with ease.
- **Make it yours:** Customize categories, icons, colours, and subcategories.
- **Use it on desktop:** Use Kasi from your computer or other devices connected to the same local network as your phone.
- **Own your data:** Automatic backups, restore options, CSV exports, and an optional fingerprint lock.
- **Your way:** Supports any currency, time formats, the first day of the week, light or dark themes, and your wallpaper's colours on Android 12+.

## Get started

1. **Install Kasi:** Download `kasi-vX.Y.Z-arm64-v8a.apk` from the [latest release](https://github.com/sameeramperera/Kasi/releases/latest) and install it. That file suits nearly every phone; `armeabi-v7a` is for old 32-bit phones and `x86_64` for emulators and Chromebooks. Not sure? `kasi-vX.Y.Z-universal.apk` works on all of them, but is twice the size.
2. **Set up your finances:** Choose your currency, select your accounts, and enter their current balances.
3. **Enable smart capture (optional):** Allow notification access to automatically detect payments. You can enable it later in Settings.
4. **Turn on bill scanning (optional):** In Settings > Bill scanning, download the text reader once (31 MB). Scanning needs a 64-bit phone with Android 8 or later.
5. **Start tracking:** Tap the **+** button to add your first entry.

<details>
<summary><b>Verify your download (optional)</b></summary>

<br>

Every APK in a release has its SHA-256 next to it (for example `kasi-vX.Y.Z-arm64-v8a.apk.sha256`). Check it with `sha256sum -c kasi-vX.Y.Z-arm64-v8a.apk.sha256`.

Release APKs are signed with this certificate, and Android refuses an update signed with any other:

```
SHA-256: F5:6F:EC:22:78:D5:FB:B9:AA:56:F8:02:EE:92:0A:90:EA:1E:B5:7E:4C:1E:69:3A:7A:86:5A:8D:EC:DE:B9:CA
```

Check it with `apksigner verify --print-certs kasi-vX.Y.Z-arm64-v8a.apk` (Android SDK build-tools).

</details>


## Privacy and permissions

Kasi has **no account, no cloud and no tracking**. Everything stays on your phone unless you export it or save a backup somewhere else.

> [!NOTE]
> **Bill scanning downloads its text reader once.** When you turn scanning on in Settings, Kasi downloads the
> [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR) PP-OCRv6 models (31 MB) from PaddlePaddle's Hugging Face
> page and checks them against known checksums. That is the only thing Kasi ever downloads; your bills are read on
> your phone and never uploaded. All of Kasi, scanning included, is open source.

<details>
<summary><b>Every permission, and why</b></summary>

<table>
<tr><td><code>INTERNET</code></td><td>For the browser version over your Wi-Fi, and to download the bill-scanning reader once when you turn it on. Kasi sends none of your data anywhere.</td></tr>
<tr><td><code>BIND_NOTIFICATION_LISTENER_SERVICE</code></td><td>Lets Android hand Kasi new notifications for Smart capture, once you allow notification access.</td></tr>
<tr><td><code>FOREGROUND_SERVICE</code>, <code>WAKE_LOCK</code></td><td>Used by Android's WorkManager so the daily backup can finish.</td></tr>
<tr><td><code>POST_NOTIFICATIONS</code></td><td>For the reminders you turn on. Kasi asks when you turn the first one on, or when the first payment arrives for review.</td></tr>
<tr><td><code>USE_BIOMETRIC</code></td><td>For App lock, if you turn it on in Settings: your fingerprint or screen lock opens Kasi.</td></tr>
<tr><td><code>CHANGE_BADGE</code> (Honor and Huawei)</td><td>To show how many payments wait for review on the app icon, on launchers that need it.</td></tr>
<tr><td><code>RECEIVE_BOOT_COMPLETED</code></td><td>To schedule the daily backup and the reminders again after the phone restarts.</td></tr>
</table>

</details>

## Building from source

Needs Flutter 3.50 or newer and the Android SDK.

```sh
flutter pub get
flutter run                          # with an Android phone connected or an emulator running
flutter test                         # store, database, parsers and screens
sh tool/build_apk.sh                 # release APKs with the browser version inside
```

Bill scanning uses a trimmed copy of the `paddle_ocr_native` plugin in `packages/paddle_ocr_native`; its
`KASI.md` says what changed. The models aren't in the repository or the APK: the app downloads them.

`build_apk.sh` builds the browser version first and packs it into the app, then
builds a universal release APK and one per processor type (arm64-v8a,
armeabi-v7a, x86_64) in `build/app/outputs/flutter-apk/`. With the release key in `android/key.properties`,
it also writes `build/kasi-vX.Y.Z-<type>.apk` and a `.sha256` for each; without
it, the APKs are signed with your debug key.

## License

Kasi is released under the [MIT License](LICENSE). The bundled fonts, icons and
flags keep their own licences, in their folders under `assets/`. Service logos come
from [Simple Icons](https://simpleicons.org) (CC0); the brands remain their owners'
trademarks. Bill scanning uses PaddleOCR (Apache 2.0), ONNX Runtime (MIT) and
OpenCV (Apache 2.0), listed with their licences on Kasi's About screen.
