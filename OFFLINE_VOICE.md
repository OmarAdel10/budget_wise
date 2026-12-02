# BudgetWise offline voice transactions

**Reviewer verdict: PARTIALLY COMPLETE.** The complete source implementation and final debug APK are available. Linux offline inference and the text parser were verified. Android end-to-end runtime acceptance is pending because the physical device disconnected and emulator processes crashed before the diagnostic package could run.

The microphone beside **Add transaction** opens Egyptian Arabic voice entry on Android. Tap to start, speak for 0.5–30 seconds, and tap stop. Review the transcript and each detected expense or income, edit the financial fields, and confirm. The original add button still opens the manual form. The existing input-mode setting does not govern the separate microphone action.

## Model and runtime

BudgetWise bundles Moonshine Tiny Streaming Arabic, the official `quantized_26_08_24` ORT export, 32,349,411 bytes. The corresponding dated Transformers model card identifies checkpoint `ar12k_tiny_stageC_best.safetensors`. [Model card](https://huggingface.co/moonshine-ai/moonshine-streaming-tiny-ar/tree/2d3a986306561346ef0bf0018d23238944faf087) The respective export bytes and topology are pinned by the [SDK catalog](https://github.com/moonshine-ai/moonshine/blob/v0.1.6/core/moonshine-model-catalog.cpp) and the checked-in SHA-256 manifest. The Transformers mirror is a different file representation. The legacy non-streaming Arabic model was excluded because the supported official streaming package was available. Its licensing is separate. [Moonshine license](https://github.com/moonshine-ai/moonshine/blob/v0.1.6/LICENSE)

Runtime is `ai.moonshine:moonshine-voice:0.1.6`. The AAR declares Android API 26 and ships arm64-v8a, armeabi-v7a, and x86_64 JNI libraries. The standard debug verification command requests arm64-v8a and x86_64 for the Realme and emulator. The shipping app minimum is now API 26. The ORT export uses the publisher’s quantization, which includes quantized weights and does not imply that all tensors or operators are INT8. [Moonshine quantization](https://github.com/moonshine-ai/moonshine/blob/v0.1.6/docs/models/quantization.md)

The checked-in `android/app/src/main/assets/moonshine-ar-v1/` directory contains the runtime files, [SHA-256 manifest](android/app/src/main/assets/moonshine-ar-v1/SHA256SUMS), and [MIT attribution](android/app/src/main/assets/moonshine-ar-v1/LICENSE).

| File | Bytes |
|---|---:|
| `adapter.ort` | 1,318,472 |
| `cross_kv.ort` | 1,288,120 |
| `decoder_kv.ort` | 19,717,336 |
| `encoder.ort` | 7,772,792 |
| `frontend.model.ort` | 23,176 |
| `frontend.weights.ort` | 2,093,280 |
| `streaming_config.json` | 509 |
| `tokenizer.bin` | 135,726 |

Verify after checkout:

```sh
cd android/app/src/main/assets/moonshine-ar-v1
sha256sum -c SHA256SUMS
# If a Git LFS-free checkout has a missing model file, refill it from:
# https://download.moonshine.ai/model/tiny-streaming-ar/quantized_26_08_24/<file>
# Verify SHA256SUMS before building.
```

Android captures 16 kHz mono signed PCM16 into a bounded memory buffer. A separate serialized worker verifies the assets, stages any necessary extraction in no-backup private storage, loads a single recognizer, and normalizes samples to floats. The engine uses the streaming architecture with the SDK's **batch invocation** after stop. The UI shows the final transcript after stop. Cancellation stops capture, clears its buffers, and suppresses pending native transcript delivery. An inference call already in progress finishes on its worker. Android stops capture on pause or screen-off. Model files and transient PCM are never submitted to an inference service.

## Parser and review

The Dart parser preserves the original transcript and draft spans. It normalizes Arabic variants and three digit sets, reads decimal and spoken amounts as coefficient plus scale, distinguishes pounds/piastres and scale-dependent fractions, associates separate clauses, and leaves missing and uncertain values for review. It rejects supported patterns for questions, future plans, negation and internal transfers. It recognizes common Egyptian relative dates and unambiguous explicit dates. Category/account suggestions use current account and category data. A sole eligible account or an explicit eligible default can be suggested. The user selects unresolved values, and mismatched currencies require an explicit correction. Descriptions are typed by the user, so speech text is never copied into synced financial fields.

The parser covers a bounded set of common forms. Unfamiliar negative and speculative constructions, ASR numeric substitutions, multiple pronouns or shared context and less common currencies can require edits. Review is mandatory. The parser does not train or adapt on personal data.

## Local confirmation

A confirmed draft dispatches BudgetWise’s existing create event. The Bloc rechecks identity, account, currency, category and type. It uses the existing balance, category totals, budget warning and normal sync paths. A stable ID prevents duplicate creation. The transaction snapshot stores the confirmed pending payload outside the visible list. The account snapshot records the applied ID with the updated balance before the transaction is published. A retry or startup recovery can finish these writes without reapplying the delta. The review shows success after both local writes acknowledge. Confirmation proceeds sequentially so a failed item leaves later items unsaved. The two snapshots can be temporarily out of step during recovery, and Firestore sync remains separate.

Voice entry requires a valid app session and available local accounts/categories. A new or signed-out installation can still have Firebase/onboarding limitations. The voice feature does not change those flows.

## Reproducing verification

```sh
flutter pub get
flutter gen-l10n
flutter analyze
dart tool/voice_parser_evaluation.dart
flutter build apk --debug --target-platform android-arm64,android-x64 --no-pub
unzip -l build/app/outputs/flutter-apk/app-debug.apk | grep -E 'moonshine-ar-v1/|libmoonshine'
```

The parser evaluator uses authored development fixtures plus edge cases. Treat its scores as regression results, independent of speech accuracy. Project policy disables the Flutter test suite.

## Device benchmark

The debug target uses `com.example.budget_wise.voice_benchmark` with separate storage and without the production Firebase configuration. It uses the same production native provisioning, PCM conversion and transcribe method. Android benchmark inputs are private app files. Use eligible licensed recordings only and keep raw audio and output outside Git.

```sh
BUDGETWISE_VOICE_BENCHMARK=1 flutter build apk --debug --target tool/voice_benchmark.dart --target-platform android-arm64,android-x64 --no-pub
adb install build/app/outputs/flutter-apk/app-debug.apk
adb shell run-as com.example.budget_wise.voice_benchmark mkdir -p files
# Use an input directory with manifest.json and raw mono 16 kHz signed PCM16 little-endian files.
# manifest.json is an array of {"id":"sample-01","file":"sample-01.pcm","reference":"Arabic reference"}.
tar -C /path/to/benchmark -cf - voice-input | adb shell -T run-as com.example.budget_wise.voice_benchmark tar -xf - -C files
adb shell am start -n com.example.budget_wise.voice_benchmark/com.example.budget_wise.MainActivity
adb exec-out run-as com.example.budget_wise.voice_benchmark cat files/voice-benchmark.json > /path/to/benchmark/results.json
python3 tool/voice_benchmark_summary.py /path/to/benchmark/results.json
```

The runner records each raw/normalized transcript and reference, audio duration, device ABI/API, initialization and inference timings, bridge wall time, errors, and edit operations. Corpus WER/CER use total substitutions, insertions and deletions divided by total reference units. Characters are Unicode code points with whitespace removed. Normalization folds Arabic letter variants and digits, strips diacritics and normalizes whitespace. Digit forms and decimal separators are normalized. Number values and currency tokens are retained. Use an Egyptian colloquial corpus for dialect accuracy and aligned financial speech for end-to-end accuracy. FLEURS `ar_eg` is read text and provides a separate engineering signal. [FLEURS, CC BY 4.0](https://huggingface.co/datasets/google/fleurs)

For a physical integration check in a disposable session, try microphone denial and settings recovery, cancel while recording and during processing, background/lock while recording, then make several recordings in Arabic. Review two expense drafts and one income, edit amounts and categories, remove a draft, disable connectivity on a dedicated test device, and verify the confirmed list, account balance, category totals and budget display after relaunch. Verify the manual add path and Arabic RTL. Keep real accounts and financial data out of that check.

## Verification record

| Check | Result |
|---|---|
| `git ls-remote origin refs/heads/development` | Exit 0. Matched local and remote-tracking `1e2f431450def4d3dbd1f6d31bd7f8f5a953d76f`. |
| Initial `flutter analyze --no-pub` | Exit 1. Existing generated configuration referenced Windows package paths and produced 12,362 dependency-related diagnostics. |
| `flutter pub get` and `flutter gen-l10n` | Exit 0. Restored the Linux package configuration and generated both locales. |
| Final strict `flutter analyze --no-pub` | Exit 0. No issues found. Earlier integration analysis caught import and style diagnostics that were fixed. |
| `dart format --output=none --set-exit-if-changed` on changed Dart sources | Exit 0. Zero changes. |
| `dart tool/voice_parser_evaluation.dart` | Exit 0. 46/46 authored fixtures matched their expected amounts, types, counts, dates or warnings. |
| `sha256sum -c SHA256SUMS` from the model directory | Exit 0. Eight of eight model files matched. |
| First `flutter build apk --debug --target-platform android-arm64,android-x64 --no-pub` | Exit 1. The official SDK requires API 26 and the prior app minimum was 24. |
| Subsequent `flutter build apk --debug --target-platform android-arm64,android-x64 --no-pub` | Exit 0. The diagnostic pass inspected the APK and found all eight model files and both requested JNI architectures. This candidate predates the final Dart recovery edits. |
| Source review | Two independent read-only passes. Changes include durable save markers, hidden prepared records, revision-aware account sync, cancellation, guest ownership, and parser currency/sign handling. |
| CodeRabbit | Skipped per the brief’s external-upload restriction. |

Representative outputs from the standalone evaluation:

- `صرفت مية جنيه أكل وخمسين جنيه مواصلات وقبضت خمسة آلاف جنيه` yielded 100 EGP expense, 50 EGP expense, and 5,000 EGP income.
- `دفعت مية جنيه وخمسين قرش` yielded one 100.50 EGP expense.
- `دفعت مية جنيه لا قصدي ميتين` yielded one corrected 200 EGP expense.
- `دفعت 100 دولار كندي` yielded one 100 CAD expense.
- `حولت ألف من البنك للمحفظة` yielded no draft and an unsupported movement warning.

### Supplemental Linux benchmark

The release-matched Moonshine 0.1.6 Linux x86-64 wrapper read the same bundled ORT files and used the same batch API on 32 distinct FLEURS `ar_eg` test utterances from revision `70bb2e84b976b7e960aa89f1c648e09c59f894dd`. Samples covered 6.0–23.76 seconds. FLEURS uses read speech. This run does not establish performance for Egyptian colloquial financial speech.

| Metric | Linux run |
|---|---:|
| Nonempty transcripts | 32/32 |
| Raw / normalized WER | 25.59% / 15.41% |
| Raw / normalized CER | 8.22% / 5.73% |
| Normalized word substitutions / insertions / deletions | 73 / 13 / 6 |
| Initialization | 6,001 ms |
| Inference median / p95 | 368 ms / 801 ms |

The Linux results, licensed sample manifest and machine-readable summaries are under `/mnt/ALL/datasets/runs/budgetwise-voice-fleurs/`. There are no financial audio labels in this sample. Financial STT amount accuracy and end-to-end draft accuracy require separate eligible recordings.

A separate parser-only Linux timing run measured 82 µs median and 189 µs p95 over 2,300 warmed fixture evaluations.

A one-clip Linux replay ran inside a new network namespace with only loopback. The same model initialized in 1,253 ms and produced an Arabic transcript in 466 ms. See `desktop-offline-smoke.json` in the benchmark run directory.

### Final Android artifacts

- Application APK at `build/app/outputs/flutter-apk/budgetwise-voice-debug.apk`, 212,700,213 bytes. The refreshed build exited 0. Its eight embedded model hashes match the manifest, both ARM64 and x86-64 contain the Flutter and Moonshine runtimes, and the APK advertises API 26 and above.
- Isolated diagnostic APK at `build/app/outputs/flutter-apk/budgetwise-voice-benchmark.apk`. The distinct `com.example.budget_wise.voice_benchmark` package built successfully and carries ARM64 and x86-64.

### Review pointers and remaining checks

| Area | Source |
|---|---|
| Capture, cancellation, model verification | `android/app/src/main/kotlin/com/example/budget_wise/VoiceInputChannel.kt` |
| Exact amounts, parser and account/category suggestions | `lib/sst/data/parser/` and `lib/sst/data/service/voice_draft_resolution.dart` |
| Entry, review and local confirmation | `lib/home/view/screens/home_screen.dart`, `lib/sst/view/screens/voice_transaction_sheet.dart`, `lib/transaction/view_model/transaction_view_model.dart`, and `lib/accounts/view_model/account_view_model.dart` |
| Offline benchmark and parser evaluation | `tool/voice_benchmark.dart`, `tool/voice_benchmark_summary.py`, and `tool/voice_parser_evaluation.dart` |

- **Verification blocker:** Realme RMX2061 disconnected after reporting API 30. The existing Pixel 10 emulator crashed during both headless startup attempts. API 34 has only installer metadata on this host. A fresh disposable API 36 x86-64 profile reached Android boot, then QEMU crashed during `adb install`. Verify the microphone, app cold start offline, review, local save and reopened balances on a connected test device.
- **Medium:** The current licensed sample measures read speech, not the accuracy of colloquial financial commands. Retain explicit review when evaluating the feature.
- **Medium:** A cancelled in-flight native inference holds the recognizer until that call returns. The UI can retry once the worker is free.
- **Medium:** Older guest accounts previously persisted with a synthetic owner ID may need ownership verification before they can be selected for voice entry. New hydration preserves valid empty guest ownership.
- **Low:** Debug APK size reflects two architectures and debug tooling. A release footprint was outside the smoke build.

Review local branch `feature/offline-arabic-voice-entry` against `origin/development`. Commits `e5daad4`, `cdd94dc`, and `7f23f6e` cover Android recognition, parsing, and review/persistence respectively. Development evidence stays local.

## Voice diagnostic logging

Use the debug APK at `build/app/outputs/flutter-apk/budgetwise-voice-diagnostics.apk` for the upcoming Android session. It enables general diagnostics, parser tracing, and performance measurements. The optional transcript and financial fields are disabled in that APK.

| Dart define | Debug output it enables |
|---|---|
| `BW_VOICE_DIAGNOSTICS` | Main switch. Defaults to false. |
| `BW_VOICE_PARSER` | Token counts and boundaries, amount rules, cue and rejection reasons, draft association. |
| `BW_VOICE_TRANSCRIPTS` | Allowlisted raw ASR text before trimming, normalized text, and transcript-derived spans. |
| `BW_VOICE_FINANCIAL` | Bounded amounts and balance deltas, currency/date metadata, and scrubbed resolver labels. |
| `BW_VOICE_PERFORMANCE` | Monotonic stage timings and real-time factor. |

Both sensitive switches are required to include number text in transcripts or original spoken amount spans. Unrecognized free-text tokens, likely credentials, long numeric identifiers, and spoken digit sequences are redacted. Safe tokens retain their original characters. Free-text digit literals longer than three digits remain redacted. Typed amounts and balance values derived from those edits are withheld from logs. Startup recovery records checkpoints by operation ID without financial values because the original speech is unavailable. Error events carry the exception type, a curated reason, and bounded stack locations. Raw exception messages are excluded because they can contain credentials or local paths. Dart disables logging in profile and release, and Android independently checks its debug build flag. Logs stay in the local DevTools stream and Logcat ring buffer. The app creates no diagnostic log file. Benchmark JSON is an explicitly invoked local debug artifact.

Dart uses `dart:developer` logger names and forwards bounded batches to the matching Android tags. Kotlin uses `Log.println` for native audio, model and STT events. Levels are TRACE, DEBUG, INFO, WARNING, ERROR and CRITICAL. Tags are `BW.Voice`, `BW.Audio`, `BW.Model`, `BW.STT`, `BW.Parser`, `BW.Resolver`, `BW.Draft`, `BW.Persistence`, `BW.Recovery`, `BW.Benchmark` and `BW.Performance`. One recording UUID connects Flutter and Android. The operation field ties a draft to its saved transaction and to recovery after a restart. Startup recovery uses the session label `recovery` with the original operation ID.

### Enable or disable fields

Run from the BudgetWise directory. These arrays are Bash syntax.

```bash
voice_flags=(
  --dart-define=BW_VOICE_DIAGNOSTICS=true
  --dart-define=BW_VOICE_PARSER=true
  --dart-define=BW_VOICE_PERFORMANCE=true
)
sensitive_flags=(
  --dart-define=BW_VOICE_TRANSCRIPTS=true
  --dart-define=BW_VOICE_FINANCIAL=true
)

# Redacted debug run
flutter run --debug "${voice_flags[@]}"

# Opt in to every diagnostic category for a disposable session
flutter run --debug "${voice_flags[@]}" "${sensitive_flags[@]}"

# Build the redacted ARM64 and x86-64 APK
flutter build apk --debug --no-pub --target-platform android-arm64,android-x64 "${voice_flags[@]}"
```

Leave both sensitive defines out of the next invocation to disable those fields. Stop the current process and start with the new build flags. Configure the five flags on the existing standalone benchmark build command if its result files should include scrubbed transcript fields.

### View and capture Android logs

Use ADB Logcat in a separate terminal while `flutter run` is active. DevTools Logging also receives Dart events. Flutter versions that filter the terminal to Flutter engine tags may omit `BW.*` rows.

```bash
tags=(
  BW.Voice BW.Audio BW.Model BW.STT BW.Parser BW.Resolver
  BW.Draft BW.Persistence BW.Recovery BW.Benchmark BW.Performance
)
adb logcat -v threadtime -s "${tags[@]/%/:V}"                  # all voice events
adb logcat -v threadtime -s BW.Model:V BW.STT:V              # model and STT
adb logcat -v threadtime -s "${tags[@]/%/:W}"                  # warnings and higher
adb logcat -v threadtime -s "${tags[@]/%/:V}" | tee voice-session.log
grep -F '"session":"YOUR-RECORDING-UUID"' voice-session.log
grep -F '"operation":"YOUR-DRAFT-UUID"' voice-session.log
```

Start capture before recording and stop it manually after the final summary. Use `adb -s SERIAL logcat` when more than one target is connected. Keep opt-in captures local. Example event shape with illustrative IDs and timings:

```json
{"timestamp":"2026-12-02T09:00:00.123Z","severity":"INFO","component":"Voice","event":"session.started","session":"example-recording"}
{"timestamp":"2026-12-02T09:00:03.584Z","severity":"INFO","component":"STT","event":"recognition.completed","session":"example-recording","recognizer_confidence_available":false,"inference_ms":380}
{"timestamp":"2026-12-02T09:00:10.242Z","severity":"INFO","component":"Persistence","event":"local_save.acknowledged","session":"example-recording","operation":"example-draft"}
```

Capture reports one cumulative PCM summary per second. Silence uses absolute amplitude at or below 256 on the PCM16 scale. Clipping uses amplitude at or above 32767. Native failed reads report the actual `AudioRecord` return code. Batch inference exposes one application worker. The pinned Moonshine API does not expose the effective internal ORT thread count, token or word confidence, or live partial results on this path. WER and CER are available only in benchmark runs with references. Financial benchmark agreement compares deterministic parser outputs from both transcripts and does not represent labeled financial accuracy. Device memory, CPU and thermal measurements remain external to the UI path and can be sampled with `adb shell dumpsys meminfo com.example.budget_wise`, `adb shell top -b -n 1`, and `adb shell dumpsys thermalservice`.

Confirmation traces separately identify the prepared checkpoint, in-memory balance application, persisted balance, visible transaction and category refresh dispatch, persisted transaction, local acknowledgement, and remote acknowledgement where observed. A recovery marker that prevents a duplicate delta has its own event. A stage can fail after a draft was dispatched. Use the local acknowledgement event as the evidence of a completed save.


### Diagnostic verification

- Strict Flutter analysis and targeted Dart formatting passed.
- The standalone parser output matched the baseline byte for byte for all 46 cases. A separate diagnostic smoke check compared every parsed field with logging on and off. It exercised financial-only, transcript-only, all-fields, product-mode and profile-mode configuration, session correlation, and a synthetic failure. The product and profile configurations emitted zero rows with every diagnostic flag supplied.
- Synthetic card, phone, localized grouping, spoken digit, PIN and verification-code strings were redacted. Only a curated exception reason reached the diagnostic stream.
- ADB listed no Android targets during this follow-up. Native Android logging and the microphone, save and recovery paths await device observation. The app source uses the same transaction write order and existing recovery markers.
- CodeRabbit was excluded under the no-external-upload constraint. Independent source reviews covered the sensitive-field gates and Android log delivery.
- The final redacted debug APK built successfully for ARM64 and x86-64. All eight embedded model checksums passed. Compiled Kotlin bytecode calls `android.util.Log.println` for both native and forwarded records.
