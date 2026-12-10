# BudgetWise

BudgetWise is an offline personal finance app. You can organize accounts, log income and expenses, track subscriptions and savings, and review spending without creating an online account. On Android, you can also record a transaction in Egyptian Arabic and review the recognized fields before saving.

This README describes the offline-ledger branch. Android is the build and verification target. The repository contains scaffolding for other Flutter platforms, whose feature parity has yet to be verified.

## What you can do

| Where | What you can do |
| --- | --- |
| Onboarding and Settings | Set up a local budget, edit a display name, choose English or Arabic, configure app lock and notification preferences, and manage CSV files. |
| Home and Accounts | See local balances and recent activity, manage cash, card, wallet, savings, or gold accounts, and move funds between compatible accounts. |
| Transactions | Enter an expense or income manually, review Egyptian Arabic voice drafts, confirm suggested transactions from eligible Android SMS messages, or import compatible CSV rows. |
| Categories and Savings | Organize income and expenses, set category budgets, and move money between a funding account and a linked savings account. |
| Subscriptions | See upcoming renewals and monthly or yearly commitments per currency, set reminders, and explicitly record a due payment. |
| Statistics | Explore a selected month and currency, compare income and expenses, and drill into recorded spending, savings, and subscription activity. |

See the [app specification](APP_SPEC.md) for feature rules and limits and the [feature flows](FEATURE_FLOWS.md) for flowcharts, UML models, and sequences.

## Project documentation

The full documentation set is indexed in [docs/OVERVIEW_AND_INDEX.md](docs/OVERVIEW_AND_INDEX.md), which links the specification, diagrams, setup instructions, offline voice docs, release progress, and the IEEE voice report. All diagrams (use case, activity, class, sequence, architecture, state machine) and implementation documentation are consolidated in [docs/BUDGETWISE_DIAGRAMS_AND_IMPLEMENTATION.md](docs/BUDGETWISE_DIAGRAMS_AND_IMPLEMENTATION.md).

## Run on Android

You need Flutter **3.47.9**, which CI pins, a configured Android SDK, a JDK supported by the Gradle toolchain, and an emulator or device on **Android 8.0, API 26** or newer. CI uses Java 17. Run commands from the repository root unless the snippet changes directories.

```sh
flutter pub get
flutter gen-l10n
flutter devices
flutter run -d DEVICE_ID
```

Replace `DEVICE_ID` with the ID shown by `flutter devices`. First-time dependency installation may require network access. You can use `flutter pub get --offline` after the required packages are cached. The running release app uses local data and bundled voice assets.

Build an Android debug APK for ARM64 devices and x86-64 emulators.

```sh
flutter build apk --debug --target-platform android-arm64,android-x64 --no-pub
```

The output is `build/app/outputs/flutter-apk/app-debug.apk`. Install in place with a matching signing key if you need to keep the emulator’s existing ledger. Use a disposable emulator or test profile for fresh-install, import, and recovery scenarios.

## Use offline voice entry

1. Open Home and tap the microphone action. You can choose the primary transaction action in **Settings → Preferences**.
2. Grant microphone permission when prompted. Say an income or expense in Egyptian Arabic, then stop the recording.
3. Check each draft’s values, including its amount, account, category, date, and type. Correct missing or uncertain values and confirm the items you intend to save.

BudgetWise bundles Moonshine Tiny Streaming Arabic and verifies it against the checked-in model checksums. Android captures PCM in memory and runs local inference after you stop. The parser proposes fields, and a transaction reaches the ledger only after confirmation and a local storage acknowledgment.

```sh
(cd android/app/src/main/assets/moonshine-ar-v1 && sha256sum -c SHA256SUMS)
```

The earlier [voice engineering record](OFFLINE_VOICE.md) describes model provenance, experiments, diagnostic flags, and the original recovery design. References there to cloud sync describe the older snapshot. A local IEEE PDF, LaTeX source, and build notes are available in `docs/reports/budgetwise-offline-voice/` in the implementation workspace. The report distinguishes acquired, evaluated, and upstream training data.

## Local data and permissions

- The app stores financial records, local identifiers, and recovery state using HydratedBloc. Shared preferences hold setting values, reminder settings, and related local metadata.
- A profile display name and the internal ledger owner ID serve separate purposes. Changing the display name leaves record ownership intact.
- Permissions control voice capture, Android SMS draft suggestions, local notifications, and optional biometric unlock. Manual entry remains available without microphone or SMS access.
- Android release configuration removes network access. Debug and profile builds retain Android’s network permission for Flutter tooling. The app can open the project author’s link in another app when you ask it to.
- You can import or export supported financial records from Settings. A CSV export is a portable copy of supported rows. Keep the original app data if you need settings, security preferences, recovery state, or records outside the selected export range.
- You can keep accounts in different native currencies. Statistics and recurring commitments show separate currency amounts. Fresh exchange rates are unavailable offline, and historical cross-currency movements can be read-only where a safe original debit cannot be reconstructed.

## Developer map

| Component | Location |
| --- | --- |
| App bootstrap, dependency graph, and navigation | [lib/main.dart](lib/main.dart), [lib/shared/app_providers.dart](lib/shared/app_providers.dart), [lib/routes/routes.dart](lib/routes/routes.dart) |
| Accounts and ledger | [lib/accounts](lib/accounts), [lib/transaction](lib/transaction), [lib/category](lib/category) |
| Voice capture, parsing, and review | [lib/sst](lib/sst), [Android native source](android/app/src/main/kotlin) |
| SMS suggestions, local jobs, and reminders | [lib/shared/utils](lib/shared/utils), [lib/notifications](lib/notifications) |
| Savings, subscriptions, and statistics | [lib/buckets](lib/buckets), [lib/subscriptions](lib/subscriptions), [lib/statistics](lib/statistics) |
| Settings and data exchange | [lib/settings](lib/settings), [lib/csv_export](lib/csv_export), [lib/l10n](lib/l10n) |

## Verify a change

```sh
dart format --output=none --set-exit-if-changed lib
flutter analyze
dart tool/voice_parser_evaluation.dart
dart tool/voice_reviewer_evaluation.dart
```

CI verifies formatting and analysis with the pinned SDK. The project temporarily disables the Flutter test suite. The standalone voice evaluations exercise parser and matching rules on authored transcripts and fixtures. Use an emulator or physical device to verify microphone permissions, recorded speech, and notification delivery.

For Android smoke checks, use disposable accounts and run with Wi-Fi and cellular data off. Exercise local startup and unlock, transaction review, renewal payment recovery, savings deposit and reversal, CSV handling, and notification scheduling. Compare both the records and balances after a relaunch. The [app specification](APP_SPEC.md#verification) separates recorded verification from checks still needed.
