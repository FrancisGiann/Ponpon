# PonPon

A private, offline Android budget tracker for manually recorded PHP spending, income, transfers, bills, and personal loans. It tracks wallet balances; it never moves real money.

[Latest release: v0.2.28](https://github.com/FrancisGiann/Ponpon/releases/tag/v0.2.28) · [Download ARM64 APK](https://github.com/FrancisGiann/Ponpon/releases/download/v0.2.28/Ponpon-0.2.28-code2031-arm64.apk) · Android 8.0+

## Screenshots

| Today · standard | Today · Pixel Adventure |
| --- | --- |
| ![Today in the standard style](docs/media/screenshots/today-standard.png) | ![Today in Pixel Adventure](docs/media/screenshots/today-adventure.png) |

Screenshots use synthetic test data and Flutter renders, not connected wallets or device captures.

## Features

- Record expenses, income, and transfers in Cash, GCash, or custom wallets. Choose the wallet explicitly when saving.
- Review and correct entries in History; manage monthly budgets, recurring bills, and loan repayments in Plan and Loans.
- Use quick categories and optional launcher widgets to open entry forms. Optional scheduled allowance and quiet reminders stay on-device.
- Choose from several visual styles, including Pixel Adventure. Haptics and reduced motion have separate controls.

## Privacy

Records stay in app-private local storage. There is no account or bank/GCash connection. Optional JSON backups are readable; keep exported files private. Android cloud/device backup is disabled.

## Build

Requires Flutter, the Android SDK, and JDK 21. The app is Flutter/Dart with native Android widgets and reminders in Kotlin.

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform=android-arm64 --split-per-abi
```

The APK uses package `dev.giann.pocket_entry`. Flutter and Cupertino Icons are the direct runtime dependencies. See the [widget and income notes](docs/WIDGETS_INCOME_023.md), [reminder notes](docs/REMINDERS_024.md), and [v0.2.27 verification record](docs/RELEASE_027.md) for versioned implementation details.
