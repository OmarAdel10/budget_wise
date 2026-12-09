# BudgetWise app specification

This specification describes BudgetWise on the offline-ledger branch. See [README](README.md) for setup and [feature flows](FEATURE_FLOWS.md) for interaction and state diagrams.

## Product and platform

BudgetWise is a single-device personal ledger with features for manual budgeting, recurring obligations, savings plans, and on-device draft suggestions. The app supports English and Arabic interface text. The Android target starts at API 26. Android voice entry uses a bundled Egyptian Arabic speech model. Android SMS and local jobs depend on platform permissions and scheduling behavior.

## Startup, onboarding, security, and navigation

- Load local preferences and hydrated storage before opening the local app. Route to onboarding or the device-local passcode screen when needed. After those gates, Home is the main tab.
- Onboarding collects locally useful information such as initial income, currency, and category choices. Keep existing settings and stored records when an installation upgrades from an earlier build.
- Optional biometric unlock uses the device authentication API. When enabled, the local app lock protects access to the UI. Prefer the operating system’s device lock and storage protections for device-level security.
- The main tabs are Home, Subscriptions, Savings, Statistics, and Settings. Accounts and category management also open through related screens and sheets.
- Register supported background services after the local app can draw. Required storage failures surface a local retry. Android reports a fully drawn marker for startup measurement.

## Profile and settings

- Store an editable local display name. The display name does not alter ledger IDs or recovery ownership.
- Read existing hydrated snapshots and preserve account and transaction IDs. A local owner may adopt a single recognizable legacy owner. Keep unmatched legacy records intact, and require the matching owner where a balance movement or recovery needs it.
- Persist preferences for language, currency display, review and entry controls, calendar boundaries, local security, and notifications. Existing app lock and biometric settings remain local.
- Let users pick whether the primary Home action opens voice capture or the manual entry sheet. The alternative action stays available from Home.

## Accounts and ledger

- Support cash, card, wallet, savings, and gold accounts. Account-specific fields include wallet provider, card details such as expiry and limit where applicable, and locally entered gold information.
- Keep account balances in native currency. The all-accounts summary uses the default-currency subtotal. Select an available account when adding an income, expense, or transfer. A goal-linked account or a savings account with a balance cannot be deleted directly.
- Store transfers as paired linked legs. Statistics excludes system balance changes and transfer legs from income and expense. Savings movements share the ledger but have a distinct contribution category.
- Match transaction currency to the selected account for balance-changing actions. Require matching currency on new transfers. Historical foreign-currency records whose original account debit was never stored can remain visible but read-only. Exchange rates, when available, come from an existing dated cache and serve as estimates.
- Keep low-balance warnings and card-expiry reminders local and controlled by the relevant settings.

## Transaction entry

### Manual entry

Choose income or expense, enter the amount and date, and select an account. A category is optional. The ledger records accepted changes locally and updates the related balance. An uncategorized entry counts toward cash flow and appears in the uncategorized breakdown. Category totals and warning logic follow ledger activity. Exact recovery guarantees below apply to the specialized confirmed-draft path.

### Voice entry

Android captures bounded mono PCM16 at 16 kHz. It normalizes audio and runs the bundled Moonshine Arabic model on a worker. The app obtains a transcript after stop. It parses spoken and written amounts, currencies, transaction cues, descriptions, and dates, then matches eligible category and account suggestions from the current local state. It preserves ambiguity for human review. The user can correct, remove, or confirm drafts.

For confirmed items, the transaction journal stores a stable ID and checked payload before balance application. The account store records an applied marker alongside the balance. The transaction store then publishes the record and acknowledges completion. Recovery reuses those IDs and verifies the account, currency, owner, and payload before proceeding. Items confirmed in a group advance independently and in order.

### SMS drafts and merchant rules

Android can inspect eligible incoming messages when SMS access is granted. It parses supported financial notifications and stores suggestions for review. Eligible merchant rules can suggest a category during review. Background drafts can appear after a relaunch. Confirm or decline an SMS draft explicitly. A mismatched or unresolved record requires a correction before affecting a balance. Merchant categorization rules remain local.

### CSV exchange

Settings provides import and export using the device file picker. The supported schema uses these columns in order:

```text
Date,Entry Type,Financial Type,Title/Name,Amount,Currency,Category,Account,Notes/Details
```

Export takes a date range and includes supported transaction, subscription, and savings contribution rows. Import validates the structure and fields, builds local candidates, checks existing records for duplicates, and delegates accepted rows to the BLoCs. Keep the original app data where you need a complete device backup, account and category configuration, app preferences, or incomplete recovery checkpoints.

## Categories and budgets

Define income and expense categories and optional monthly expense limits. For a budget alert, count qualifying ledger expenses in the configured budget currency for the current month. Skip transfers and system entries. Reaching a threshold can show an in-app warning and produce a local notification when allowed. Opening the alert routes to the category details if the ID resolves.

## Subscriptions and renewals

An active subscription links to a payment account, expense category, native currency, billing rule, and due date. Show upcoming renewals in due-date order and show monthly and yearly commitment estimates grouped by currency. Billing recurrence keeps the intended day where possible and clamps for shorter months.

Record a due payment explicitly. The receipt key is derived from the subscription ID and scheduled occurrence. The transaction writer first acknowledges the durable ledger and balance change. Only then does the subscription advance its next due date. Following an interrupted attempt, an existing receipt can complete the schedule update without a second debit. Ordinary transaction actions cannot edit or delete the receipt independently of its subscription. Paused subscriptions skip future reminder scheduling until reactivated.

## Savings plans and movements

A goal records its target, deadline, source account, and linked savings account. Use accounts with the same native currency and valid local ownership. The plan can track scheduled days and their completion. Changing a plan does not itself transfer money.

For a new contribution or a change to one the app recorded, calculate the minor-unit delta from its saved receipt. Journal the movement and validate the accounts and available balance, then update both balances and append linked ledger legs with deterministic IDs. Publish the goal and receipt once the writes acknowledge. Startup recovery checks journal and markers to complete interrupted work. A reversal uses the recorded amount. Funded days remain visible after plan changes. A legacy completed day whose funded amount cannot be verified may remain read-only.

## Statistics

Choose a month and a native currency. The cash-flow graph and category breakdown use locally recorded transactions. Transfers and system movements are excluded from ordinary income and spending. Subscription expense charts use recorded payments, independently of projected commitments. The savings view derives net contributions from linked ledger activity, including recorded reversals. Historical spending with an unavailable category remains visible in an uncategorized group. Drilldowns keep the selected time period and currency.

## Notifications and routing

The app schedules reminders on the device. The master preference and feature settings control daily transaction reminders, subscription renewals, savings reminders, category budget alerts, and card expiry alerts. Permission checks respect platform settings. The operating system may deliver inexact reminders later than their target time.

When the operating system opens the app for a notification, a pending payload can wait behind startup or local unlock. The Home shell routes supported account, category, SMS, subscription, savings, and transaction payloads to their related screen or sheet.

## Verification

| Scope | Evidence |
| --- | --- |
| Previous voice snapshot | Android debug build and emulator hot reload succeeded. Authored parser and matching regressions passed, including the incident replays. |
| Local notification milestone | Android debug APK installed without clearing data. Real Daily Reminder and master controls each removed the pending daily alarm and restored a single copy. Flutter analyzer and CI passed. |
| Offline app and profile | The debug APK installed over existing emulator data with Wi-Fi and mobile data disabled. Home retained the EGP 1,000 account fixture. A display-name edit survived a cold restart. The merged Android release manifest excludes INTERNET and Firebase entries. |
| Local finance integration | Strict Flutter analyzer, formatting, parser replays, and disposable recurrence and savings movement checks passed. The final debug candidate retained the Home and Statistics figures after reinstall and five offline cold launches. |
| Savings ledger | In the offline emulator, a contribution moved EGP 1 from the disposable funding account to the goal account. Reversing it restored both balances. The combined balance stayed at EGP 1,000 and Home cash flow excluded both movements. |
| Subscription renewal | An explicit EGP 25 emulator payment produced one recorded receipt, advanced the next due date by one billing occurrence, and left EGP 975. |
| Statistics UI | The December receipt appeared in the EGP expense drilldown and the paid-subscriptions total. Switching to January showed zero expenses and the empty month message. |
| Manual expense | A fresh EGP 2 expense saved without a category on the offline emulator. Combined spending reached EGP 32 and the remaining balance matched EGP 968. The final packaged build reopened with EGP 32 in Statistics expenses and EGP 25 in paid subscriptions. A disposable classifier replay verified that older uncategorized entries count as cash flow while transfers and balance adjustments remain excluded. |
| Physical Android voice | Fresh offline speech capture and financial recovery on the Realme remain unverified. Authored transcript tests cannot measure microphone or speech accuracy. |

The five-sample debug initial-display medians were 2,248 ms before the offline migration and 3,005 ms for the final APK. The runs used the same emulator with networking disabled, with different workstation load and accumulated fixture state. They do not establish a startup speedup. The x86-64 debug APK sizes were 212.7 MB before migration and 134.7 MB after.

Remaining device checks include signed release startup, Android microphone and SMS behavior, OS biometric authentication, CSV import and export through the system picker, future notification delivery, and forced interruption at ledger recovery checkpoints.
