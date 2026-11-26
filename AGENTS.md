# BudgetWise — AGENTS.md

## Global Development Environment & Branch Architecture Workspace

This file is the operating contract for all agent work on this project. Where
this file conflicts with `~/.agents/AGENTS.md` (the global contract), the
global file wins unless the user explicitly says otherwise.

## Tests Rule (Current Policy)

**Tests are temporarily disabled for this project.** Per user decision:

- The `test/` directory has been deleted from the repository.
- No new unit tests, widget tests, or integration tests will be written for the foreseeable future.
- `flutter test` is not run as part of any commit or review gate.
- Test coverage analysis is skipped.
- Tests will be re-introduced later at a date TBD by the user. When re-introduced, this rule will be removed and the `implement-review-ship` coverage gate will apply again.

## Mandatory Implementation Workflow

Every implementation task MUST load and follow
`~/.agents/skills/implement-review-ship/SKILL.md` before the first edit.

## Branch Lifecycle

- `development` is the canonical integration branch (remote-backed `origin/development`). Changes arrive ONLY via feature-branch PRs merged by the user.
- Direct commits to `development` are FORBIDDEN. The agent never merges into `development` or `master`.
- `new-design` is the active feature branch for the Add Account Redesign work.
- Branch taxonomy: `feature/{kebab-case-name}`, `fix/{kebab-case-name}`, `refactor/{kebab-case-name}`, `perf/{kebab-case-name}`, `chore/{kebab-case-name}`, `docs/{kebab-case-name}`, `release/{version}`.
- **NEVER DELETE BRANCHES.** No branch — local or remote — is ever deleted for any reason.

## Commit Protocol

- Every state change is committed via the `emoji-commit` skill — no manual `git commit` calls.
- `git add -A` / `git add .` are FORBIDDEN. Stage by explicit path only.
- Before committing, review the staged diff for secrets, keys, env files, and `print`/`debugPrint`.
- Never commit: `.dart_tool/`, `build/`, `.idea/`, `*.iml`, `*.log`, `.DS_Store`.

## Verification (FAST Gate — Per Commit)

1. `dart format --set-exit-if-changed lib test` — skip if no `test/` directory exists
2. `flutter analyze` — must exit 0 (infos are failures)
3. No `print(`/`debugPrint(` outside tests in the staged diff
4. No secrets/keys/tokens in the staged diff
