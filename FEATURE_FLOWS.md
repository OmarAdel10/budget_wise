# BudgetWise feature flows

These diagrams describe the offline-ledger branch. Each group shows decisions, the participating types in UML, and the order of local operations. Durable acknowledgments appear explicitly where a writer uses them.

## Startup, onboarding, lock, profile, and preferences

### Flowchart

```mermaid
flowchart TD
  A[Launch app] --> B[Read local preferences and open hydrated storage]
  B --> C{Storage ready?}
  C -->|No| D[Show retry] --> B
  C -->|Yes| E{Onboarding complete?}
  E -->|No| F[Set up initial local budget]
  E -->|Yes| G{Local lock enabled?}
  G -->|Yes| H[Verify passcode or device authentication]
  F --> I[Open Home and attach optional local services]
  G -->|No| I
  H -->|Success| I
  H -->|Failed or canceled| H
  I --> J[Open Settings]
  J --> K[Edit local display name or preference]
  K --> L[Persist settings and update the interface]
```

### UML

```mermaid
classDiagram
  class AppBootstrapper
  class OnboardingScreen
  class LocalAuthScreen
  class SettingsModel {
    +String localProfileName
    +String language
    +String defaultCurrency
    +bool localAuthEnabled
  }
  class SettingsBloc
  class LocalLedgerOwner {
    +String id
  }
  class HydratedStorage
  AppBootstrapper --> HydratedStorage
  AppBootstrapper --> SettingsBloc
  AppBootstrapper --> LocalLedgerOwner
  OnboardingScreen --> SettingsBloc
  LocalAuthScreen --> SettingsBloc
  SettingsBloc --> SettingsModel
  SettingsBloc --> HydratedStorage
```

### Sequence

```mermaid
sequenceDiagram
  actor User
  participant Boot as AppBootstrapper
  participant Disk as Device storage
  participant Gate as Onboarding or local lock
  participant Home as MainScreen
  participant Settings as SettingsBloc
  User->>Boot: Launch
  Boot->>Disk: Open preferences and hydrated state
  Disk-->>Boot: Return existing local state
  Boot->>Gate: Evaluate onboarding and lock preferences
  opt Onboarding or unlock is required
    User->>Gate: Complete setup or authenticate
  end
  Gate-->>Home: Open main tabs
  Boot->>Boot: Start optional platform services
  User->>Settings: Edit profile or preference
  Settings->>Disk: Persist local settings
  Settings-->>User: Show updated setting
```

## Home, accounts, manual entry, and transfers

### Flowchart

```mermaid
flowchart TD
  A[Open Home] --> B[Read balances and recent entries]
  B --> C{Choose an action}
  C -->|Manage account| D[Edit account details and local alerts]
  C -->|Add income or expense| E[Enter amount, date, account and category]
  C -->|Transfer| F[Choose two compatible accounts and amount]
  D --> G[Update account state]
  E --> H{Valid ledger action?}
  F --> H
  H -->|No| I[Keep form open for correction]
  H -->|Yes| J[Record transaction or linked transfer legs]
  J --> K[Update balances and category totals]
  G --> B
  K --> B
```

### UML

```mermaid
classDiagram
  class HomeBloc
  class AccountBloc
  class AccountModel {
    +String id
    +String currency
    +double balance
  }
  class TransactionBloc
  class TransactionModel {
    +String id
    +String accountId
    +String transferGroupId
    +String transactionCurrency
    +double transactionAmount
  }
  class CategoryBloc
  HomeBloc --> TransactionBloc
  HomeBloc --> CategoryBloc
  AccountBloc --> AccountModel
  TransactionBloc --> TransactionModel
  TransactionBloc --> AccountBloc : balance actions
  TransactionBloc --> CategoryBloc : totals refresh
  AccountModel "1" <-- "*" TransactionModel
```

### Sequence

```mermaid
sequenceDiagram
  actor User
  participant UI as Home and entry sheets
  participant Accounts as AccountBloc
  participant Ledger as TransactionBloc
  participant Categories as CategoryBloc
  User->>UI: Choose account, income, expense, or transfer
  alt Account changes
    UI->>Accounts: Submit account fields
    Accounts-->>UI: Update account state
  else Manual ledger change
    UI->>Ledger: Submit checked amount and record fields
    Ledger->>Accounts: Apply eligible balance updates
    Ledger->>Categories: Refresh category totals
    Ledger-->>UI: Publish transaction or paired transfer
  end
```

## Android voice review

### Flowchart

```mermaid
flowchart TD
  A[Tap microphone action] --> B{Microphone permission?}
  B -->|No| C[Offer permission or return to manual entry]
  B -->|Yes| D[Capture bounded PCM]
  D --> E{Stopped or canceled?}
  E -->|Canceled| F[Clear capture buffers]
  E -->|Stopped| G[Run bundled Moonshine locally]
  G --> H[Parse transcript into review drafts]
  H --> I{User verifies fields and confirms?}
  I -->|No| J[Edit, remove, or discard draft]
  J --> H2[Show current review] --> I
  I -->|Yes| K[Journal checked payload and ID]
  K --> L[Apply balance and marker]
  L --> M[Publish transaction]
  M --> N[Acknowledge local save]
  K -. Interrupted .-> R[Resume using persisted ID]
  L -. Interrupted .-> R
```

### UML

```mermaid
classDiagram
  class VoiceTransactionSheet
  class VoiceInput
  class VoiceInputChannel
  class VoiceDraft
  class TransactionBloc
  class AccountBloc
  class HydratedStorage
  VoiceTransactionSheet --> VoiceInput
  VoiceInput --> VoiceInputChannel : capture and inference
  VoiceTransactionSheet --> VoiceDraft : parse and review
  VoiceTransactionSheet --> TransactionBloc : explicit confirmation
  TransactionBloc --> AccountBloc : checked balance write
  TransactionBloc --> HydratedStorage : journal and publish
  AccountBloc --> HydratedStorage : balance and marker
```

### Sequence

```mermaid
sequenceDiagram
  actor User
  participant Review as VoiceTransactionSheet
  participant Android as Android voice channel
  participant Parse as Dart parser
  participant Ledger as TransactionBloc
  participant Accounts as AccountBloc
  User->>Review: Record and stop
  Review->>Android: Capture and transcribe locally
  Android-->>Review: Return transcript
  Review->>Parse: Extract and resolve draft fields
  Parse-->>Review: Suggest editable values
  User->>Review: Verify and confirm an item
  Review->>Ledger: Confirm with stable ID
  Ledger->>Ledger: Persist pending transaction
  Ledger->>Accounts: Apply once and persist balance marker
  Accounts-->>Ledger: Acknowledge balance
  Ledger->>Ledger: Persist visible transaction and clear checkpoint
  Ledger-->>Review: Acknowledge local save
```

## Android SMS drafts and merchant rules

### Flowchart

```mermaid
flowchart TD
  A[Eligible Android SMS arrives] --> B{Permission granted?}
  B -->|No| F[Use manual entry]
  B -->|Yes| C[Parse supported financial message and check prior processing]
  C --> D{Matching draft data?}
  D -->|No| G[Leave ledger unchanged]
  D -->|Yes| H[Queue draft for review]
  H --> I[Show Pending SMS with eligible merchant hint]
  I -->|Decline| G
  I -->|Review and confirm| J[Validate account, currency and category]
  J -->|Needs correction| I
  J -->|Accepted| K[Record through transaction flow]
  I --> L[Create or edit a local merchant rule for future suggestions]
```

### UML

```mermaid
classDiagram
  class SmsService
  class SmsDraftModel
  class MerchantCategoryMapping
  class MerchantCategoryLearningRepository
  class PendingSmsBottomSheet
  class TransactionBloc
  SmsService --> SmsDraftModel : parse
  MerchantCategoryLearningRepository --> MerchantCategoryMapping : persist locally
  PendingSmsBottomSheet --> SmsDraftModel : review
  PendingSmsBottomSheet --> MerchantCategoryLearningRepository : merchant hint
  PendingSmsBottomSheet --> TransactionBloc : confirm or decline
```

### Sequence

```mermaid
sequenceDiagram
  participant Phone as Android SMS
  participant Parser as SmsService
  participant Rules as Local merchant rules
  participant Drafts as Pending drafts
  actor User
  participant Ledger as TransactionBloc
  Phone->>Parser: Deliver permitted message
  Parser->>Drafts: Queue recognized suggestion
  Drafts->>Rules: Look up compatible merchant hint when enabled
  User->>Drafts: Review, edit, and confirm or decline
  alt Confirm with valid fields
    Drafts->>Ledger: Submit reviewed transaction
    Ledger-->>User: Show ledger result
  else Declined or needs correction
    Drafts-->>User: Clear or keep suggestion
  end
```

## CSV import and export

### Flowchart

```mermaid
flowchart TD
  A[Open Settings and choose CSV action] --> B{Import or export?}
  B -->|Import| C[Pick a CSV file]
  C --> D[Validate columns and rows]
  D -->|Invalid| E[Show import error]
  D -->|Valid| F[Map compatible rows and skip duplicates]
  F --> G[Dispatch locally through feature blocs]
  B -->|Export| H[Choose date range and destination]
  H --> I[Generate supported rows]
  I --> J[Write via device file picker]
```

### UML

```mermaid
classDiagram
  class CsvBloc
  class CsvService
  class CsvImportRow
  class TransactionBloc
  class SubscriptionBloc
  class BucketsBloc
  CsvBloc --> CsvService : parse and generate
  CsvService --> CsvImportRow
  CsvBloc --> TransactionBloc
  CsvBloc --> SubscriptionBloc
  CsvBloc --> BucketsBloc
```

### Sequence

```mermaid
sequenceDiagram
  actor User
  participant CSV as CsvBloc
  participant Service as CsvService and file picker
  participant Blocs as Financial blocs
  User->>CSV: Request import or export
  alt Import
    CSV->>Service: Pick and parse CSV
    Service-->>CSV: Return validation result
    opt Valid supported rows
      CSV->>Blocs: Map and import eligible records
      Blocs-->>CSV: Return local import result
    end
  else Export
    CSV->>Blocs: Read local snapshots for date range
    CSV->>Service: Generate rows and save file
  end
  CSV-->>User: Show outcome
```

## Categories, budgets, and local notifications

### Flowchart

```mermaid
flowchart TD
  A[Edit categories or budget] --> B[Save local settings]
  C[Income or expense changes] --> D[Recalculate qualifying category totals]
  D --> E{Monthly limit reached?}
  E -->|Yes| F[Show applicable warning]
  F --> G{Alerts allowed?}
  B --> H[Reconcile enabled reminder schedules]
  G -->|Yes| I[Post local budget alert]
  H --> J[Android schedules daily or feature reminder]
  I --> K[User opens alert]
  J --> K
  K --> L[Resolve payload after startup or unlock]
  L --> M[Open related destination]
```

### UML

```mermaid
classDiagram
  class CategoryBloc
  class CategoryModel {
    +String id
    +double budgetAmount
  }
  class TransactionBloc
  class SettingsBloc
  class NotificationRepository
  class NotificationBloc
  class MainScreen
  CategoryBloc --> CategoryModel
  TransactionBloc --> CategoryBloc : spending totals
  TransactionBloc --> NotificationRepository : crossing alert
  SettingsBloc --> NotificationRepository : daily schedule and preferences
  NotificationRepository --> NotificationBloc : notification payload
  MainScreen --> NotificationBloc : consume pending payload
```

### Sequence

```mermaid
sequenceDiagram
  actor User
  participant Ledger as TransactionBloc
  participant Categories as CategoryBloc
  participant Settings as SettingsBloc
  participant Alerts as Local notifications
  participant App as NotificationBloc and MainScreen
  User->>Categories: Set budget and categories
  User->>Settings: Change alert preferences
  Settings->>Alerts: Cancel or reconcile applicable schedules
  Ledger->>Categories: Refresh totals from local records
  opt Budget threshold crossed and alerts allowed
    Ledger->>Alerts: Post category alert
  end
  User->>Alerts: Open a delivered alert
  Alerts->>App: Deliver stored route payload
  App-->>User: Open matching details after app is ready
```

## Subscriptions and renewals

### Flowchart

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
```

### UML

```mermaid
classDiagram
  class SubscriptionBloc
  class SubscriptionModel {
    +String accountId
    +String categoryId
    +DateTime nextBillingDate
    +int billingDay
    +String currency
  }
  class BillingUtils
  class TransactionBloc
  class NotificationRepository
  SubscriptionBloc --> SubscriptionModel
  SubscriptionBloc --> BillingUtils : recurrence and receipt ID
  SubscriptionBloc --> TransactionBloc : acknowledged payment
  SubscriptionBloc --> NotificationRepository : reminders
```

### Sequence

```mermaid
sequenceDiagram
  actor User
  participant Subscription as SubscriptionBloc
  participant Rules as BillingUtils
  participant Ledger as TransactionBloc
  participant Reminders as NotificationRepository
  User->>Subscription: Confirm current due occurrence
  Subscription->>Rules: Derive receipt key from due date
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
```

## Savings goals, contributions, and reversals

### Flowchart

```mermaid
flowchart TD
  A[Create a goal with target and funding account] --> B[Link or create matching savings account]
  B --> C[Show plan and due days]
  C --> D[Choose contribution, adjustment, or reversal]
  D --> E{Account, balance, and receipt checks pass?}
  E -->|No| F[Keep prior goal and balances]
  E -->|Yes| G[Persist goal movement journal]
  G --> H[Apply both account balances once]
  H --> I[Append linked ledger legs once]
  I --> J[Persist goal progress and actual receipt]
  G -. Interrupted .-> K[Resume journal at launch]
  H -. Interrupted .-> K
  I -. Interrupted .-> K
```

### UML

```mermaid
classDiagram
  class BucketsBloc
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
  }
  class AccountBloc
  class TransactionBloc
  BucketsBloc --> SavingGoalModel
  BucketsBloc --> SavingsMovement : persisted movement journal
  SavingsMovement --> AccountBloc : pair of balance deltas
  SavingsMovement --> TransactionBloc : pair of ledger records
```

### Sequence

```mermaid
sequenceDiagram
  actor User
  participant Savings as BucketsBloc
  participant Accounts as AccountBloc
  participant Ledger as TransactionBloc
  participant Disk as Hydrated snapshots
  User->>Savings: Fund a day or adjust an existing receipt
  Savings->>Disk: Persist movement and expected prior receipt
  Savings->>Accounts: Apply paired balance change by movement ID
  Accounts->>Disk: Acknowledge balances and movement marker
  Savings->>Ledger: Publish paired transaction records
  Ledger->>Disk: Acknowledge transaction snapshot
  Savings->>Disk: Persist goal progress and actual receipt
  Savings-->>User: Show updated progress
```

## Statistics and drilldowns

### Flowchart

```mermaid
flowchart TD
  A[Open Statistics] --> B[Choose month and native currency]
  B --> C[Read matching ledger activity]
  C --> D[Classify cash flow, payments, and savings]
  D --> E[Calculate cards, trend, and breakdowns]
  E --> F{Rows for selected view?}
  F -->|No| G[Show empty state]
  F -->|Yes| H[Display results and category totals]
  H --> I[Open a drilldown scoped to the same selection]
```

### UML

```mermaid
classDiagram
  class StatisticsScreen
  class StatisticsBloc
  class StatisticsModel
  class TransactionBloc
  class CategoryBloc
  class BucketsBloc
  class SubscriptionBloc
  StatisticsScreen --> StatisticsBloc
  StatisticsBloc --> StatisticsModel
  StatisticsBloc --> TransactionBloc : recorded activity
  StatisticsBloc --> CategoryBloc : categories
  StatisticsBloc --> BucketsBloc : goal labels
  StatisticsBloc --> SubscriptionBloc : plan labels
```

### Sequence

```mermaid
sequenceDiagram
  actor User
  participant Screen as StatisticsScreen
  participant Stats as StatisticsBloc
  participant Ledger as Local financial state
  User->>Screen: Choose month, currency, and view
  Screen->>Stats: Apply selected filters
  Stats->>Ledger: Read local transactions and labels
  Stats->>Stats: Aggregate relevant records
  Stats-->>Screen: Return cards, chart and breakdown
  User->>Screen: Open supporting transactions
  Screen-->>User: Present same-month, same-currency ledger rows
```
