# BudgetWise project documentation overview & index

This file is the central entry point for all BudgetWise project documentation.

## Purpose

BudgetWise is an offline-first personal finance Flutter app for Android. All financial data is stored locally (HydratedBloc + shared_preferences). The app supports English and Arabic, manual and voice transaction entry, SMS drafts, categories/budgets, subscriptions, savings goals, statistics, CSV import/export, local notifications, and optional biometric unlock.

## Documentation contents

| Document | Purpose |
|----------|---------|
| [README.md](../README.md) | Project overview, setup, verification, developer map |
| [APP_SPEC.md](../APP_SPEC.md) | Feature rules, limits, verification record |
| [FEATURE_FLOWS.md](../FEATURE_FLOWS.md) | Interaction flowcharts, UML models, sequences |
| [docs/OVERVIEW_AND_INDEX.md](docs/OVERVIEW_AND_INDEX.md) | This file — central index and navigation |
| [docs/BUDGETWISE_DIAGRAMS_AND_IMPLEMENTATION.md](docs/BUDGETWISE_DIAGRAMS_AND_IMPLEMENTATION.md) | All diagrams (use case, scenarios, activity, class, sequence, architecture, state machine) + implementation documentation |
| [OFFLINE_VOICE.md](../OFFLINE_VOICE.md) | Offline voice implementation detail |
| [OFFLINE_VOICE_PROGRESS.md](../OFFLINE_VOICE_PROGRESS.md) | Offline voice implementation progress |
| [docs/reports/budgetwise-offline-voice/budgetwise-offline-voice.pdf](docs/reports/budgetwise-offline-voice/budgetwise-offline-voice.pdf) | IEEE voice report (PDF) |
| [docs/reports/budgetwise-offline-voice/budgetwise-offline-voice.tex](docs/reports/budgetwise-offline-voice/budgetwise-offline-voice.tex) | IEEE voice report LaTeX source |
| [docs/reports/budgetwise-offline-voice/BUILD.md](docs/reports/budgetwise-offline-voice/BUILD.md) | Voice report build notes |
| [docs/BUDGETWISE_OFFLINE_RELEASE_PROGRESS.md](docs/BUDGETWISE_OFFLINE_RELEASE_PROGRESS.md) | Release progress |
| [AGENTS.md](../AGENTS.md) | Agent operating contract |

## Deliverables coverage

The nine required documentation deliverables are consolidated into
`docs/BUDGETWISE_DIAGRAMS_AND_IMPLEMENTATION.md`:

| # | Deliverable | Section in diagrams file |
|---|-------------|--------------------------|
| 1 | Deterministic functional & non-functional requirements with IDs & acceptance criteria | Requirements |
| 2 | UML use case diagram | Use Case Diagram |
| 3 | Structured use case scenarios (actors, preconditions, main flow, alternate/error flows) | Use Case Scenarios |
| 4 | Activity diagrams for important user workflows | Activity Diagrams |
| 5 | Class diagrams for main domain & service areas | Class Diagrams |
| 6 | Sequence diagrams for important workflows | Sequence Diagrams |
| 7 | Architecture views: logical, physical, deployment | Architecture Views |
| 8 | State machine diagrams (voice review, financial recovery) | State Machine Diagrams |
| 9 | Implementation documentation | Implementation |

## Verification notes

- **Tests disabled:** Per project [AGENTS.md](../AGENTS.md), the Flutter test suite is temporarily disabled. `flutter test` is not run.
- **CodeRabbit blocked:** CodeRabbit CLI is installed but authentication is expired; the user must run `coderabbit auth login` before the review gate can complete.
- **Unverified device behavior:** Physical microphone, SMS, biometric authentication, future notification delivery, CSV system picker, signed release startup, and interrupted persistence are not yet verified on a physical device. These are marked throughout the docs.
