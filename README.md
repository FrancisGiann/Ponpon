# PonPon

See where your pesos go with an offline budget tracker for Android.

**[Download v0.2.28 ARM64 APK](https://github.com/FrancisGiann/Ponpon/releases/download/v0.2.28/Ponpon-0.2.28-code2031-arm64.apk)** · Android 8.0+

## Screenshots

<table>
  <tr>
    <th>Today · Standard</th>
    <th>Today · Pixel Adventure</th>
  </tr>
  <tr>
    <td><img src="docs/media/screenshots/today-standard.png" alt="Today screen in the standard style" width="320"></td>
    <td><img src="docs/media/screenshots/today-adventure.png" alt="Today screen in Pixel Adventure style" width="320"></td>
  </tr>
  <tr>
    <th>Monthly budget</th>
    <th>Record an expense</th>
  </tr>
  <tr>
    <td><img src="docs/media/screenshots/monthly-budget.png" alt="Monthly spending compared with the budget" width="320"></td>
    <td><img src="docs/media/screenshots/expense-entry.png" alt="Expense entry with Food selected and wallet selection required to save" width="320"></td>
  </tr>
</table>

Screens show synthetic data in Flutter test renders.

## What you can do

- Record categorized expenses or income to a chosen wallet, or track transfers with before-and-after balances.
- Review and filter entries in History, track monthly spending against a budget, and manage recurring bills and loan repayments.
- Add optional home-screen widgets for entry shortcuts and enable a quiet, local daily reminder.
- Choose from several visual styles, including Pixel Adventure.

## Privacy

You enter transactions yourself. PonPon keeps records in app-private storage on your device and never moves real money. It works without an account or bank/GCash connection. Optional JSON backups are readable, and Android cloud/device backup is disabled.

## Build

Requires Flutter, the Android SDK, and JDK 21. Build an ARM64 APK with `flutter build apk --release --target-platform=android-arm64 --split-per-abi`.
