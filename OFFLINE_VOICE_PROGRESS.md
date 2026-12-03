# Offline voice implementation progress

## Voice parser reliability follow-up

- Recognize `متين جنيه` and joined amounts such as `ألف ومتين جنيه` using the existing exact amount parser. Guard against interpreting adjectives, signed amounts, and partial compounds as confirmed amounts.
- Keep an adjacent standalone cash cue separate from the transaction text. Only compatible cash accounts preselect from this cue. Conflicting or ambiguous funding stays unresolved. Add bounded `الأكل` and `للأكل` category hints.
- Standalone verification passed 46/46 original cases, 63/63 review parser cases, 13/13 account cases, and 19/19 incident replays. The analysis and conditional ML plan live in `docs/superpowers/plans/2026-12-03-voice-pipeline-reliability.md`.
- Remaining device work is a three-run offline RMX2061 microphone replay using disposable data. Research contextual slot tagging if repeatable failures remain in transcripts that contain the required facts.

Started from local and remote `development` at `1e2f431450def4d3dbd1f6d31bd7f8f5a953d76f`. Work is on `feature/offline-arabic-voice-entry`. The pre-existing untracked iOS and macOS directories are outside the change.

## Completed milestones

- `e5daad4` bundles the 32,349,411-byte official Moonshine Tiny Streaming Arabic model, SDK 0.1.6, microphone bridge, and verified app-private provisioning. Android API 26 is required.
- `cdd94dc` adds exact Egyptian Arabic parsing, account/category suggestions, and a standalone evaluator. 46/46 development fixtures passed.
- `7f23f6e` adds localized voice review, explicit sequential confirmation, recoverable local save markers, and revision-aware account sync.
- Strict `flutter analyze --no-pub` passed. Targeted Dart formatting, staged checks and all eight on-disk asset hashes passed. The first app APK and the isolated diagnostics APK built successfully. The diagnostic APK contains only the two specified ABIs.
- Moonshine 0.1.6 on Linux transcribed all 32 licensed FLEURS `ar_eg` clips. Normalized WER/CER were 15.41% / 5.73%. These are read-speech results. No physical-device or financial-audio inference is implied.

## Final verification and pending device work

- The refreshed application APK built successfully at `build/app/outputs/flutter-apk/budgetwise-voice-debug.apk`. All eight model hashes match the packaged manifest, and ARM64 and x86-64 contain both Flutter and Moonshine native runtimes.
- The diagnostic APK built successfully at `build/app/outputs/flutter-apk/budgetwise-voice-benchmark.apk`. Realme RMX2061 reported API 30 and disconnected. The Pixel 10 profile crashed twice. A fresh API 36 x86-64 emulator booted, then QEMU crashed during package installation. The API 34 directory contains only installer metadata.
- A real Arabic recording produced an Arabic transcript with the pinned model in a Linux network namespace containing only loopback. The standalone timing run recorded 1,253 ms initialization and 466 ms inference for that clip.
- The outstanding checks are live Android recording, offline app startup and review, persistence and balance/category behavior after relaunch, and physical-device memory, speed and accuracy. Use the diagnostic package with a connected disposable test session. See the detailed checklist in `OFFLINE_VOICE.md`.
- The independent source reviews are complete. CodeRabbit is excluded by the no-external-upload restriction. Flutter application tests remain disabled.

Heavy operations use `/tmp/budgetwise-voice-io.lock`. Licensed recordings and machine-readable reports are in `/mnt/ALL/datasets/runs/budgetwise-voice-fleurs/`. There was no DVC restoration or upload. See `OFFLINE_VOICE.md` for the model manifest, commands and reviewer checklist.

## Diagnostic logging follow-up

- Started from `193ed7e` on the existing feature branch. Added opt-in Dart and native Android diagnostics, shared recording/operation IDs, one-second audio quality summaries, model and inference timing, parser/resolver tracing, local acknowledgement and recovery checkpoints, and referenced benchmark scoring.
- Default diagnostics are off. The instrumented APK explicitly enables the redacted development configuration. Both sensitive categories require independent opt-ins and remain gated by debug build mode.
- See the logging commands, capture examples, and runtime limitations in `OFFLINE_VOICE.md`. Android microphone, Logcat, and physical-device persistence remain to be observed on a connected disposable target.
- Strict analyzer and formatting passed. Six standalone diagnostic configurations preserved all 46 parser cases. The opt-in scopes, synthetic credential redaction, and zero-event profile and product configurations were checked. ADB listed no Android target.
- Final redacted APK built for ARM64 and x86-64 at `build/app/outputs/flutter-apk/budgetwise-voice-diagnostics.apk`. The embedded model hashes match the original manifest.

## Independent review remediation

- Branch `feature/offline-arabic-voice-entry` started at `fb1b72c`. Changes
  are in `4c6e5da`. This documentation commit records the final evidence.
  Inspect exact changed paths with `git diff --name-only fb1b72c..4c6e5da`.
- The local transaction journal, account receipts, owner-scoped recovery
  snapshots, remote sync guards, savings contribution coordination, and Home
  recovery notice were updated. Voice account and transaction writes remain
  independent remotely. A legacy receipt with insufficient evidence remains
  held for manual reconciliation.
- The voice bridge now accepts operational session IDs in every build mode.
  Full diagnostics add explicit exact text, withholding and chunking. Native
  failures return stable codes and structured safe context.
- Targeted formatting and `flutter analyze --no-pub` passed. The original
  evaluator passed 46/46, the reviewer evaluator passed 36/36, and the standalone
  account matcher passed 13/13. The original 32 reviewer cases passed 15/32
  before the parser edit. The report contains all case outcomes.
- Disposable HydratedStorage close/reopen checks and synthetic privacy gating
  passed. The app checkpoint, permission, capture and live Firestore scenarios
  are pending a disposable Android target. ADB listed no device and there was
  no active BudgetWise Dart VM. CodeRabbit was excluded under the
  no-external-upload restriction.
- No dependency, runtime version, or model changes. See `OFFLINE_VOICE.md`
  for both debug build configurations, the Realme 6 Pro verification commands,
  and the finding matrix.
- Full and redacted APKs built in `build/app/outputs/flutter-apk/` as
  `budgetwise-voice-remediation-full.apk` and
  `budgetwise-voice-remediation-redacted.apk`. Each passed all eight embedded
  hash checks and the ARM64 and x86-64 package inspection. APK hashes are in
  the verification report.

## Realme startup follow-up

- Reproduced a native startup crash on RMX2061 in Android 11 dark mode.
  The APK already on the phone matched the current debug APK. The AndroidX
  splash view could not resolve `splashScreenIconSize` because the dark
  launch style replaced the shared splash theme.
- Removed the dark launch override so Android selects the existing launch
  theme by API level. The dark post-launch theme remains available.
- The redacted ARM64 build passed Flutter analysis and packaged-resource
  inspection. `adb install -r` updated BudgetWise in place and Android
  reported the same app data directory inode. A dark-mode cold launch
  reached `MainActivity` and logged `BW.Voice startup.ready` and
  `bridge.ready` on the Realme. An Android permission prompt was visible.
  Voice recording and persistence were outside this launch check.
- Verified APK under `build/app/outputs/flutter-apk/`:
  `budgetwise-voice-realme-launch-fixed.apk`.

## Home recording preference

- Restored the saved input-mode switch under Preferences. It swaps the
  floating action and the recent-transactions shortcut between voice and manual
  entry. The main recording action expands into an overlay and reverses on close.
- The waveform uses real microphone level samples and fills the bottom third
  of the overlay. Both button assignments were exercised on the Android emulator
  without starting capture or saving any transactions. Strict Flutter analysis passed.

## Automatic recording and expanded review

- The main overlay starts recording after its opening animation. It shows the
  timer, recording indicator, waveform, and icon controls. Stop expands the
  panel and shows a shimmer until both transcription and expansion finish.
- Transcript and transaction drafts use BudgetWise cards and income/expense
  colors. The existing validation and explicit confirmation remain in use.
- Strict Flutter analysis passed. A muted emulator capture verified automatic
  recording and the transition to expanded review. No transaction was saved.
