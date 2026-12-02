# Offline voice implementation progress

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
