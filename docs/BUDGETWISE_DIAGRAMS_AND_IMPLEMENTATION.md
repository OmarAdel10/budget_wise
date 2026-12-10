# BudgetWise diagrams and implementation documentation

This document consolidates all nine required documentation deliverables into a single renderable file:

| # | Deliverable | Section |
|---|-------------|---------|
| 1 | Deterministic functional & non-functional requirements with IDs & acceptance criteria | Requirements |
| 2 | UML use case diagram | Use Case Diagram |
| 3 | Structured use case scenarios | Use Case Scenarios |
| 4 | Activity diagrams | Activity Diagrams |
| 5 | Class diagrams | Class Diagrams |
| 6 | Sequence diagrams | Sequence Diagrams |
| 7 | Architecture views (logical, physical, deployment) | Architecture Views |
| 8 | State machine diagrams | State Machine Diagrams |
| 9 | Implementation documentation | Implementation |

All diagrams use Mermaid and are renderable in GitHub Markdown. Claims are grounded in `FEATURE_FLOWS.md`, `APP_SPEC.md`, and the current source under `lib/`.

## Requirements

Requirement ID scheme: `BW-FN-*` functional, `BW-NF-*` non-functional,
`BW-VR-*` verification records, `BW-OC-*` outstanding checks.

### Functional requirements

**BW-FN-001 — Local-first startup.** The app reads local preferences and
hydrated storage before opening. Routes to onboarding or device-local passcode
screen when needed; after gates, Home is the main tab.
- Acceptance: cold launch opens Home without network; storage not ready shows
  retry; onboarding incomplete shows onboarding screen; local lock enabled
  requires passcode/biometric before Home; Android reports `onLocalAppDrawn`
  marker after local app can draw.
- Source: `lib/main.dart` `AppBootstrapper`.

**BW-FN-002 — Onboarding preserves existing data.** Onboarding collects initial
income, currency, category choices. Existing settings and stored records kept
on upgrade.
- Acceptance: hydrated snapshots read; account and transaction IDs preserved;
  local owner may adopt single legacy owner; unmatched legacy records intact.
- Source: `lib/shared/data/local_ledger_owner.dart` `LocalLedgerOwner.restore()`.

**BW-FN-003 — Optional biometric unlock.** Uses device authentication API. When
enabled, local app lock protects UI. Device-level security via OS device lock
and storage.
- Acceptance: local auth enabled shows passcode/biometric before Home; display
  name does not alter ledger IDs or recovery ownership; app lock/biometric
  settings remain local.
- Source: `lib/auth/view/screens/local_auth_screen.dart`.

**BW-FN-004 — Main tabs.** Home, Subscriptions, Savings, Statistics, Settings.
Accounts and category management open through related screens/sheets.
- Acceptance: MainScreen exposes five tab destinations; account/category
  screens reachable from Home or Settings.
- Source: `lib/main_navigation/view/screens/main_screen.dart`.

**BW-FN-005 — Editable local display name.** Stored locally; does not alter
ledger IDs or recovery ownership.
- Acceptance: display-name edit survives cold restart; changing display name
  leaves record ownership intact.
- Source: `lib/settings/view_model/settings_view_model.dart`.

**BW-FN-006 — Persisted preferences.** Language, currency display, review/entry
controls, calendar boundaries, local security, notifications persisted.
- Acceptance: language selection reflected after restart; default currency
  persists; notification preferences persist and control scheduling.
- Source: `lib/settings/data/repositories/settings_repository.dart`;
  `shared_preferences`; `HydratedBloc`.

**BW-FN-007 — Primary Home action choice.** User picks whether primary Home
action opens voice capture or manual entry sheet. Alternative stays available.
- Acceptance: input-mode switch under Preferences swaps floating action and
  shortcut between voice and manual entry; both actions always available.
- Source: `OFFLINE_VOICE_PROGRESS.md` "Home recording preference";
  `lib/home/view/screens/home_screen.dart`. Platform-dependent: Android only.

**BW-FN-008 — Account types.** Cash, card, wallet, savings, gold. Account-specific
fields: wallet provider, card details (expiry, limit), locally entered gold info.
- Acceptance: `AccountType` enum: cash, card, saving, wallet, gold; wallet
  exposes provider field; card exposes expiry/limit/brand/holder/number;
  gold exposes karat/weight/price per gram.
- Source: `lib/accounts/data/models/account_model.dart` `AccountType`,
  `AccountModel`.

**BW-FN-009 — Native currency balances.** Balances kept in native currency.
All-accounts summary uses default-currency subtotal.
- Acceptance: each account has currency + balance; Statistics/commitments show
  separate currency amounts; fresh exchange rates unavailable offline;
  historical foreign-currency records read-only where original debit not
  stored.
- Source: `account_model.dart` `currency`, `balance`.

**BW-FN-010 — Account selection for ledger actions.** Select account for
income/expense/transfer. Goal-linked account or savings account with balance
cannot be deleted directly.
- Acceptance: account dropdown required for income/expense/transfer forms;
  deletion of savings account with balance != 0 rejected; deletion of account
  referenced as savings goal source/saving account rejected.
- Source: `account_view_model.dart` `canDeleteAccount()`.

**BW-FN-011 — Transfers as paired linked legs.** Transfers stored as paired
linked legs. Statistics excludes system balance changes and transfer legs from
income/expense. Savings movements share ledger with distinct contribution
category.
- Acceptance: transfer creates two records sharing `transferGroupId`;
  Statistics cash flow excludes transfer legs; savings contributions appear
  under distinct contribution category.
- Source: `transaction_model.dart` `transferGroupId`.

**BW-FN-012 — Currency matching on transfers.** Match transaction currency to
selected account. Require matching currency on new transfers.
- Acceptance: transfer between different currencies rejected; historical
  foreign-currency records visible but read-only.
- Source: `account_view_model.dart` `applySavingsMovement()` currency checks;
  `transaction_view_model.dart`.

**BW-FN-013 — Low-balance and card-expiry alerts.** Local, controlled by
settings.
- Acceptance: low-balance alert fires only when `lowBalanceAlertEnabled` and
  `allNotificationsEnabled` true; card-expiry reminder scheduled only when
  corresponding setting enabled.
- Source: `account_view_model.dart` `_notifyLowBalance()`,
  `_reconcileAccountNotifications()`.

**BW-FN-014 — Manual entry.** Choose income/expense, enter amount/date, select
account. Category optional. Ledger records accepted changes locally, updates
balance. Uncategorized entry counts toward cash flow.
- Acceptance: form accepts amount/date/account/optional category; balance
  updated locally after acceptance; uncategorized entries appear in uncategorized
  breakdown and count toward cash flow.
- Source: `lib/transaction/view_model/transaction_view_model.dart`;
  `APP_SPEC.md` §Manual entry.

**BW-FN-015 — Voice entry (Android).** Android captures bounded mono PCM16 at
16 kHz, normalizes audio, runs bundled Moonshine Arabic model on worker.
Obtains transcript after stop, parses amounts/currencies/cues/descriptions/dates,
matches eligible category/account suggestions from local state. Preserves
ambiguity for review. User can correct/remove/confirm drafts.
- Acceptance: recording bounded 0.5–30 s; transcript obtained after stop;
  drafts shown; amounts/currencies/cues/descriptions/dates parsed; category/
  account suggestions use current local data; missing/uncertain values left
  for review; mismatched currencies require explicit correction; user can
  edit/remove/confirm drafts.
- Source: `lib/sst/data/service/voice_input.dart`; `lib/sst/data/parser/`;
  `lib/sst/view/screens/voice_transaction_sheet.dart`. Platform-dependent:
  Android only; Moonshine model bundled in assets.

**BW-FN-016 — Voice local confirmation and recovery.** For confirmed items,
transaction journal stores stable ID and checked payload before balance
application. Account store records applied marker alongside balance.
Transaction store publishes record and acknowledges completion. Recovery reuses
IDs and verifies account/currency/owner/payload. Items confirmed in a group
advance independently and in order.
- Acceptance: stable ID prevents duplicate creation; balance applied once and
  marker persisted before publication; recovery verifies account/currency/
  owner/payload before proceeding; failed item in group leaves later items
  unsaved.
- Source: `account_view_model.dart` `applySavingsMovement()`,
  `releasePublishedVoiceBalance()`, `verifyVoiceAccountOwner()`;
  `OFFLINE_VOICE.md` §Local confirmation.

**BW-FN-017 — SMS drafts and merchant rules (Android).** Android inspects
eligible incoming messages when SMS access granted. Parses supported financial
notifications, stores suggestions for review. Eligible merchant rules suggest
category during review. Background drafts appear after relaunch. Confirm/decline
explicitly. Mismatched/unresolved record requires correction before balance
affected. Merchant rules local.
- Acceptance: SMS drafts require SMS permission; drafts queued for review;
  merchant hints looked up from local rules; confirmation validates account/
  currency/category; declined drafts leave ledger unchanged.
- Source: `lib/shared/utils/sms_service.dart`, `sms_parser.dart`,
  `merchant_category_learning_repository.dart`; `sms_draft_model.dart`.
  Platform-dependent: Android SMS API.

**BW-FN-018 — CSV exchange.** Settings provides import/export via device file
picker. Schema: `Date,Entry Type,Financial Type,Title/Name,Amount,Currency,
Category,Account,Notes/Details`. Export takes date range, includes transaction/
subscription/savings contribution rows. Import validates structure/fields,
builds local candidates, checks duplicates, delegates accepted rows to BLoCs.
- Acceptance: export produces nine-column schema for date range; import
  validates columns/rows, invalid shows import error; duplicates skipped;
  accepted rows dispatched through feature BLoCs.
- Source: `lib/csv_export/service/csv_service.dart`;
  `lib/csv_export/view_model/csv_bloc.dart`.

**BW-FN-019 — Categories and budgets.** Define income/expense categories and
optional monthly expense limits. Budget alert counts qualifying ledger expenses
in budget currency for current month. Skip transfers/system entries. Reaching
threshold shows in-app warning and local notification when allowed. Opening
alert routes to category details if ID resolves.
- Acceptance: categories have optional monthly budget amount; budget alerts
  count qualifying expenses in budget currency for current month; transfers/
  system entries excluded; threshold crossing can post local notification;
  opening alert routes to category details when ID resolves.
- Source: `lib/category/view_model/category_view_model.dart`;
  `APP_SPEC.md` §Categories and budgets.

**BW-FN-020 — Subscription model.** Active subscription links payment account,
expense category, native currency, billing rule, due date. Show upcoming
renewals in due-date order; monthly/yearly commitment estimates grouped by
currency. Billing recurrence keeps intended day where possible, clamps for
shorter months.
- Acceptance: subscription has accountId, categoryId, nextBillingDate,
  billingDay, currency; renewals shown in due-date order; commitment estimates
  grouped by currency; recurrence clamps day for shorter months.
- Source: `lib/subscriptions/data/models/subscription_model.dart`;
  `subscription_view_model.dart`; `lib/shared/utils/billing_utils.dart`.

**BW-FN-021 — Explicit due-payment recording with idempotent recovery.** Record
due payment explicitly. Receipt key derived from subscription ID and scheduled
occurrence. Transaction writer first acknowledges durable ledger and balance
change. Only then does subscription advance next due date. Following interrupted
attempt, existing receipt completes schedule update without second debit.
Ordinary transaction actions cannot edit/delete receipt independently of its
subscription. Paused subscriptions skip future reminder scheduling until
reactivated.
- Acceptance: receipt key derived from subscription ID + occurrence; ledger/
  balance acknowledged before next due date advances; interrupted attempt
  retried using existing receipt without second debit; receipts cannot be
  edited/deleted independently of subscription.
- Source: `subscription_view_model.dart`;
  `lib/shared/data/local_ledger_owner.dart`.

**BW-FN-022 — Savings goal model.** Goal records target, deadline, source
account, linked savings account. Same native currency and valid local
ownership. Plan tracks scheduled days and completion. Changing plan does not
transfer money.
- Acceptance: `SavingGoalModel` has sourceAccountId, savingAccountId,
  targetAmount, completedDays; source/saving accounts share native currency;
  account ownership validated against ledger owner ID; editing plan does not
  move money.
- Source: `lib/buckets/data/models/saving_goal_model.dart`;
  `buckets_view_model.dart`; `APP_SPEC.md` §Savings plans and movements.

**BW-FN-023 — Contributions, reversals, idempotent journaling.** For new/
changed contribution, calculate minor-unit delta from saved receipt. Journal
movement, validate accounts and available balance, update both balances,
append linked ledger legs with deterministic IDs. Publish goal and receipt once
writes acknowledge. Startup recovery checks journal/markers to complete
interrupted work. Reversal uses recorded amount. Funded days remain visible
after plan changes. Legacy completed day whose funded amount cannot be verified
may remain read-only.
- Acceptance: contribution validates both accounts/currencies/balances; paired
  balance deltas applied once; linked ledger legs appended once with
  deterministic IDs; reversal uses recorded amount to restore both balances;
  startup recovery resumes interrupted journal entries.
- Source: `account_view_model.dart` `applySavingsMovement()`,
  `holdSavingsMovement()`, `releaseSavingsMovement()`;
  `lib/buckets/data/models/savings_movement.dart`.

**BW-FN-024 — Statistics views.** Choose month and native currency. Cash-flow
graph and category breakdown use locally recorded transactions. Transfers and
system movements excluded from ordinary income/spending. Subscription expense
charts use recorded payments independently of projected commitments. Savings
view derives net contributions from linked ledger activity including reversals.
Historical spending with unavailable category visible in uncategorized group.
Drilldowns keep selected time period and currency.
- Acceptance: Statistics filters by month and native currency; transfers/system
  movements excluded from income/spending totals; uncategorized history
  included in uncategorized group; drilldowns preserve selected month/currency.
- Source: `lib/statistics/view_model/statistics_view_model.dart`;
  `statistics_screen.dart`; `APP_SPEC.md` §Statistics.

**BW-FN-025 — Local notifications.** App schedules reminders on device. Master
preference and feature settings control daily transaction reminders, subscription
renewals, savings reminders, category budget alerts, card expiry alerts.
Permission checks respect platform settings. OS may deliver inexact reminders
later than target time.
- Acceptance: master preference and individual feature settings control reminder
  scheduling; budget threshold crossing can post local notification; permission
  checks respect platform settings.
- Source: `lib/notifications/view_model/notification_bloc.dart`;
  `lib/shared/utils/background_tasks.dart`; `APP_SPEC.md` §Notifications and
  routing. Platform-dependent: Android.

**BW-FN-026 — Notification payload routing.** When OS opens app for
notification, pending payload can wait behind startup/local unlock. Home shell
routes supported account/category/SMS/subscription/savings/transaction payloads
to related screen or sheet.
- Acceptance: notification payloads stored and delivered after app readiness;
  supported payload types route to related screen or sheet.
- Source: `main_screen.dart`; `notification_repository.dart`.

### Non-functional requirements

**BW-NF-001 — Offline operation.** App operates without network access. Android
release removes network access. Debug/profile retain network permission for
Flutter tooling.
- Acceptance: release APK manifest excludes INTERNET permission and Firebase
  entries; all financial operations use local storage; voice inference runs
  locally on device; no audio submitted to inference service.
- Source: `android/app/src/main/AndroidManifest.xml`;
  `voice_input.dart`; `APP_SPEC.md` §Product and platform.

**BW-NF-002 — Local data storage.** Financial records, local identifiers,
recovery state use HydratedBloc. Shared preferences hold settings, reminder
settings, local metadata. Display name and ledger owner ID separate purposes.
- Acceptance: account/transaction/category/savings/subscription state hydrated
  to local storage; ledger owner ID separate from editable display name;
  merchant rules remain local.
- Source: `lib/shared/app_providers.dart` `AppProviders.initProviders()`;
  `local_ledger_owner.dart`; `hydrated_bloc`, `shared_preferences`.

**BW-NF-003 — Android target.** Android is build/verification target. Minimum
API 26. Flutter 3.47.9 pinned by CI.
- Acceptance: `minSdkVersion` is 26; Flutter SDK constraint `^3.10.1`, CI pins
  3.47.9; debug APK builds for android-arm64 and android-x64.
- Source: `pubspec.yaml`; `android/app/build.gradle.kts`; README "Run on
  Android".

**BW-NF-004 — Localization.** Supports English and Arabic interface text.
- Acceptance: `supportedLocales` includes `en` and `ar`; `AppLocalizations.delegate`
  registered; Arabic RTL layout supported.
- Source: `lib/main.dart` `supportedLocales`; `lib/l10n/`;
  `APP_SPEC.md` §Product and platform.

### Verification records (observed evidence)

| ID | Evidence | Status |
|----|----------|--------|
| BW-VR-001 | `flutter analyze --no-pub` exit 0, no issues | Verified |
| BW-VR-002 | Local notification milestone — debug APK installed without clearing data; Daily Reminder/master controls toggled alarm 7000 → 0 → 1 | Verified on emulator |
| BW-VR-003 | Offline app/profile — debug APK installed over emulator data with Wi-Fi/mobile data disabled; Home retained EGP 1,000; display-name edit survived cold restart; release manifest excludes INTERNET/Firebase | Verified on emulator |
| BW-VR-004 | Local finance integration — strict analyzer/formatting/parser replays/recurrence/savings checks passed; final debug candidate retained Home/Statistics after reinstall and five offline cold launches | Verified on emulator |
| BW-VR-005 | Savings ledger — EGP 1 contribution moved and reversed; combined balance stayed EGP 1,000; Home cash flow excluded both movements | Verified on emulator |
| BW-VR-006 | Subscription renewal — EGP 25 payment produced one receipt, advanced due date by one occurrence, left EGP 975 | Verified on emulator |
| BW-VR-007 | Statistics UI — December receipt in EGP expense drilldown and paid-subscriptions total; January showed zero expenses/empty state | Verified on emulator |
| BW-VR-008 | Manual expense — EGP 2 expense saved without category; combined spending EGP 32; balance EGP 968; final build reopened with EGP 32 expenses/EGP 25 paid subscriptions | Verified on emulator |
| BW-VR-009 | Voice model checksums — 8/8 matched via `sha256sum -c SHA256SUMS` | Verified |
| BW-VR-010 | Voice parser evaluation — 46/46 authored fixtures matched | Verified |

### Outstanding checks (not yet verified)

| ID | Check | Why outstanding |
|----|-------|-----------------|
| BW-OC-001 | Physical Android voice capture and review | Realme RMX2061 disconnected; emulator crashed before diagnostics |
| BW-OC-002 | Interrupted persistence and recovery on device | No Android target in ADB; recovery interruption scenarios await device |
| BW-OC-003 | Signed release startup | Release APK not started on device |
| BW-OC-004 | Future notification delivery | Individual future alert delivery unverified |
| BW-OC-005 | CSV import/export through system picker | Not exercised through device file picker |
| BW-OC-006 | Android microphone and SMS behavior | Physical device unverified |
| BW-OC-007 | OS biometric authentication | Not yet observed on physical device |

## Use Case Diagram

Actors: User, Android device, Local storage, Moonshine model, Scheduler.

```mermaid
useCaseDiagram
  actor User
  actor "Android device" as Android
  actor "Local storage" as Storage
  actor "Moonshine model" as Moonshine
  actor Scheduler

  User --> "Manage accounts"
  User --> "Record manual transaction"
  User --> "Record voice transaction"
  User --> "Review voice drafts"
  User --> "Confirm SMS draft"
  User --> "Import/export CSV"
  User --> "Manage categories and budgets"
  User --> "Manage subscriptions"
  User --> "Manage savings goals"
  User --> "View statistics"
  User --> "Configure settings and preferences"
  User --> "Unlock app (biometric/passcode)"
  User --> "Complete onboarding"

  Android --> "Capture microphone audio"
  Android --> "Receive SMS messages"
  Android --> "Deliver local notifications"
  Android --> "Provide file picker"
  Android --> "Authenticate user (biometric)"

  Moonshine --> "Transcribe Arabic speech"

  Storage --> "Persist ledger state"
  Storage --> "Restore on startup"
  Storage --> "Recovery checkpointing"

  Scheduler --> "Schedule reminders"
  Scheduler --> "Trigger background tasks"

  "Record voice transaction" ..> Moonshine : uses
  "Record voice transaction" ..> Android : requires
  "Confirm SMS draft" ..> Android : requires
  "Import/export CSV" ..> Android : requires
  "Unlock app" ..> Android : requires
  "Schedule reminders" ..> Storage : persists
```

## Use Case Scenarios

### UC-01 — Record a manual transaction

**Actor:** User

**Preconditions:** App unlocked and on Home; at least one account exists; user on
manual entry sheet.

**Main flow:**
1. User chooses income or expense.
2. User enters amount and date.
3. User selects an account.
4. User optionally selects a category.
5. User submits entry.
6. TransactionBloc validates amount, account, currency match.
7. Ledger records transaction locally, updates account balance.
8. Category totals refreshed.
9. Home reflects updated balance and recent activity.

**Alternate flows:** 4a. User skips category → entry recorded as uncategorized,
counts toward cash flow. 5a. Validation fails → form stays open for correction.

**Error flows:** E1. Storage write fails → error shown, user can retry.

**Grounded in:** `FEATURE_FLOWS.md` §Home flowchart; `APP_SPEC.md` §Manual entry.

### UC-02 — Record a voice transaction (Android)

**Actors:** User, Android device, Moonshine model

**Preconditions:** App unlocked on Home; microphone permission granted; at least
one account and category exist; Moonshine model assets present and checksum-
verified.

**Main flow:**
1. User taps microphone action (primary Home action when voice selected in
   Preferences).
2. Overlay opens and starts recording bounded mono PCM16 at 16 kHz.
3. User speaks income/expense in Egyptian Arabic (0.5–30 s), taps Stop.
4. Android stops capture, runs bundled Moonshine model locally on worker.
5. Transcript returned after stop.
6. Dart parser extracts amounts/currencies/cues/descriptions/dates, matches
   category/account suggestions from local state.
7. Review drafts shown with editable fields.
8. User verifies/corrects each draft (amount, account, category, date, type).
9. User confirms an item.
10. Bloc rechecks identity, account, currency, category, type.
11. Stable ID assigned; checked payload journaled before balance application.
12. Account store records applied marker alongside updated balance.
13. Transaction published; local save acknowledgment returned.
14. Home reflects updated balance.

**Alternate flows:** 2a. Microphone permission not granted → offer permission or
return to manual entry. 3a. User cancels recording → buffers cleared, no draft.
8a. User edits draft → corrected values re-validated before confirmation. 8b.
User removes draft → item discarded, other items in group unaffected. 10a.
Currency mismatch → user must explicitly correct before confirmation. 10b.
Account unresolved → user selects from eligible suggestions; ambiguous funding
stays unresolved.

**Error flows:** E1. Native inference fails → recognizer holds until in-flight
call returns; UI can retry once worker free. E2. Storage write fails during
confirmation → prepared record retained, recovery resumes on restart using
persisted ID. E3. Account owner/currency changed → `VoiceRecoveryConflict`,
item held for reconciliation.

**Verification status:** Parser verified 46/46 authored fixtures; physical
device end-to-end voice capture unverified (BW-OC-001, BW-OC-002).

**Grounded in:** `FEATURE_FLOWS.md` §Android voice review; `OFFLINE_VOICE.md` §
Parser and review; §Local confirmation.

### UC-03 — Confirm an SMS draft (Android)

**Actors:** User, Android device

**Preconditions:** SMS permission granted; eligible financial SMS arrived and
parsed into draft.

**Main flow:**
1. SMS service parses supported financial message, checks prior processing.
2. Matching draft data queued for review.
3. Pending SMS bottom sheet shows draft with eligible merchant hint (local
   merchant rules).
4. User reviews, edits, confirms or declines.
5. On confirm: account, currency, category validated.
6. Transaction recorded through normal transaction flow.
7. Ledger reflects new record and updated balance.

**Alternate flows:** 3a. No matching draft data → ledger unchanged. 4a. User
declines → suggestion cleared, ledger unchanged. 5a. Validation needs correction
→ user returns to review sheet to correct. 4b. User creates/edits local
merchant rule for future suggestions.

**Error flows:** E1. Mismatched/unresolved record → correction required before
balance affected. E2. SMS permission revoked → manual entry remains available.

**Verification status:** Unverified on physical device (BW-OC-006).

**Grounded in:** `FEATURE_FLOWS.md` §Android SMS drafts; `APP_SPEC.md` §SMS
drafts and merchant rules.

### UC-04 — Record a subscription due payment

**Actor:** User

**Preconditions:** Active subscription exists with payment account, category,
currency, billing rule, due date; payment account has sufficient balance.

**Main flow:**
1. User confirms current due occurrence on subscription screen.
2. BillingUtils derives receipt key from subscription ID and scheduled
   occurrence.
3. SubscriptionBloc locates or confirms exact receipt.
4. TransactionBloc writes or recovers payment transaction.
5. Ledger and balance change acknowledged first.
6. Subscription advances next due date by one billing occurrence.
7. Reminder schedule reconciled.
8. User sees completed payment.

**Alternate flows:** 6a. Interrupted attempt → occurrence remains available for
safe retry; existing receipt completes schedule update without second debit.
7a. Paused subscription → future reminder scheduling skipped until reactivated.

**Error flows:** E1. Ledger not acknowledged → occurrence stays available, no
balance change applied. E2. Insufficient funds → payment rejected, occurrence
remains due.

**Verification status:** Verified on emulator (BW-VR-006).

**Grounded in:** `FEATURE_FLOWS.md` §Subscriptions; `APP_SPEC.md` §Subscriptions
and renewals.

### UC-05 — Fund a savings goal (contribution)

**Actor:** User

**Preconditions:** Savings goal exists with source and saving accounts of same
native currency; source account has sufficient balance.

**Main flow:**
1. User chooses contribution amount for a scheduled day.
2. BucketsBloc calculates minor-unit delta from saved receipt.
3. Movement journaled; accounts and available balance validated.
4. Both account balances updated once.
5. Paired linked ledger legs appended with deterministic IDs.
6. Goal progress and actual receipt persisted.
7. User sees updated progress.

**Alternate flows:** 3a. Account/balance/receipt checks fail → prior goal and
balances kept. 4a–5a. Interrupted after journal before balances → recovery
resumes journal at launch.

**Error flows:** E1. Insufficient funds → contribution rejected. E2. Currency
mismatch → cross-currency balance writes refused.

**Verification status:** Verified on emulator (BW-VR-005).

**Grounded in:** `FEATURE_FLOWS.md` §Savings; `APP_SPEC.md` §Savings plans and
movements.

### UC-06 — Reverse a savings contribution

**Actor:** User

**Preconditions:** Savings contribution exists with recorded receipt.

**Main flow:**
1. User chooses to reverse a contribution.
2. Recorded amount used to calculate delta.
3. Both account balances restored.
4. Linked ledger legs appended for reversal.
5. Receipt and goal progress updated.
6. Funded days remain visible after reversal.

**Verification status:** Verified on emulator (BW-VR-005).

**Grounded in:** `APP_SPEC.md` §Savings plans and movements.

### UC-07 — Import or export CSV

**Actor:** User, Android device (file picker)

**Preconditions:** Device file picker available.

**Main flow (export):** 1. User chooses CSV export in Settings, selects date
range and destination. 2. CsvService generates supported rows (transaction,
subscription, savings contribution) for range. 3. File written via device file
picker. 4. User sees export outcome.

**Main flow (import):** 1. User chooses CSV import, picks CSV file. 2.
CsvService validates columns/rows against nine-column schema. 3. Invalid input
shows import error. 4. Valid rows mapped to local candidates, duplicates
skipped. 5. Accepted rows dispatched through feature BLoCs. 6. User sees
import outcome.

**Error flows:** E1. Invalid columns/rows → import error shown, no records
changed. E2. Duplicate records → duplicates skipped, non-duplicate rows
imported.

**Verification status:** Unverified through system picker (BW-OC-005).

**Grounded in:** `FEATURE_FLOWS.md` §CSV; `APP_SPEC.md` §CSV exchange.

### UC-08 — Configure local notifications

**Actor:** User

**Preconditions:** Notification permission granted (Android).

**Main flow:**
1. User sets master preference and feature settings (daily transaction
   reminders, subscription renewals, savings reminders, category budget
   alerts, card expiry alerts).
2. SettingsBloc cancels or reconciles applicable schedules.
3. NotificationRepository schedules reminders on device.
4. When reminder fires, pending payload can wait behind startup or local unlock.
5. Home shell routes payload to related screen or sheet.

**Alternate flows:** 2a. Alerts not allowed → no local notification posted.
3a. Permission denied → reminders not scheduled, manual entry remains available.

**Error flows:** E1. OS delivers inexact reminders later than target time →
expected platform behavior.

**Verification status:** Daily reminder/master controls verified on emulator
(BW-VR-002); future notification delivery unverified (BW-OC-004).

**Grounded in:** `FEATURE_FLOWS.md` §Categories, budgets, notifications;
`APP_SPEC.md` §Notifications and routing.

### UC-09 — Unlock app and complete onboarding

**Actor:** User, Android device (biometric)

**Preconditions:** App launched from cold start.

**Main flow:**
1. AppBootstrapper reads local preferences, opens hydrated storage.
2. If storage not ready, retry shown.
3. If onboarding incomplete, onboarding screen shown.
4. If local lock enabled, passcode/biometric screen shown.
5. On successful authentication, Home opens.
6. Optional background services registered after local app can draw.
7. Android reports fully drawn marker.

**Alternate flows:** 4a. Authentication fails/canceled → user prompted again.
1a. Storage failure → local retry surfaced.

**Error flows:** E1. Storage cannot be opened → startup failure screen with
retry button.

**Verification status:** Unverified biometric on physical device (BW-OC-007).

**Grounded in:** `lib/main.dart` `AppBootstrapper`; `FEATURE_FLOWS.md` §Startup
flowchart.

## Activity Diagrams

### AD-01 — App startup and gating

```mermaid
flowchart TD
    A[Cold launch] --> B[Read local preferences and open hydrated storage]
    B --> C{Storage ready?}
    C -->|No| D[Show retry] --> B
    C -->|Yes| E{Onboarding complete?}
    E -->|No| F[Show onboarding screen] --> G[Collect initial budget info]
    E -->|Yes| H{Local lock enabled?}
    F --> H
    G --> H
    H -->|Yes| I[Verify passcode or biometric]
    H -->|No| J[Open Home main tab]
    I -->|Success| J
    I -->|Failed or canceled| I
    J --> K[Attach optional local services]
    K --> L[Android reports fully drawn marker]
```

**Grounded in:** `FEATURE_FLOWS.md` §Startup flowchart; `lib/main.dart`
`AppBootstrapper._initApp()`.

### AD-02 — Manual transaction entry

```mermaid
flowchart TD
    A[Open Home] --> B{Choose action}
    B -->|Add income or expense| C[Open manual entry sheet]
    C --> D[Enter amount, date, account, optional category]
    D --> E{Valid ledger action?}
    E -->|No| F[Keep form open for correction] --> D
    E -->|Yes| G[Record transaction]
    G --> H[Update balances and category totals]
    H --> I[Refresh Home]
    B -->|Manage account| J[Edit account details and alerts]
    J --> K[Update account state] --> I
    B -->|Transfer| L[Choose two compatible accounts and amount]
    L --> E
```

**Grounded in:** `FEATURE_FLOWS.md` §Home flowchart; `APP_SPEC.md` §Manual entry.

### AD-03 — Voice transaction review and confirmation (Android)

```mermaid
flowchart TD
    A[Tap microphone action] --> B{Microphone permission?}
    B -->|No| C[Offer permission or return to manual entry]
    B -->|Yes| D[Capture bounded PCM16 at 16 kHz]
    D --> E{Stopped or canceled?}
    E -->|Canceled| F[Clear capture buffers] --> G[Return to Home]
    E -->|Stopped| H[Run bundled Moonshine locally]
    H --> I[Parse transcript into review drafts]
    I --> J{User verifies and confirms?}
    J -->|No| K[Edit, remove, or discard draft]
    K --> L[Show current review] --> J
    J -->|Yes| M[Journal checked payload and stable ID]
    M --> N[Apply balance and persist marker]
    N --> O[Publish transaction]
    O --> P[Acknowledge local save]
    P --> Q[Refresh Home]
    M -. Interrupted .--> R[Resume using persisted ID]
    N -. Interrupted .--> R
```

**Grounded in:** `FEATURE_FLOWS.md` §Android voice review flowchart;
`OFFLINE_VOICE.md` §Parser and review; §Local confirmation.

**Verification status:** Physical device voice capture unverified (BW-OC-001);
interrupted persistence unverified (BW-OC-002).

### AD-04 — SMS draft review and confirmation (Android)

```mermaid
flowchart TD
    A[Eligible Android SMS arrives] --> B{Permission granted?}
    B -->|No| C[Use manual entry]
    B -->|Yes| D[Parse supported financial message and check prior processing]
    D --> E{Matching draft data?}
    E -->|No| F[Leave ledger unchanged]
    E -->|Yes| G[Queue draft for review]
    G --> H[Show Pending SMS with eligible merchant hint]
    H -->|Decline| F
    H -->|Review and confirm| I[Validate account, currency, category]
    I -->|Needs correction| H
    I -->|Accepted| J[Record through transaction flow]
    H --> K[Create or edit local merchant rule for future suggestions]
```

**Grounded in:** `FEATURE_FLOWS.md` §Android SMS drafts flowchart;
`APP_SPEC.md` §SMS drafts and merchant rules.

**Verification status:** Unverified on physical device (BW-OC-006).

### AD-05 — Subscription due payment

```mermaid
flowchart TD
    A[Create or edit plan] --> B[Link expense category and same-currency account]
    B --> C[Persist schedule and reminder preferences]
    C --> D[Show upcoming renewals and native-currency commitments]
    D --> E{User confirms eligible due payment?}
    E -->|No| F[Leave ledger unchanged]
    E -->|Yes| G[Find or create receipt for occurrence]
    G --> H[Write or recover payment transaction]
    H --> I{Ledger acknowledged?}
    I -->|No| J[Keep occurrence available for safe retry]
    I -->|Yes| K[Advance next due date and reconcile reminder]
    K --> L[Show completed payment]
```

**Grounded in:** `FEATURE_FLOWS.md` §Subscriptions flowchart;
`APP_SPEC.md` §Subscriptions and renewals.

**Verification status:** Verified on emulator (BW-VR-006).

### AD-06 — Savings contribution and reversal

```mermaid
flowchart TD
    A[Create a goal with target and funding account] --> B[Link or create matching savings account]
    B --> C[Show plan and due days]
    C --> D{Choose contribution, adjustment, or reversal}
    D -->|Contribution| E[Calculate minor-unit delta from saved receipt]
    D -->|Reversal| F[Use recorded amount]
    E --> G{Account, balance, and receipt checks pass?}
    F --> G
    G -->|No| H[Keep prior goal and balances]
    G -->|Yes| I[Persist goal movement journal]
    I --> J[Apply both account balances once]
    J --> K[Append linked ledger legs once]
    K --> L[Persist goal progress and actual receipt]
    L --> M[Show updated progress]
    I -. Interrupted .--> N[Resume journal at launch]
    J -. Interrupted .--> N
    K -. Interrupted .--> N
```

**Grounded in:** `FEATURE_FLOWS.md` §Savings flowchart;
`APP_SPEC.md` §Savings plans and movements.

**Verification status:** Verified on emulator (BW-VR-005).

### AD-07 — CSV import

```mermaid
flowchart TD
    A[Open Settings and choose CSV import] --> B[Pick a CSV file]
    B --> C[Validate columns and rows]
    C -->|Invalid| D[Show import error]
    C -->|Valid| E[Map compatible rows and skip duplicates]
    E --> F[Dispatch locally through feature blocs]
    F --> G[Show import outcome]
```

**Grounded in:** `FEATURE_FLOWS.md` §CSV flowchart; `APP_SPEC.md` §CSV exchange.

**Verification status:** Unverified through system picker (BW-OC-005).

### AD-08 — Budget alert and notification

```mermaid
flowchart TD
    A[Income or expense changes] --> B[Recalculate qualifying category totals]
    B --> C{Monthly limit reached?}
    C -->|Yes| D[Show applicable warning]
    D --> E{Alerts allowed?}
    E -->|Yes| F[Post local budget alert]
    E -->|No| G[No notification posted]
    F --> H[User opens alert]
    H --> I[Resolve payload after startup or unlock]
    I --> J[Open related destination]
```

**Grounded in:** `FEATURE_FLOWS.md` §Categories, budgets, notifications flowchart;
`APP_SPEC.md` §Categories and budgets.

**Verification status:** Daily reminder verified (BW-VR-002); future delivery
unverified (BW-OC-004).

## Class Diagrams

### CD-01 — Accounts and ledger domain

```mermaid
classDiagram
  class AccountModel {
    +String id
    +String userId
    +AccountType accountType
    +String title
    +IconData accountIcon
    +double initialBalance
    +double balance
    +String currency
    +String? cardBankName
    +String? cardHolderName
    +String? cardNumber
    +String? cardExpiryDate
    +CardBrand? cardBrand
    +String? phoneNumber
    +String? walletProvider
    +DateTime createdAt
    +DateTime updatedAt
    +bool isSynced
    +bool isDefault
    +bool lowBalanceAlertEnabled
    +List<String>? smsSenderIds
    +String? smsIdentifier
    +double lowBalanceAlertAmount
    +String bankAccountNumber
    +double creditLimit
    +int paymentDueDay
    +String cardSubType
    +String goldKarat
    +double goldWeight
    +double goldPricePerGram
    +double? goldPurchasePricePerGram
    +copyWith() AccountModel
    +toMap() Map
    +fromMap() AccountModel
    +toJson() String
    +fromJson() AccountModel
  }
  class AccountType {
    <<enumeration>>
    cash
    card
    saving
    wallet
    gold
  }
  class CardBrand {
    <<enumeration>>
  }
  class AccountBloc {
    +String ledgerOwnerId
    +SettingsBloc settingsBloc
    +canDeleteAccount() bool
    +voiceBalanceHeld() bool
    +verifyVoiceAccountOwner() void
    +applySavingsMovement() void
    +holdPreparedVoiceBalance() void
    +releasePublishedVoiceBalance() void
    +confirmLocalBalanceSnapshot() Future
  }
  class AccountState {
    <<sealed>>
  }
  class AccountEvent {
    <<sealed>>
  }
  class AccountNotificationService {
    +reconcile() void
    +notifyLowBalance() void
  }
  class TransactionModel {
    +String id
    +String accountId
    +String transferGroupId
    +String transactionCurrency
    +double transactionAmount
    +TransactionType type
  }
  class TransactionType {
    <<enumeration>>
    income
    expense
    transfer
  }
  class AccountServices {
    <<service>>
  }

  AccountModel "1" <-- "*" TransactionModel : accountId
  AccountBloc --> AccountModel : manages
  AccountBloc --> TransactionModel : balance actions
  AccountBloc --> AccountNotificationService : alerts
  AccountBloc --> AccountState : emits
  AccountBloc --> AccountEvent : receives
  AccountBloc --> AccountServices : card/expiry logic
```

**Grounded in:** `FEATURE_FLOWS.md` §Home UML;
`lib/accounts/data/models/account_model.dart`;
`lib/accounts/view_model/account_view_model.dart`.

### CD-02 — Transaction entry domain

```mermaid
classDiagram
  class TransactionBloc {
    +String ledgerOwnerId
    +AccountBloc accountBloc
    +CategoryBloc categoryBloc
    +SettingsBloc settingsBloc
    +confirmTransaction() void
    +publishTransaction() void
  }
  class TransactionModel {
    +String id
    +String accountId
    +String userId
    +String transferGroupId
    +String transactionCurrency
    +double transactionAmount
    +DateTime date
    +String categoryId
    +String title
    +String notes
  }
  class CategoryBloc {
    +String ledgerOwnerId
    +SettingsBloc settingsBloc
    +refreshTotals() void
  }
  class CategoryModel {
    +String id
    +String title
    +double budgetAmount
    +bool isExpense
  }
  class TransactionState {
    <<sealed>>
  }
  class TransactionEvent {
    <<sealed>>
  }
  class SmsDraftModel {
    +String id
    +String title
    +double amount
    +String currency
    +DateTime date
    +String categoryId
    +String accountId
  }
  class MerchantCategoryMapping {
    +String merchantName
    +String categoryId
  }
  class MerchantCategoryLearningRepository {
    +String ledgerOwnerId
    +SharedPreferences prefs
    +persistMapping() void
    +lookupHint() String?
  }

  TransactionBloc --> TransactionModel : manages
  TransactionBloc --> AccountBloc : balance updates
  TransactionBloc --> CategoryBloc : totals refresh
  TransactionBloc --> TransactionState : emits
  TransactionBloc --> TransactionEvent : receives
  TransactionModel "1" --> "1" CategoryModel : categoryId
  SmsDraftModel --> MerchantCategoryLearningRepository : merchant hint
  MerchantCategoryLearningRepository --> MerchantCategoryMapping : persist locally
```

**Grounded in:** `lib/transaction/view_model/transaction_view_model.dart`;
`lib/transaction/data/models/transaction_model.dart`;
`lib/category/view_model/category_view_model.dart`;
`lib/shared/utils/merchant_category_learning_repository.dart`;
`lib/transaction/data/models/sms_draft_model.dart`.

### CD-03 — Voice domain (SST)

```mermaid
classDiagram
  class VoiceInput {
    <<abstract>>
    +bool isSupported
    +start() Future
    +cancel() Future
    +level() Future<double>
    +stop() Future<Map>
    +evaluatePcm() Future<Map>
    +initializeDiagnostics() Future
  }
  class VoiceInputChannel {
    <<native Android>>
    +MethodChannel('com.budget_wise/voice')
    +configureDiagnostics() void
    +diagnosticLogs() void
  }
  class VoiceDiagnostics {
    +bool enabled
    +bool performance
    +bool transcripts
    +bool rawTranscripts
    +bool finances
    +bool verbose
    +session() VoiceTrace
  }
  class VoiceTrace {
    +String id
    +event() void
  }
  class VoiceDraft {
    +String id
    +String transcript
    +double? amount
    +String? currency
    +String? categoryId
    +String? accountId
    +DateTime? date
    +TransactionType? type
    +bool isConfirmed
  }
  class VoiceTransactionSheet {
    +onProviderSelect callback
    +ValueNotifier iconBackgroundColor
    +ValueNotifier selectedWalletProviderNotifier
    +ValueNotifier titleNotifier
    +ValueNotifier iconNotifier
    +ValueNotifier isSelectedNotifier
  }
  class VoiceRecoveryConflict {
    <<exception>>
    +bool temporary
  }

  VoiceInput --> VoiceInputChannel : capture and inference
  VoiceInput --> VoiceDiagnostics : opt-in logging
  VoiceInput --> VoiceTrace : session correlation
  VoiceTransactionSheet --> VoiceDraft : parse and review
  VoiceTransactionSheet --> VoiceInput : record/stop
  VoiceDraft --> VoiceRecoveryConflict : validation
```

**Grounded in:** `lib/sst/data/service/voice_input.dart`;
`lib/sst/data/diagnostics/voice_diagnostics.dart`;
`lib/sst/view/screens/voice_transaction_sheet.dart`;
`lib/accounts/view_model/account_view_model.dart` (`VoiceRecoveryConflict`);
`OFFLINE_VOICE.md` §Model and runtime; §Parser and review.

**Platform-dependent:** Android only; `MethodChannel('com.budget_wise/voice')`.

### CD-04 — Settings and local data domain

```mermaid
classDiagram
  class SettingsBloc {
    +SettingsRepository settingsRepository
    +SettingsState state
    +emit SettingsStateSuccess
    +emit SettingsStateError
  }
  class SettingsState {
    <<sealed>>
    +SettingsModel model
    +String currencySymbol
  }
  class SettingsModel {
    +String localProfileName
    +String language
    +String defaultCurrency
    +bool localAuthEnabled
    +bool allNotificationsEnabled
    +bool cardExpiryRemindersEnabled
  }
  class SettingsRepository {
    +readSettings() Future
    +writeSettings() Future
  }
  class LocalLedgerOwner {
    +String id
    +restore() LocalLedgerOwner
  }
  class HydratedStorage {
    <<hydrated_bloc>>
    +read() dynamic
    +write() Future
  }
  class SharedPreferences {
    <<plugin>>
    +getString() String?
    +setString() Future
  }
  class SettingsEvent {
    <<sealed>>
    +SettingsEventSyncAccountsSnapshot
  }

  SettingsBloc --> SettingsModel : holds
  SettingsBloc --> SettingsRepository : persists
  SettingsBloc --> SettingsState : emits
  SettingsBloc --> SettingsEvent : receives
  LocalLedgerOwner --> SharedPreferences : restore id
  LocalLedgerOwner --> HydratedStorage : fallback owner
  SettingsModel --> LocalLedgerOwner : separate from owner ID
```

**Grounded in:** `lib/shared/app_providers.dart`;
`lib/shared/data/local_ledger_owner.dart`;
`lib/settings/view_model/settings_state.dart`;
`lib/settings/data/repositories/settings_repository.dart`;
`APP_SPEC.md` §Profile and settings.

### CD-05 — Subscriptions domain

```mermaid
classDiagram
  class SubscriptionBloc {
    +String ledgerOwnerId
    +SettingsBloc settingsBloc
    +AccountBloc accountBloc
    +TransactionBloc transactionBloc
    +confirmDueOccurrence() void
    +advanceNextDueDate() void
  }
  class SubscriptionModel {
    +String accountId
    +String categoryId
    +DateTime nextBillingDate
    +int billingDay
    +String currency
  }
  class BillingUtils {
    +deriveReceiptKey() String
    +calculateNextDueDate() DateTime
    +clampBillingDay() int
  }
  class NotificationRepository {
    +notificationInit() Future
    +scheduleReminder() void
    +cancelReminder() void
  }

  SubscriptionBloc --> SubscriptionModel : manages
  SubscriptionBloc --> BillingUtils : recurrence and receipt ID
  SubscriptionBloc --> TransactionBloc : acknowledged payment
  SubscriptionBloc --> NotificationRepository : reminders
```

**Grounded in:** `lib/subscriptions/view_model/subscription_view_model.dart`;
`lib/subscriptions/data/models/subscription_model.dart`;
`lib/shared/utils/billing_utils.dart`;
`lib/notifications/data/repositories/notification_repository.dart`;
`APP_SPEC.md` §Subscriptions and renewals.

### CD-06 — Savings domain

```mermaid
classDiagram
  class BucketsBloc {
    +String ledgerOwnerId
    +SettingsBloc settingsBloc
    +AccountBloc accountBloc
    +TransactionBloc transactionBloc
    +fundDay() void
    +reverseContribution() void
  }
  class SavingGoalModel {
    +String sourceAccountId
    +String savingAccountId
    +double targetAmount
    +List completedDays
  }
  class SavingsMovement {
    +String id
    +int day
    +int sequence
    +int previousAmount
    +int nextAmount
    +String ownerId
    +String currency
    +double amount
    +String debitId
    +String creditId
  }
  class AccountBloc {
    +applySavingsMovement() void
    +holdSavingsMovement() void
    +releaseSavingsMovement() void
  }
  class TransactionBloc {
    +publishPairedLegs() void
  }

  BucketsBloc --> SavingGoalModel : manages
  BucketsBloc --> SavingsMovement : persisted journal
  SavingsMovement --> AccountBloc : pair of balance deltas
  SavingsMovement --> TransactionBloc : pair of ledger records
  BucketsBloc --> AccountBloc : validate accounts and balances
  BucketsBloc --> TransactionBloc : publish ledger legs
```

**Grounded in:** `lib/buckets/view_model/buckets_view_model.dart`;
`lib/buckets/data/models/saving_goal_model.dart`;
`lib/buckets/data/models/savings_movement.dart`;
`lib/accounts/view_model/account_view_model.dart`;
`APP_SPEC.md` §Savings plans and movements.

### CD-07 — Statistics domain

```mermaid
classDiagram
  class StatisticsScreen {
    +showBackButton bool
  }
  class StatisticsBloc {
    +TransactionBloc transactionBloc
    +CategoryBloc categoryBloc
    +BucketsBloc bucketsBloc
    +SubscriptionBloc subscriptionBloc
    +applyFilters() void
    +aggregateRecords() void
  }
  class StatisticsModel {
    +double incomeTotal
    +double expenseTotal
    +double netContribution
    +Map categoryBreakdown
  }
  class TransactionBloc {
    +readActivity() List
  }
  class CategoryBloc {
    +readCategories() List
  }
  class BucketsBloc {
    +readGoalLabels() List
  }
  class SubscriptionBloc {
    +readPlanLabels() List
  }

  StatisticsScreen --> StatisticsBloc : binds
  StatisticsBloc --> StatisticsModel : holds
  StatisticsBloc --> TransactionBloc : recorded activity
  StatisticsBloc --> CategoryBloc : categories
  StatisticsBloc --> BucketsBloc : goal labels
  StatisticsBloc --> SubscriptionBloc : plan labels
```

**Grounded in:** `lib/statistics/view/screens/statistics_screen.dart`;
`lib/statistics/view_model/statistics_view_model.dart`;
`FEATURE_FLOWS.md` §Statistics UML.

### CD-08 — CSV exchange domain

```mermaid
classDiagram
  class CsvBloc {
    +CsvService csvService
    +TransactionBloc transactionBloc
    +SubscriptionBloc subscriptionBloc
    +BucketsBloc savingsBloc
    +import() void
    +export() void
  }
  class CsvService {
    +parse() ValidationResult
    +generateRows() List
    +writeViaFilePicker() Future
  }
  class CsvImportRow {
    +String date
    +String entryType
    +String financialType
    +String title
    +double amount
    +String currency
    +String category
    +String account
    +String notes
  }
  class TransactionBloc {
    +importRows() void
  }
  class SubscriptionBloc {
    +importRows() void
  }
  class BucketsBloc {
    +importRows() void
  }

  CsvBloc --> CsvService : parse and generate
  CsvService --> CsvImportRow : schema
  CsvBloc --> TransactionBloc : import eligible records
  CsvBloc --> SubscriptionBloc : import eligible records
  CsvBloc --> BucketsBloc : import eligible records
```

**Grounded in:** `lib/csv_export/service/csv_service.dart`;
`lib/csv_export/view_model/csv_bloc.dart`;
`APP_SPEC.md` §CSV exchange.

**Platform-dependent:** `file_picker` plugin for device file picker.

### CD-09 — Notifications domain

```mermaid
classDiagram
  class NotificationBloc {
    <<view model>>
  }
  class NotificationRepository {
    +notificationInit() Future
    +scheduleDailyReminder() void
    +scheduleSubscriptionReminder() void
    +scheduleSavingsReminder() void
    +scheduleBudgetAlert() void
    +scheduleCardExpiryAlert() void
    +cancelReminder() void
  }
  class BackgroundTasks {
    +initialize() Future
    +scheduleTasks() Future
  }
  class MainScreen {
    +consumePendingPayload() void
  }
  class SettingsBloc {
    +bool allNotificationsEnabled
  }

  NotificationRepository --> NotificationBloc : notification payload
  NotificationRepository --> BackgroundTasks : scheduling
  SettingsBloc --> NotificationRepository : daily schedule and preferences
  MainScreen --> NotificationBloc : consume pending payload
```

**Grounded in:** `lib/notifications/view_model/notification_bloc.dart`;
`lib/notifications/data/repositories/notification_repository.dart`;
`lib/shared/utils/background_tasks.dart`;
`lib/main_navigation/view/screens/main_screen.dart`;
`APP_SPEC.md` §Notifications and routing.

**Platform-dependent:** Android `flutter_local_notifications`, `workmanager`.

## Sequence Diagrams

### SD-01 — App startup and gating

```mermaid
sequenceDiagram
    actor User
    participant Boot as AppBootstrapper
    participant Disk as Local storage
    participant Gate as Onboarding or local lock
    participant Home as MainScreen
    participant Services as Optional platform services
    participant Android as Android startup channel

    User->>Boot: Launch app
    Boot->>Disk: Open preferences and hydrated state
    Disk-->>Boot: Return existing local state
    alt Storage not ready
        Boot-->>User: Show retry
        Boot->>Boot: Retry storage open
    end
    Boot->>Gate: Evaluate onboarding and lock preferences
    alt Onboarding or unlock required
        User->>Gate: Complete setup or authenticate
        Gate-->>Boot: Gate passed
    end
    Gate-->>Home: Open main tabs
    Boot->>Services: Register background tasks and notifications
    Boot->>Android: Signal onLocalAppDrawn
    Android-->>Boot: Startup marker reported
```

**Grounded in:** `FEATURE_FLOWS.md` §Startup sequence;
`lib/main.dart` `AppBootstrapper`.

### SD-02 — Manual transaction entry

```mermaid
sequenceDiagram
    actor User
    participant UI as Home and entry sheet
    participant Accounts as AccountBloc
    participant Ledger as TransactionBloc
    participant Categories as CategoryBloc
    participant Storage as Hydrated storage

    User->>UI: Choose income, expense, or transfer
    alt Account changes
        UI->>Accounts: Submit account fields
        Accounts-->>UI: Update account state
        Accounts->>Storage: Sync accounts snapshot
    else Manual ledger change
        UI->>Ledger: Submit checked amount and record fields
        Ledger->>Accounts: Apply eligible balance updates
        Accounts-->>Ledger: Acknowledge balance
        Ledger->>Categories: Refresh category totals
        Categories-->>Ledger: Totals refreshed
        Ledger-->>UI: Publish transaction or paired transfer
        Ledger->>Storage: Persist transaction snapshot
    end
    UI->>UI: Refresh Home with updated balance
```

**Grounded in:** `FEATURE_FLOWS.md` §Home sequence;
`lib/transaction/view_model/transaction_view_model.dart`;
`lib/accounts/view_model/account_view_model.dart`.

### SD-03 — Voice transaction review and confirmation (Android)

```mermaid
sequenceDiagram
    actor User
    participant Review as VoiceTransactionSheet
    participant Android as Android voice channel
    participant Moonshine as Moonshine model (native)
    participant Parse as Dart parser
    participant Ledger as TransactionBloc
    participant Accounts as AccountBloc
    participant Storage as Hydrated storage

    User->>Review: Record and stop
    Review->>Android: Capture PCM16, start/stop
    Android->>Moonshine: Run local inference
    Moonshine-->>Android: Return transcript
    Android-->>Review: Return transcript
    Review->>Parse: Extract and resolve draft fields
    Parse-->>Review: Suggest editable values
    User->>Review: Verify and confirm an item
    Review->>Ledger: Confirm with stable ID
    Ledger->>Ledger: Persist pending transaction
    Ledger->>Accounts: Apply balance and persist marker
    Accounts-->>Ledger: Acknowledge balance
    Ledger->>Storage: Persist transaction snapshot and clear checkpoint
    Storage-->>Ledger: Write acknowledged
    Ledger-->>Review: Acknowledge local save
    Review-->>User: Show success
    alt Interrupted before completion
        Ledger-->>Storage: Retain prepared record
        Storage-->>Ledger: Checkpoint retained
        Ledger-->>User: Show recovery notice
        note right of Ledger: Resumes on restart using persisted ID
    end
```

**Grounded in:** `FEATURE_FLOWS.md` §Android voice review sequence;
`OFFLINE_VOICE.md` §Local confirmation;
`lib/sst/view/screens/voice_transaction_sheet.dart`;
`lib/accounts/view_model/account_view_model.dart`.

**Verification status:** Physical device voice capture unverified (BW-OC-001);
interrupted persistence unverified (BW-OC-002).

### SD-04 — SMS draft review and confirmation (Android)

```mermaid
sequenceDiagram
    participant Phone as Android SMS inbox
    participant Parser as SmsService
    participant Rules as MerchantCategoryLearningRepository
    participant Drafts as Pending SMS bottom sheet
    actor User
    participant Ledger as TransactionBloc
    participant Storage as Hydrated storage

    Phone->>Parser: Deliver permitted message
    Parser->>Parser: Parse supported financial notification
    Parser->>Rules: Look up compatible merchant hint
    Parser-->>Drafts: Queue recognized suggestion
    Drafts-->>User: Show Pending SMS with merchant hint
    User->>Drafts: Review, edit, and confirm or decline
    alt Confirm with valid fields
        Drafts->>Ledger: Submit reviewed transaction
        Ledger->>Ledger: Validate account, currency, category
        Ledger->>Storage: Persist transaction
        Storage-->>Ledger: Acknowledge
        Ledger-->>User: Show ledger result
    else Declined or needs correction
        Drafts-->>User: Clear or keep suggestion
        User->>Rules: Create or edit merchant rule (optional)
    end
```

**Grounded in:** `FEATURE_FLOWS.md` §Android SMS drafts sequence;
`lib/shared/utils/sms_service.dart`;
`lib/shared/utils/merchant_category_learning_repository.dart`.

**Verification status:** Unverified on physical device (BW-OC-006).

### SD-05 — Subscription due payment

```mermaid
sequenceDiagram
    actor User
    participant Subscription as SubscriptionBloc
    participant Rules as BillingUtils
    participant Ledger as TransactionBloc
    participant Accounts as AccountBloc
    participant Reminders as NotificationRepository
    participant Storage as Hydrated storage

    User->>Subscription: Confirm current due occurrence
    Subscription->>Rules: Derive receipt key from due date
    Rules-->>Subscription: Return receipt key
    Subscription->>Ledger: Locate or confirm exact receipt
    alt Durable payment acknowledged
        Ledger-->>Subscription: Return saved payment
        Subscription->>Rules: Calculate next due date
        Subscription->>Subscription: Persist schedule
        Subscription->>Reminders: Replace applicable reminder
        Subscription-->>User: Show completed payment
    else Needs correction or recovery
        Ledger-->>Subscription: Return unresolved result
        Subscription-->>User: Leave occurrence available
    end
    Subscription->>Storage: Persist subscription snapshot
```

**Grounded in:** `FEATURE_FLOWS.md` §Subscriptions sequence;
`lib/subscriptions/view_model/subscription_view_model.dart`;
`lib/shared/utils/billing_utils.dart`.

**Verification status:** Verified on emulator (BW-VR-006).

### SD-06 — Savings contribution and reversal

```mermaid
sequenceDiagram
    actor User
    participant Savings as BucketsBloc
    participant Accounts as AccountBloc
    participant Ledger as TransactionBloc
    participant Storage as Hydrated storage

    User->>Savings: Fund a day or adjust an existing receipt
    Savings->>Storage: Persist movement and expected prior receipt
    Savings->>Accounts: Apply paired balance change by movement ID
    Accounts->>Storage: Acknowledge balances and movement marker
    Storage-->>Accounts: Write acknowledged
    Savings->>Ledger: Publish paired transaction records
    Ledger->>Storage: Acknowledge transaction snapshot
    Storage-->>Ledger: Write acknowledged
    Savings->>Storage: Persist goal progress and actual receipt
    Storage-->>Savings: Write acknowledged
    Savings-->>User: Show updated progress
    alt Interrupted before completion
        Storage-->>Savings: Journal retained
        note right of Savings: Resumes journal at launch
    end
```

**Grounded in:** `FEATURE_FLOWS.md` §Savings sequence;
`lib/buckets/view_model/buckets_view_model.dart`;
`lib/accounts/view_model/account_view_model.dart`.

**Verification status:** Verified on emulator (BW-VR-005).

### SD-07 — Budget alert and notification delivery

```mermaid
sequenceDiagram
    actor User
    participant Ledger as TransactionBloc
    participant Categories as CategoryBloc
    participant Settings as SettingsBloc
    participant Alerts as Local notifications
    participant App as NotificationBloc and MainScreen
    participant Android as Android alarm manager

    User->>Categories: Set budget and categories
    User->>Settings: Change alert preferences
    Settings->>Alerts: Cancel or reconcile applicable schedules
    Alerts->>Android: Schedule reminder
    Ledger->>Categories: Refresh totals from local records
    alt Budget threshold crossed and alerts allowed
        Ledger->>Alerts: Post category budget alert
    end
    Android-->>App: Deliver notification
    User->>Alerts: Open a delivered alert
    Alerts->>App: Deliver stored route payload
    App-->>User: Open matching details after app is ready
```

**Grounded in:** `FEATURE_FLOWS.md` §Categories, budgets, notifications sequence;
`lib/notifications/view_model/notification_bloc.dart`;
`lib/notifications/data/repositories/notification_repository.dart`.

**Verification status:** Daily reminder/master controls verified on emulator
(BW-VR-002); future notification delivery unverified (BW-OC-004).

### SD-08 — CSV import

```mermaid
sequenceDiagram
    actor User
    participant CSV as CsvBloc
    participant Service as CsvService and file picker
    participant Blocs as Financial blocs
    participant Storage as Hydrated storage

    User->>CSV: Request CSV import
    CSV->>Service: Pick and parse CSV file
    Service-->>CSV: Return validation result
    alt Valid supported rows
        CSV->>Blocs: Map and import eligible records
        Blocs->>Storage: Persist imported records
        Storage-->>Blocs: Acknowledge
        Blocs-->>CSV: Return local import result
    else Invalid columns or rows
        Service-->>CSV: Return validation error
    end
    CSV-->>User: Show import outcome
```

**Grounded in:** `FEATURE_FLOWS.md` §CSV sequence;
`lib/csv_export/service/csv_service.dart`;
`lib/csv_export/view_model/csv_bloc.dart`.

**Verification status:** Unverified through system picker (BW-OC-005).

## Architecture Views

### AV-01 — Logical architecture

**Layering:**

```
┌─────────────────────────────────────────────────────────────┐
│                  Presentation Layer                         │
│  Screens, sheets, bottom sheets, widgets, theme, routing   │
│  lib/*/view/screens/  lib/*/view/widgets/                  │
│  lib/routes/  lib/shared/app_theme.dart                     │
├─────────────────────────────────────────────────────────────┤
│              State Management Layer                         │
│  BLoCs (flutter_bloc), HydratedBloc, ValueNotifiers        │
│  lib/*/view_model/*_view_model.dart  lib/shared/app_providers.dart │
├─────────────────────────────────────────────────────────────┤
│              Domain / Data Layer                            │
│  Models, repositories, services, parsers                   │
│  lib/*/data/models/  lib/*/data/repositories/              │
│  lib/*/data/services/  lib/sst/data/parser/                │
├─────────────────────────────────────────────────────────────┤
│              Platform Layer                                 │
│  Android native code, MethodChannels, plugins              │
│  android/app/src/main/kotlin/                               │
└─────────────────────────────────────────────────────────────┘
```

**Module structure:**

| Module | Responsibility | Key files |
|--------|---------------|-----------|
| `accounts` | Account CRUD, balance updates, voice balance holds, low-balance alerts | `lib/accounts/` |
| `transaction` | Transaction ledger, transfer legs, SMS drafts, merchant learning | `lib/transaction/` |
| `category` | Categories, budget amounts, spending totals | `lib/category/` |
| `buckets` | Savings goals, contributions, reversals, movement journal | `lib/buckets/` |
| `subscriptions` | Subscription plans, due payments, receipt keys, recurrence | `lib/subscriptions/` |
| `statistics` | Cash flow, category breakdown, drilldowns | `lib/statistics/` |
| `settings` | Settings model, repository, display name, preferences | `lib/settings/` |
| `csv_export` | CSV import/export, schema validation, duplicate detection | `lib/csv_export/` |
| `sst` | Voice capture, parsing, draft review, diagnostics | `lib/sst/` |
| `notifications` | Local notification scheduling, payload routing | `lib/notifications/` |
| `home` | Home shell, balances, recent activity, primary action | `lib/home/` |
| `onboarding` | Onboarding screens, initial budget setup | `lib/onboarding/` |
| `auth` | Local auth / passcode screen | `lib/auth/` |
| `main_navigation` | MainScreen with tab navigation | `lib/main_navigation/` |
| `routes` | Route generation with PageTransition | `lib/routes/routes.dart` |
| `shared` | Constants, theme, widgets, utils, app providers, local owner | `lib/shared/` |
| `l10n` | English and Arabic localization | `lib/l10n/` |
| `currency_conversions` | Currency repository and bloc | `lib/currency_conversions/` |
| `app_entry` | Initialization loading screen | `lib/app_entry/` |

**State management pattern:** All feature state uses `flutter_bloc` BLoCs.
`HydratedBloc` provides persistence to local storage.
`AppProviders.initProviders()` in `lib/shared/app_providers.dart` wires the
full dependency graph: repositories (RepositoryProvider) then BLoCs
(MultiBlocProvider). All owner-scoped BLoCs receive `LocalLedgerOwner`.

**Routing:** `lib/routes/routes.dart` uses `onGenerateRoute` with
`PageTransition` (fade or right-to-left, 500 ms). Routes grouped into main
screens, details screens, edit screens. `BudgetWise.navigatorKey` provides
global navigator key.

**Localization:** `flutter_localizations` with `AppLocalizations.delegate`.
Supported locales: `en`, `ar`. Locale driven by `SettingsModel.language`.
`intl` used for message formatting.

### AV-02 — Physical architecture

**Dart/Flutter side (lib/):**
- `lib/main.dart`: `AppBootstrapper` reads SharedPreferences + HydratedStorage,
  routes to onboarding/lock/Home, signals Android startup via MethodChannel.
  `BudgetWise` wraps app with `BlocBuilder<SettingsBloc, SettingsState>`,
  `MaterialApp` with navigatorKey, localizations (en/ar),
  `onGenerateRoute: Routes.onGenerateRoutes`.
- `AppProviders.initProviders()` wraps app with `MultiRepositoryProvider`
  (repositories) and `MultiBlocProvider` (all feature BLoCs).
- Each feature directory: `data/models/`, `data/repositories/`,
  `data/services/`, `view_model/` (BLoC + events + states), `view/screens/`,
  `view/widgets/`.

**Android native side (android/):**

| Component | Location | Responsibility |
|-----------|----------|----------------|
| Voice input channel | `android/app/src/main/kotlin/com/example/budget_wise/VoiceInputChannel.kt` | Microphone capture, PCM buffer, Moonshine model loading, inference worker, diagnostic logging |
| MainActivity | `android/app/src/main/kotlin/com/example/budget_wise/MainActivity.kt` | Flutter activity entry point |
| Build config | `android/app/build.gradle.kts` | minSdk 26, namespace, build types |
| Project build | `android/build.gradle.kts` | Gradle plugin, Kotlin, versions |
| Settings | `android/settings.gradle.kts` | Included modules |
| Gradle wrapper | `android/gradlew`, `gradle/wrapper/` | Gradle 8.x toolchain |

**Assets:**

| Asset | Location | Purpose |
|-------|----------|---------|
| Moonshine model files | `android/app/src/main/assets/moonshine-ar-v1/` | ORT model, tokenizer, streaming config, SHA-256 manifest (~32 MB, 8 files) |
| Images | `assets/images/` | App icons, UI images |
| Lottie animations | `assets/lottie/` | Loading and feedback animations |
| Bank logos | `assets/bank_logos/` | Card/bank logo SVGs/PNGs |
| Fonts | `assets/fonts/IBMPlexSans-*.ttf` | IBM Plex Sans regular and bold |

**Key dependencies:** `flutter_bloc`, `equatable`, `hydrated_bloc`,
`shared_preferences`, `path_provider`, `local_auth`,
`flutter_local_notifications`, `workmanager`, `permission_handler`,
`file_picker`, `url_launcher`, `uuid`, `money2`, `fl_chart`,
`syncfusion_flutter_charts`, `google_fonts`, `phosphoricons_flutter`, `dio`,
`http`, `csv`, `string_similarity`, `flutter_credit_card`, `dotted_border`,
`flutter_animate`, `shimmer`, `auto_size_text`, `loading_animation_widget`,
`table_calendar`, `flutter_timezone`, `timezone`, `page_transition`,
`toastification`. `record` package is commented out; voice capture handled by
native Android channel.

### AV-03 — Deployment architecture

**Build targets:**

| Target | Configuration | Network | Use |
|--------|--------------|---------|-----|
| Debug | `flutter build apk --debug` | Enabled (Flutter tooling) | Development, voice diagnostics |
| Profile | `flutter build apk --profile` | Enabled (Flutter tooling) | Performance profiling |
| Release | `flutter build apk --release` | Disabled (no INTERNET, no Firebase) | Production, offline-only |

**Android manifest permissions:** Debug/Profile retain INTERNET for Flutter
tooling; microphone, SMS, notifications, biometric, wake lock as needed.
Release removes INTERNET; Moonshine library's transitive INTERNET permission
stripped via manifest merger; no Firebase entries.

**APK artifacts:**

| Artifact | Path | Architectures | Notes |
|----------|------|---------------|-------|
| Debug APK | `build/app/outputs/flutter-apk/app-debug.apk` | arm64-v8a, x86-64 | Includes Moonshine model (8 files, ~32 MB) |
| Voice debug APK | `build/app/outputs/flutter-apk/budgetwise-voice-debug.apk` | arm64-v8a, x86-64 | Voice feature build |
| Voice benchmark APK | `build/app/outputs/flutter-apk/budgetwise-voice-benchmark.apk` | arm64-v8a, x86-64 | Isolated `com.example.budget_wise.voice_benchmark` package |
| Voice diagnostics APK | `build/app/outputs/flutter-apk/budgetwise-voice-diagnostics.apk` | arm64-v8a, x86-64 | Opt-in diagnostic logging |

**Deployment target:** Android API 26+ (Android 8.0); Flutter 3.47.9 (pinned
by CI); Java 17 (CI toolchain); emulator or physical device.

**Offline deployment characteristics:** All financial data stored locally
(HydratedBloc + shared_preferences). No cloud sync, no Firebase, no remote
profile/savings images. No live exchange-rate HTTP; cached FX previews are
dated estimates. Voice inference runs entirely on-device; no audio submitted to
an inference service. Release builds have no network permission.

**Verification limits:** Signed release startup unverified (BW-OC-003).
Physical device voice capture, SMS, biometric, CSV system picker, future
notification delivery unverified (BW-OC-001, BW-OC-002, BW-OC-004,
BW-OC-005, BW-OC-006, BW-OC-007).

## State Machine Diagrams

### SM-01 — Voice draft review lifecycle

Lifecycle of a single voice draft from recording through confirmation,
editing, removal, or discard.

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Recording : User taps microphone
    Recording --> Transcribing : User stops recording
    Recording --> Idle : User cancels recording
    Transcribing --> Reviewing : Transcript returned
    Transcribing --> Idle : Transcription failed
    Reviewing --> Editing : User edits a field
    Editing --> Reviewing : Edit confirmed
    Reviewing --> Confirming : User confirms draft
    Reviewing --> Removed : User removes draft
    Reviewing --> Idle : User discards all drafts
    Confirming --> Validating : Bloc rechecks identity/account/currency
    Validating --> Confirmed : All checks pass
    Validating --> Reviewing : Currency mismatch or unresolved account
    Validating --> Error : VoiceRecoveryConflict
    Confirmed --> Published : Balance applied and marker persisted
    Published --> [*] : Local save acknowledged
    Error --> Reviewing : User corrects and retries
    Error --> Idle : User abandons
    Removed --> Reviewing : Other drafts remain
    Removed --> Idle : No drafts remain
```

**States:** Idle; Recording (bounded PCM16 capture, 0.5–30 s); Transcribing
(Moonshine local inference on worker); Reviewing (drafts shown with editable
fields); Editing (user modifies a draft field); Confirming (user submits draft);
Validating (Bloc rechecks identity, account, currency, category, type);
Confirmed (stable ID assigned, payload journaled); Published (balance applied,
marker persisted, transaction published); Error (validation or recovery
conflict).

**Verification status:** Parser validation transitions verified 46/46 authored
fixtures. Physical device end-to-end transitions unverified (BW-OC-001,
BW-OC-002).

**Source:** `lib/sst/view/screens/voice_transaction_sheet.dart`;
`lib/transaction/view_model/transaction_view_model.dart`;
`lib/accounts/view_model/account_view_model.dart`.

### SM-02 — Voice confirmation and local save

Confirmation/save sub-protocol showing ordered write sequence with durable
checkpoints.

```mermaid
stateDiagram-v2
    [*] --> PendingConfirmation
    PendingConfirmation --> Journaling : User confirms draft
    Journaling --> BalanceApplied : Payload journaled with stable ID
    BalanceApplied --> MarkerPersisted : Account marker recorded
    MarkerPersisted --> TransactionPublished : Transaction snapshot written
    TransactionPublished --> CheckpointCleared : Checkpoint cleared
    CheckpointCleared --> Acknowledged : Local save acknowledged
    Acknowledged --> [*] : UI shows success
    
    Journaling --> HoldRetained : Interrupted before balance
    BalanceApplied --> HoldRetained : Interrupted before publication
    MarkerPersisted --> HoldRetained : Interrupted before snapshot
    TransactionPublished --> HoldRetained : Interrupted before checkpoint
    
    HoldRetained --> ResumeOnRestart : App restarts
    ResumeOnRestart --> Journaling : Resume using persisted ID
    ResumeOnRestart --> BalanceApplied : Resume at balance step
    ResumeOnRestart --> MarkerPersisted : Resume at marker step
    ResumeOnRestart --> TransactionPublished : Resume at publication step
    
    HoldRetained --> ConflictDetected : Owner/account/currency changed
    ConflictDetected --> Reconciliation : User reviews conflict
    Reconciliation --> Journaling : User corrects and retries
    Reconciliation --> [*] : User abandons
```

**Key invariants (from source):**
1. Stable ID prevents duplicate creation — `hasVoiceBalance()` checks
   `_appliedVoice`, `_legacyAppliedIds`, `_markerCleanupInFlight`,
   `_legacyCleanupAccounts`, `_preparedAccounts`.
2. Balance applied once — `_appliedVoice[voice.id]` marker prevents
   reapplication (`verifyVoiceAccountOwner`, `unverified_applied_balance`).
3. Marker persisted before publication — `confirmLocalBalanceSnapshot()` writes
   to HydratedStorage after each write step.
4. Recovery verifies account, currency, owner, payload —
   `verifyVoiceAccountOwner()` throws `VoiceRecoveryConflict` on mismatch.
5. Items confirmed in a group advance independently and in order — each
   transaction ID has its own marker entry.

**Verification status:** Source-reviewed. Physical device interrupted
persistence and recovery unverified (BW-OC-002).

**Source:** `lib/accounts/view_model/account_view_model.dart` —
`applySavingsMovement()`, `releasePublishedVoiceBalance()`,
`verifyVoiceAccountOwner()`, `holdPreparedVoiceBalance()`,
`confirmLocalBalanceSnapshot()`, `toJson()`/`fromJson()`.

### SM-03 — Account mutation hold / release

Account mutation hold state machine preventing concurrent voice and manual
balance changes from corrupting an account.

```mermaid
stateDiagram-v2
    [*] --> Free
    Free --> VoiceHold : Voice balance prepared or applied
    Free --> SavingsHold : Savings movement in progress
    VoiceHold --> Free : Voice balance released
    SavingsHold --> Free : Savings movement released
    VoiceHold --> Blocked : Manual edit/delete attempted
    SavingsHold --> Blocked : Manual edit/delete attempted
    Blocked --> Free : Hold cleared
    Blocked --> Blocked : New hold added while blocked
    
    note right of Free: No unfinished operations on this account
    note right of VoiceHold: Account locked for voice transaction
    note right of SavingsHold: Account locked for savings contribution
    note right of Blocked: Mutation rejected; user sees "Account changed or has an unfinished transaction"
```

**Source:** `lib/accounts/view_model/account_view_model.dart` —
`voiceBalanceHeld()`, `savingsMovementHeld()`, `_accountMutationHeld()`,
`_reportHeldAccount()`.

### SM-04 — Local ledger owner lifecycle

Local ledger owner ID lifecycle, separate from editable display name.

```mermaid
stateDiagram-v2
    [*] --> NoOwner
    NoOwner --> RestoredFromPrefs : saved ownerId in SharedPreferences
    NoOwner --> RestoredFromSnapshot : read from hydrated AccountBloc accountsList
    RestoredFromPrefs --> Active : ownerId valid and non-empty
    RestoredFromSnapshot --> Active : default owner or single owner found
    RestoredFromSnapshot --> NoOwner : no owners found (empty string)
    Active --> LegacyAdopted : local owner adopts a recognizable legacy owner
    LegacyAdopted --> Active : legacy adoption complete
    
    note right of NoOwner: First install or cleared preferences
    note right of Active: Owner ID used for all ledger operations
    note right of LegacyAdopted: Unmatched legacy records remain intact
```

**Source:** `lib/shared/data/local_ledger_owner.dart` — `LocalLedgerOwner.restore()`;
`APP_SPEC.md` §Profile and settings.

**Key property:** Display name does not alter ledger IDs or recovery ownership.
Ledger owner ID separate from editable display profile.

### SM-05 — Subscription payment and receipt lifecycle

```mermaid
stateDiagram-v2
    [*] --> Scheduled
    Scheduled --> Due : Next billing date reached
    Due --> PaymentConfirmed : User confirms due occurrence
    Due --> Paused : Subscription paused
    PaymentConfirmed --> ReceiptLocated : Derive receipt key from subscription ID + occurrence
    ReceiptLocated --> PaymentWritten : Existing receipt or create new
    PaymentWritten --> LedgerAcknowledged : Transaction writer acknowledges durable ledger + balance
    LedgerAcknowledged --> DueDateAdvanced : Advance next due date by one occurrence
    DueDateAdvanced --> ReminderReconciled : Replace applicable reminder
    ReminderReconciled --> Scheduled : Next cycle begins
    
    PaymentWritten --> Interrupted : Write interrupted before acknowledgment
    Interrupted --> RetryAvailable : Occurrence remains available for safe retry
    RetryAvailable --> PaymentWritten : Retry using existing receipt (no second debit)
    RetryAvailable --> Scheduled : User abandons
    
    Paused --> Scheduled : Subscription reactivated
    
    note right of ReceiptLocated: Receipt key = subscription ID + scheduled occurrence
    note right of PaymentWritten: Ordinary transaction actions cannot edit/delete receipt independently
```

**Source:** `lib/subscriptions/view_model/subscription_view_model.dart`;
`lib/shared/utils/billing_utils.dart`;
`APP_SPEC.md` §Subscriptions and renewals.

**Verification status:** Verified on emulator (BW-VR-006).

### SM-06 — Savings contribution and reversal lifecycle

```mermaid
stateDiagram-v2
    [*] --> GoalActive
    GoalActive --> ContributionPending : User chooses contribution amount
    ContributionPending --> Journaling : Validate accounts, currency, balance
    Journaling --> BalancesUpdated : Apply paired balance deltas once
    BalancesUpdated --> LegsAppended : Append linked ledger legs
    LegsAppended --> ProgressPersisted : Persist goal progress and receipt
    ProgressPersisted --> GoalActive : Show updated progress
    
    GoalActive --> ReversalPending : User chooses reversal
    ReversalPending --> ReversalJournaling : Use recorded amount
    ReversalJournaling --> ReversalApplied : Restore both balances
    ReversalApplied --> GoalActive : Funded days remain visible
    
    Journaling --> Interrupted : Interrupted before completion
    ReversalJournaling --> Interrupted : Interrupted before completion
    Interrupted --> ResumeOnLaunch : App restarts
    ResumeOnLaunch --> Journaling : Resume journal at launch
    ResumeOnLaunch --> ReversalJournaling : Resume reversal at launch
    
    note right of Journaling: Cross-currency writes refused; insufficient funds rejected
    note right of ProgressPersisted: Deterministic IDs for ledger legs
```

**Source:** `lib/buckets/view_model/buckets_view_model.dart`;
`lib/accounts/view_model/account_view_model.dart` (`applySavingsMovement()`,
`holdSavingsMovement()`, `releaseSavingsMovement()`);
`lib/buckets/data/models/savings_movement.dart`;
`APP_SPEC.md` §Savings plans and movements.

**Verification status:** Verified on emulator (BW-VR-005).

### SM-07 — App startup gating lifecycle

```mermaid
stateDiagram-v2
    [*] --> Launching
    Launching --> StorageReading : Read preferences and hydrated storage
    StorageReading --> StorageReady : Storage opened successfully
    StorageReading --> StorageFailed : Storage open failed
    StorageFailed --> RetryShown : Show retry button
    RetryShown --> StorageReading : User taps retry
    StorageFailed --> StartupError : Retry not used
    
    StorageReady --> OnboardingCheck : Evaluate onboarding preference
    OnboardingCheck --> Onboarding : Onboarding incomplete
    OnboardingCheck --> LockCheck : Onboarding complete
    Onboarding --> OnboardingComplete : User completes setup
    OnboardingComplete --> LockCheck
    
    LockCheck --> AuthRequired : Local lock enabled
    LockCheck --> HomeOpen : Local lock disabled
    AuthRequired --> AuthSuccess : Passcode or biometric succeeds
    AuthRequired --> AuthRetry : Failed or canceled
    AuthRetry --> AuthRequired
    AuthSuccess --> HomeOpen
    
    HomeOpen --> ServicesAttached : Register optional platform services
    ServicesAttached --> FullyDrawn : Android reports fully drawn marker
    FullyDrawn --> [*] : App ready
    
    StartupError --> [*] : Error screen with retry
    
    note right of StorageReading: HydratedBloc.storage.build()
    note right of HomeOpen: MainScreen with five tabs
    note right of FullyDrawn: onLocalAppDrawn signal to Android
```

**Source:** `lib/main.dart` `AppBootstrapper._initApp()`,
`_signalAndroidStartup()`, `_startOptionalServices()`.

**Verification status:** Unverified biometric on physical device (BW-OC-007).

## Implementation

Describes the actual app architecture and code as it exists in the current
source. Grounded in `lib/`, `android/`, `pubspec.yaml`, and
`FEATURE_FLOWS.md`. Authoritative for implemented behavior; planned but
unverified behavior is marked as such.

### 1. App bootstrap and provider setup

**Entry point — `lib/main.dart`:**
- `main()` calls `WidgetsFlutterBinding.ensureInitialized()` then
  `runApp(const AppBootstrapper())`.
- `AppBootstrapper` is a `StatefulWidget` whose `_AppBootstrapperState`:
  1. Signals Android startup via `MethodChannel('com.budget_wise/init')`
     (`onFlutterReady`).
  2. Calls `VoiceInput.initializeDiagnostics()`.
  3. Runs `_initApp()`: opens `SharedPreferences` and a storage directory,
     builds `HydratedStorage`, sets `HydratedBloc.storage`, and on success
     signals `onLocalAppDrawn` to Android and starts optional services.
  4. On storage failure, shows a retry screen.
- `_startOptionalServices()`: on Android, initializes and schedules
  `BackgroundTasks`; on Android/iOS/macOS, calls
  `NotificationRepository.notificationInit()`. Errors caught and logged
  without crashing startup.
- `_AppBootstrapperState.dispose()` disposes `_progressNotifier` and
  `_statusNotifier`.

**BudgetWise widget:**
- `StatefulWidget` with static `GlobalKey<NavigatorState>`.
- Build: `BlocBuilder<SettingsBloc, SettingsState>` reacts to settings
  changes; `initialRoute` is `MainScreen.routeName` (onboarding and local auth
  routes commented out pending redesign); wraps a `MaterialApp` in
  `ToastificationWrapper` with navigatorKey, `onGenerateTitle` from
  `AppLocalizations`, `theme: AppTheme.darkTheme`, localization delegates for
  `en` and `ar`, `locale` from `state.model.language`,
  `onGenerateRoute: Routes.onGenerateRoutes(context)`.

**AppProviders — `lib/shared/app_providers.dart`:**
`AppProviders.initProviders(Widget app, SharedPreferences prefs)`:
1. Restores `LocalLedgerOwner` from prefs or hydrated storage.
2. `MultiRepositoryProvider` provides: `SettingsRepository()`,
   `CurrencyRepository(prefs)`, `CsvService()`,
   `MerchantCategoryLearningRepository(prefs, ledgerOwnerId: owner.id)`.
3. `MultiBlocProvider` provides (lazy: false where noted):
   `NotificationBloc` (lazy: false), `SettingsBloc`, `CategoryBloc`,
   `AccountBloc` (lazy: false), `TransactionBloc` (lazy: false),
   `BucketsBloc` (lazy: false), `HomeBloc`, `SubscriptionBloc` (lazy: false),
   `CurrencyBloc`, `MerchantCategoryLearningBloc`, `CsvBloc`.
All owner-scoped BLoCs receive `ledgerOwnerId`.

**Source:** `lib/main.dart`, `lib/shared/app_providers.dart`.

### 2. Routing

`lib/routes/routes.dart` `Routes.onGenerateRoutes(BuildContext context)`
returns a switch over three route groups:

1. **mainScreensRoutes** — `OnboardingScreen`, `LocalAuthScreen`,
   `PasscodeSetupScreen`, `MainScreen`, `HomeScreen`, `SubscriptionScreen`,
   `BucketsScreen`, `SettingsScreen`, `StatisticsScreenBody` (all with
   `PageTransition`, fade or right-to-left, 500 ms).
2. **detailsScreensRoutes** — `SavingGoalDetailScreen` (args: `savingGoalId`),
   `SubscriptionDetailsScreen`. (`CategoryDetailScreen` commented out.)
3. **editScreensRoutes** — `EditSavingGoalScreen` (args: `savingGoal`),
   `EditAccountScreen` (args: `AccountModel`), `EditProfileScreen`.

**Source:** `lib/routes/routes.dart`.

### 3. BLoC / state management

All feature state uses `flutter_bloc` BLoCs with `HydratedBloc` persistence.

| BLoC | File | Lazy | Owner-scoped |
|------|------|------|-------------|
| `NotificationBloc` | `lib/notifications/view_model/notification_bloc.dart` | yes | No |
| `SettingsBloc` | `lib/settings/view_model/settings_view_model.dart` | No | No |
| `CategoryBloc` | `lib/category/view_model/category_view_model.dart` | No | Yes |
| `AccountBloc` | `lib/accounts/view_model/account_view_model.dart` | No | Yes |
| `TransactionBloc` | `lib/transaction/view_model/transaction_view_model.dart` | No | Yes |
| `BucketsBloc` | `lib/buckets/view_model/buckets_view_model.dart` | No | Yes |
| `HomeBloc` | `lib/home/view_model/home_view_model.dart` | No | No |
| `SubscriptionBloc` | `lib/subscriptions/view_model/subscription_view_model.dart` | No | Yes |
| `CurrencyBloc` | `lib/currency_conversions/view_model/currency_bloc.dart` | No | No |
| `MerchantCategoryLearningBloc` | `lib/transaction/view_model/merchant_category_learning_bloc.dart` | No | No |
| `CsvBloc` | `lib/csv_export/view_model/csv_bloc.dart` | No | No |

**AccountBloc** (key file, `lib/accounts/view_model/account_view_model.dart`)
— the most complex BLoC. Handles:
- **Account CRUD:** create, edit (with `expectedUpdatedAt` staleness check),
  delete (guarded by `canDeleteAccount()`), set default, update expiry.
- **Balance updates:** `AccountEventUpdateBalance` with voice support:
  `verifyVoiceAccountOwner(account, owner)` throws `VoiceRecoveryConflict` on
  owner/currency mismatch or foreign hold; duplicate prevention via
  `hasVoiceBalance(voice.id)`; records `_appliedVoice[voice.id]` marker with
  account, user, currency, delta, revision.
- **Savings movements:** `AccountEventApplySavingsMovement` validates both
  accounts (same currency, same owner, not gold, sufficient funds, not held by
  voice), applies paired balance deltas once, records `_appliedSavingsMovementIds`.
- **Hold/release:** `holdPreparedVoiceBalance()`,
  `releasePreparedVoiceBalance()`, `holdSavingsMovement()`,
  `releaseSavingsMovement()`, `voiceBalanceHeld()`,
  `savingsMovementHeld()`, `_accountMutationHeld()`.
- **Legacy:** `bindLegacyVoiceBalances()`, `hasLegacyVoiceBalance()`,
  `hasUnboundLegacyVoiceBalance()`.
- **Hydration:** `fromJson()` restores accounts, applied savings movements,
  applied voice IDs, applied voice balances, retained voice accounts.
  `toJson()` serializes all. `clear()` retains accounts with voice balance
  holds.
- **Notifications:** `_reconcileAccountNotifications()` and `_notifyLowBalance()`
  reconcile low-balance and card-expiry alerts from settings.

**TransactionBloc** — handles transaction confirmation, publication, balance
application to accounts, category total refreshes. Works with `AccountBloc`
for balance actions and `CategoryBloc` for totals.

**Other BLoCs:** `SettingsBloc` (settings CRUD, account snapshot sync),
`CategoryBloc` (category and budget management), `BucketsBloc` (savings goal
CRUD, contribution/reversal coordination), `SubscriptionBloc` (subscription
CRUD, due payment confirmation, receipt key derivation, next due date),
`HomeBloc` (aggregates balances, recent activity, category totals),
`CurrencyBloc` (currency conversion, cached/dated rates only),
`CsvBloc` (CSV import/export orchestration),
`MerchantCategoryLearningBloc` (merchant-to-category mapping rules),
`NotificationBloc` (notification payload consumption).

**Source:** `lib/shared/app_providers.dart`, individual BLoC files.

### 4. Persistence and local ownership

**HydratedBloc:** All BLoCs extend `HydratedBloc`. Storage built in
`AppBootstrapper._initApp()` via `HydratedStorage.build()` where directory is
`getApplicationDocumentsDirectory()` (or web storage on `kIsWeb`).
`HydratedBloc.storage = storage` set globally. Each BLoC implements
`fromJson(Map)` and `toJson(State)` for hydration.

**SharedPreferences:** Used for `local_ledger_owner_id` (key:
`'local_ledger_owner_id'`), settings values, account snapshots synced via
`SettingsEventSyncAccountsSnapshot`.

**LocalLedgerOwner — `lib/shared/data/local_ledger_owner.dart`:**
`LocalLedgerOwner.restore(SharedPreferences prefs, Storage storage)`:
1. Reads `local_ledger_owner_id` from prefs.
2. Falls back to reading `AccountBloc` snapshot from hydrated storage,
   extracting `userId` from `accountsList`.
3. Selects default owner, then single owner, then empty string.
4. Persists resolved ID back to prefs.
Display name and ledger owner ID separate; changing display name does not
affect ownership.

**Source:** `lib/shared/data/local_ledger_owner.dart`;
`lib/shared/app_providers.dart`; `lib/main.dart`.

### 5. Financial ledger safeguards

**Balance apply once:** `AccountBloc._appliedVoice` map keyed by transaction
ID stores `(accountId, userId, currency, delta, revision)`. Before applying a
voice balance delta: `verifyVoiceAccountOwner()` checks owner match, account
userId match, currency match, no foreign hold; `hasVoiceBalance(voice.id)`
prevents reapplication.

**Savings movement idempotency:** `_appliedSavingsMovementIds` set prevents
applying same movement twice. `holdSavingsMovement()` /
`releaseSavingsMovement()` track in-progress movements;
`savingsMovementHeld()` blocks account mutation during a movement.

**Transfer integrity:** Transfers create paired linked legs with shared
`transferGroupId`. Statistics excludes transfer legs and system balance changes
from income and expense.

**Currency matching:** Balance-changing actions require matching transaction
currency and account currency. Cross-currency balance writes refused. Historical
foreign-currency records whose original account debit was never stored remain
visible but read-only.

**Recovery:** `AccountBloc.clear()` retains accounts with active voice balance
holds and writes empty snapshot. On restart, `fromJson()` restores retained
voice accounts and prefers retained snapshot when it matches applied balances.
Interrupted operations resume using persisted IDs.

**Source:** `lib/accounts/view_model/account_view_model.dart`.

### 6. Android native integrations

**Voice input channel — `android/app/src/main/kotlin/com/example/budget_wise/VoiceInputChannel.kt`:**
- `MethodChannel('com.budget_wise/voice')` for `start`, `cancel`, `level`,
  `stop`, `evaluatePcm`.
- `MethodChannel('com.budget_wise/init')` for `onFlutterReady`,
  `onLocalAppDrawn`.
- Android owns microphone, PCM buffer, Moonshine model, worker threads.
- Bounded mono PCM16 at 16 kHz; streaming architecture with batch invocation
  after stop.
- Model files verified by SHA-256 manifest; loaded into app-private storage.
- Cancellation stops capture, clears buffers, suppresses pending transcript.
- Diagnostic logging via `android.util.Log.println` with `BW.*` tags, gated by
  `BuildConfig.DEBUG`.

**Background tasks — `lib/shared/utils/background_tasks.dart` `BackgroundTasks`:**
`initialize()` and `scheduleTasks()` using `workmanager`. Called from
`AppBootstrapper._startOptionalServices()` on Android.

**Notifications — `lib/notifications/data/repositories/notification_repository.dart` `NotificationRepository.notificationInit()`:**
Initializes `flutter_local_notifications` on Android/iOS/macOS. Called from
`AppBootstrapper._startOptionalServices()`.

**Permissions:** `permission_handler` for microphone, SMS, notifications,
biometric. Android release manifest strips INTERNET and Firebase entries;
debug/profile retain network for Flutter tooling.

**Source:** `android/app/src/main/kotlin/`;
`lib/shared/utils/background_tasks.dart`;
`lib/notifications/data/repositories/notification_repository.dart`.

### 7. Permissions

| Permission | Purpose | Platform | Plugin |
|------------|---------|----------|--------|
| Microphone | Voice capture | Android | `permission_handler` + native |
| SMS | Read financial SMS drafts | Android | `permission_handler` |
| Notifications | Local reminders and alerts | Android | `flutter_local_notifications` |
| Biometric | App unlock | Android | `local_auth` |
| Storage/files | CSV import/export | Android | `file_picker` |

Manual entry remains available without microphone or SMS access.

**Source:** `lib/shared/utils/`, `android/app/src/main/AndroidManifest.xml`;
`APP_SPEC.md` §Local data and permissions.

### 8. Local notifications

`flutter_local_notifications` + `workmanager` for scheduling.
`NotificationRepository` handles `notificationInit()`; schedule/cancel daily
transaction reminders, subscription renewals, savings reminders, category
budget alerts, card expiry alerts. Controlled by master preference
(`allNotificationsEnabled`) and feature settings.

`BackgroundTasks.scheduleTasks()` schedules background work on Android.

**Verification status:** Daily reminder/master controls verified on emulator
(BW-VR-002); future notification delivery unverified (BW-OC-004).

**Source:** `lib/notifications/`, `lib/shared/utils/background_tasks.dart`.

### 9. Localization and assets

**Localization:** `flutter_localizations` with `AppLocalizations.delegate`.
Supported locales: `en`, `ar`. Locale driven by `SettingsModel.language`.
`intl` for message formatting. Arabic RTL layout supported.

**Assets:** `assets/images/` (app icons, UI images); `assets/lottie/`
(animations); `assets/bank_logos/` (card/bank logos);
`assets/fonts/IBMPlexSans-Regular.ttf`, `IBMPlexSans-Bold.ttf`;
`android/app/src/main/assets/moonshine-ar-v1/` (Moonshine model, 8 files,
~32 MB, with SHA-256 manifest).

**Source:** `pubspec.yaml` flutter assets/fonts; `lib/l10n/`;
`lib/main.dart`.

### 10. CSV exchange

`lib/csv_export/service/csv_service.dart` `CsvService` and
`lib/csv_export/view_model/csv_bloc.dart` `CsvBloc`.

**Schema (9 columns, in order):**
```
Date,Entry Type,Financial Type,Title/Name,Amount,Currency,Category,Account,Notes/Details
```

- **Export:** date range → transaction, subscription, savings contribution
  rows → device file picker.
- **Import:** pick file → validate columns/rows → map candidates → skip
  duplicates → dispatch to `TransactionBloc`, `SubscriptionBloc`, `BucketsBloc`.

**Verification status:** Unverified through system picker (BW-OC-005).

**Source:** `lib/csv_export/`.

### 11. Build configuration

| File | Purpose |
|------|---------|
| `pubspec.yaml` | Flutter 3.47.9 compatible, SDK `^3.10.1`, dependencies, assets, fonts, launcher icons |
| `analysis_options.yaml` | `flutter_lints` analyzer, excludes build/android/ios/web/windows/macos/linux |
| `android/app/build.gradle.kts` | minSdk 26, namespace, build types |
| `android/build.gradle.kts` | Gradle plugin, Kotlin versions |
| `android/settings.gradle.kts` | Project settings |
| `android/gradle.properties` | Gradle properties |

**Flutter version:** 3.47.9 (pinned by CI). **Version:** 1.0.0+1.

**Source:** `pubspec.yaml`, `android/`, `analysis_options.yaml`.

### 12. Verification limits

Per project `AGENTS.md`, the Flutter test suite is temporarily disabled.
`flutter test` is not run. No new unit, widget, or integration tests will be
written.

**Verification commands (from README):**
```sh
flutter pub get
flutter gen-l10n
flutter analyze
dart tool/voice_parser_evaluation.dart
dart tool/voice_reviewer_evaluation.dart
flutter build apk --debug --target-platform android-arm64,android-x64 --no-pub
```

**Verification records (observed):** see Requirements section table BW-VR-001
through BW-VR-010.

**Outstanding device checks:** see Requirements section table BW-OC-001
through BW-OC-007.

**Platform coverage:** Android is the build and verification target. Other
Flutter platforms (iOS, web, windows, macos, linux) have scaffolding only;
feature parity unverified.

**Source:** `APP_SPEC.md` §Verification;
`BUDGETWISE_OFFLINE_RELEASE_PROGRESS.md`; `OFFLINE_VOICE.md`.
