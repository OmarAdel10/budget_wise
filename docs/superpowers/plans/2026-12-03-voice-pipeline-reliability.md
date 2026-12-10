# BudgetWise voice pipeline reliability

**Review date** 3 December 2026  
**Scope** Android capture, Moonshine output, Egyptian Arabic transaction parsing, account and category suggestions, and the validation handoff.  
**Status** Analysis and implementation proposal for review.

## Diagnosis

The original parser reproduced two independent failures. It recognized `صرفت` as a completed expense but found **zero amount candidates** for `متين`. A period before `كاش` put the payment method in a second clause, which the parser rejected for having no transaction cue. The account resolver received only the first clause and could fall back to a default account. The repaired pipeline recognizes both spans in the exact transcript replay. Pending device checks are listed in the implementation results.

The category is selected as `food` in the screenshots. The other reported category failures are plausible with small changes in the recognized wording or available categories. The evidence confirms an exact-token sensitivity. It does not identify what happened on the other recordings.

**First decision for review** Keep the existing offline recognizer and fix the two reproduced input-handling errors first. Measure how often the resulting parser and resolvers fill the right fields on repeated phone recordings before considering a model or inference change.

## Evidence and limits

| Evidence | What it establishes |
|---|---|
| Two Realme screenshots | Both show one expense draft, an empty amount, account `Main · EGP`, category `food`, and a warning about unmatched speech. The visible transcript reads `صرفت متين جنيه اكل.` followed by `كاش.`. Both screenshots show the same visible result. |
| Attached 98-line debug log | The APK built and Flutter connected on RMX2061. There are startup warnings, viewport and touch messages, and a skipped-frame message. There are no `BW.Audio`, `BW.STT`, `BW.Parser`, or `BW.Resolver` events for the three reports. |
| Isolated Dart replay | The visible text produces an expense with no amount or parsed currency and a global `unsupported` warning. The verbose trace reports `amount.candidates count=0` for clause 1 and `clause.rejected reason=no_transaction_cue` for clause 2. |
| Existing evaluators at the current branch | The original suite passed 46/46 parser cases. The remediation suite passed 36/36 parser cases and 13/13 account-matching cases. The incident replay still exposes a coverage gap. |

No audio or per-attempt transcripts were supplied. The screenshot supports analysis of the displayed text and one resulting draft. It cannot establish whether all three takes produced identical text, which resolver strategy selected the actual account, which accounts or categories were eligible on every take, or how long recording, native inference, and parsing took.

## Where each failure occurred before the fix

### Capture and recognition

The Android bridge records bounded 16 kHz mono PCM and passes the captured samples to the pinned Moonshine runtime on an inference worker after Stop. It uses batch `transcribeWithoutStreaming`, forwards trimmed text to Dart, and can expose the exact recognizer string only in an explicitly configured debug session. The waveform level polling is used to draw the recorder display. The parser receives text from inference, so changes to waveform sampling do not change how the amount is interpreted. [Android capture and inference](../../../android/app/src/main/kotlin/com/example/budget_wise/VoiceInputChannel.kt#L296) · [Dart capture and transcript handoff](../../../lib/sst/view/screens/voice_transaction_sheet.dart#L421)

The visible text is understandable as “I spent 200 Egyptian pounds on food, in cash.” The relevant variation is spelling and inserted punctuation. The attached log gives no evidence of clipped speech, microphone failure, excessive silence, or an inference slowdown in these particular attempts. The startup frame warning alone cannot assign latency to the recognizer or parser.

### Amount and clause segmentation

- `ميتين` is in the number dictionary as 200. `متين` is absent and remains unchanged by the current text normalizer. The amount scanner skips tokens it does not recognize. `جنيه` identifies EGP only after an amount candidate is found, so the replay returns both amount and parsed currency empty. The currency shown in the screenshot is the account’s currency fallback. [Number dictionary](../../../lib/sst/data/parser/voice_amount.dart#L95) · [Amount candidate scan](../../../lib/sst/data/parser/voice_parser.dart#L828) · [Currency handoff](../../../lib/sst/view/screens/voice_transaction_sheet.dart#L1356)
- The period is a hard clause boundary. A newline alone need not create a new clause. The standalone `كاش.` has no expense or income cue, so the parser sets a global unmatched-speech warning and leaves the funding information outside the draft. [Clause loop](../../../lib/sst/data/parser/voice_parser.dart#L190) · [Boundary rules](../../../lib/sst/data/parser/voice_parser.dart#L693)
- Adding `متين` globally would introduce a new financial risk. In `اشتريت كرسي متين`, the same token can describe a sturdy chair. The replay currently leaves that amount empty. The supported fix should rely on financial context such as an immediately following currency. [Candidate scan and existing context-sensitive number handling](../../../lib/sst/data/parser/voice_parser.dart#L828)

### Account and category resolution

**Account.** The resolver consumes the draft’s source span. It can resolve an exact account name, a wallet provider, or a type cue such as `كاش`. With no explicit cue, it can use a currency-compatible default or a unique eligible account. An unresolved explicit account or multiple matches can legitimately leave the selector empty. The reproduced period removes the cue before resolution, so a default becomes possible. The screenshots do not establish whether the actual account was selected using that strategy or whether any other account was eligible. [Draft account handoff](../../../lib/sst/data/service/voice_draft_resolution.dart#L71) · [Account matching and fallback](../../../lib/sst/data/service/voice_account_match.dart#L118)

**Category.** The resolver matches normalized category titles or a small list of exact words in the parsed description. For the `food` alias, `اكل` matches, while `الأكل` and `للأكل` do not satisfy the current exact whole-word cue. That explains a reproducible route to an unfilled category if one take used a different article or prefix. It does not establish which take did. Multiple compatible categories can also yield an intentional unresolved result. [Category matcher](../../../lib/sst/data/service/voice_draft_resolution.dart#L137)

**Candidate timing.** Suggestions are assigned once when the draft is created from the current account and category Bloc snapshots. The review watches those Blocs for available options, but a previously empty suggestion is not rerun when options change. This is a secondary hypothesis for missing selections. Verify it with eligible counts and readiness during the next reproduction before changing refresh behavior. The empty editable Description field in the screenshot is also separate from the parser’s description used for category cues. The editable controller starts blank. [Draft initialization](../../../lib/sst/view/screens/voice_transaction_sheet.dart#L45) · [Suggestion creation](../../../lib/sst/view/screens/voice_transaction_sheet.dart#L569) · [Review watching](../../../lib/sst/view/screens/voice_transaction_sheet.dart#L1125)

### Differential replay

Account results below use a **synthetic** EGP inventory with a default card and one nondefault cash account. The category column reports whether the current `food` cue predicate matches the draft description. It does not exercise the account or category Blocs on the phone.

| Transcript variation | Amount | Account strategy | Category cue | Global warning |
|---|---:|---|---|---|
| `صرفت متين جنيه اكل. كاش.` | Empty | Default account | Matches | Unsupported second clause |
| `صرفت ميتين جنيه اكل. كاش.` | 200 EGP | Default account | Matches | Unsupported second clause |
| `صرفت متين جنيه اكل كاش` | Empty | Cash type | Matches | None |
| `صرفت ميتين جنيه اكل كاش` | 200 EGP | Cash type | Matches | None |
| `صرفت ٢٠٠ جنيه اكل كاش` | 200 EGP | Cash type | Matches | None |
| `صرفت ميتين جنيه اكل، كاش` | 200 EGP | Cash type | Matches | None |
| `صرفت ميتين جنيه الأكل كاش` | 200 EGP | Cash type | Misses | None |
| `صرفت ميتين جنيه للأكل كاش` | 200 EGP | Cash type | Misses | None |

The supported amount spelling and the punctuation change independently affect the output. The replay also preserved two safety outcomes. A sentence beginning `لو صرفت…` yielded no completed draft. An explicit `من حساب مجهول` yielded an unresolved account rather than the default.

<details>
<summary>Run the minimal transcript replay</summary>

Run this from the repository root. It creates a disposable Dart script and does
not run Flutter application tests or access device data.

```bash
incident_replay=$(mktemp /tmp/budgetwise-voice-replay.XXXXXX.dart)
cat > "$incident_replay" <<'DART'
import 'dart:io';
import 'package:budget_wise/sst/data/parser/voice_parser.dart';
import 'package:budget_wise/sst/data/parser/voice_amount.dart';

void main() {
  for (final text in [
    'صرفت متين جنيه اكل. كاش.',
    'صرفت ميتين جنيه اكل. كاش.',
    'صرفت متين جنيه اكل كاش',
    'صرفت ميتين جنيه اكل كاش',
  ]) {
    final result = parseVoiceTransactions(text, now: DateTime(2026, 12, 3));
    stdout.writeln(text);
    for (final draft in result.drafts) {
      final value = draft.amount;
      stdout.writeln([
        value == null ? null : formatVoiceAmount(value),
        draft.currency,
        draft.source,
        draft.description,
      ]);
    }
    stdout.writeln(result.warnings.map((warning) => warning.name).toList());
  }
}
DART
dart --packages="$PWD/.dart_tool/package_config.json" "$incident_replay"
rm -- "$incident_replay"
```

The first two rows should expose the detached funding clause. Changing the number
spelling should restore the amount independently of joining the funding cue.

</details>

## Proposed implementation

| Priority | Change | Implementation scope | Acceptance evidence |
|---|---|---|---|
| P0 | Add incident fixtures | Extend the existing standalone evaluator alongside the original and reviewer sets. Record expected output for the screenshot case before edits. Keep amount, funding, and category assertions distinct. | The exact input initially reproduces both defects. Both original evaluators still pass. No Flutter test suite is introduced. |
| P0 | Recognize the spoken 200 variant safely | Add a narrow amount-position rule in `voice_parser.dart` using `voice_amount.dart`. Recognize `متين` as 200 in a supported, unambiguous monetary phrase such as `متين جنيه`, with prefixed forms added only when covered. Preserve the original transcript, source offsets, and exact decimal representation. | The incident yields 200 EGP. A sturdy-chair phrase, standalone adjectives, dates, corrections, and signed or ambiguous amounts remain safe. |
| P0 | Carry a detached funding cue to its transaction | Preserve punctuation and clause offsets. Before rejecting an adjacent, short funding-only fragment such as `كاش.`, associate it with the preceding eligible draft when there is exactly one owner clause and no competing funding cue, new action, question, internal movement, negation, or hypothetical scope. Pass funding evidence separately to the resolver and keep it outside amount scans and category text. | The incident produces one completed expense with a cash hint and no spurious unmatched-speech warning. A second completed action stays separate. Conflicting, unknown, or ambiguous funding leaves the account for review. |
| P1 | Make field resolution predictable | Keep exact account and provider identities ahead of type aliases. Use eligible owned accounts and retain visible currency conflicts. Extend category aliases with bounded Egyptian article and preposition variants in a small matching helper. Keep exact names, transaction type, and system-category exclusions. Record selected, ambiguous, unresolved, and catalogue-unavailable reasons per field. | A unique suitable cash account and unique compatible food category preselect. Zero or multiple candidates leave the field empty. Explicit unknown funding never becomes a default. A currency mismatch never auto-converts. |
| P1 | Instrument repeatability and candidate readiness | Reuse existing traces. Record candidate counts and source-of-match per field, plus separate capture, warmup, inference, parsing, and resolution durations. Capture three repeated test utterances on the Realme. Add one resolver refresh for untouched unresolved fields only if catalogue loading is reproduced. | Three sessions can be replayed independently from their text and disposable candidate inventories. Identical inputs and candidates produce identical suggestions. Manual edits survive catalogue refresh. |
| P2 | Compare recognition options only if necessary | If failures persist after fixing supported text variants, compare the phone’s actual recognizer strings with annotated utterances. Measure amount, currency, and funding error rates and stop-to-review latency alongside native inference time. | Evidence identifies unresolved recognition failures before any proposed runtime, checkpoint, or inference-mode change. |

### Verification and safety gates

1. Run `dart tool/voice_parser_evaluation.dart` and `dart tool/voice_reviewer_evaluation.dart`. Add deterministic regression cases for `متين جنيه`, digits, `الأكل` and `للأكل`, punctuation-separated `كاش`, conflicting providers, missing and duplicate cash accounts, currency mismatch, and multiple transactions. Include `اشتريت كرسي متين`, negation, hypothetical speech, questions, transfers, and noisy identifier-shaped numbers.
2. Record expected **intent, numeric amount, currency, funding hint, selected account, category, and reason for any unresolved field** before each new case. A correct unresolved result counts as success when the evidence is ambiguous. Wrong prefill is a stronger failure than leaving a field empty.
3. On the Realme, use a disposable account inventory and one known compatible expense category. Repeat the exact utterance at least three times, once with a pause before `كاش`, then try a prefixed food variant, a second transaction, and an explicitly unknown account. Compare the exact transcripts and the resulting fields per attempt.
4. Run strict Flutter analysis and verify explicit confirmation still rejects missing or invalid amounts, unresolved currency/account/category issues, and a changed owner. Preserve the existing offline write and balance behavior. Keep confirmed saves separate from the transcription and parsing comparison.

### Device trace to collect

Use the existing debug diagnostic flags and the setup documented in the repository. For a first pass, enable `BW_VOICE_DIAGNOSTICS`, `BW_VOICE_PARSER`, and `BW_VOICE_PERFORMANCE`. For the three disposable replay phrases, enable `BW_VOICE_TRANSCRIPTS` and `BW_VOICE_RAW_TRANSCRIPTS` only if exact spelling and punctuation are needed and the test data is safe to log. Keep financial payload logging disabled unless specifically needed. Pair sessions using the recorded session identifier.

```bash
adb -s DEVICE_SERIAL logcat -v threadtime \
  -s BW.Audio:V BW.Model:V BW.STT:V BW.Parser:V BW.Resolver:V BW.Draft:V
```

Collect capture duration and read-error counts, model warmup, native inference time, exact transcript chunks or a manually copied disposable transcript, clause and amount events, and account/category outcomes. Use separate timings for native inference, Dart parsing, and total stop-to-review. Share only sanitized evidence and screenshots with disposable data. [Existing diagnostic build flags and privacy conditions](../../../OFFLINE_VOICE.md#diagnostic-apks)

## Implementation decisions

- Accept a spelling variant only when the monetary context makes its interpretation clear.
- Join only demonstrably related funding-only fragments. Expose ambiguity for manual review whenever two interpretations remain plausible.
- Keep deterministic, local behavior and explicit confirmation as the baseline. Use the Realme replay to decide whether catalogue timing or native recognition needs a separate change.

## Conditional machine-learning experiment

Replay the corrected parser on the incident and representative offline recordings first. Research a classifier if recurring failures remain in transcripts that still contain the correct information. Track recognition failures separately by comparing each exact STT transcript with the spoken phrase. Leave a missing amount blank for review when the STT output provides no evidence for it.

Use contextual sequence tagging (slot filling) over the transcript. Label spans for amount, currency, funding, and spending purpose. Context can distinguish a monetary `متين جنيه` from the adjective in `كرسي متين`. Preserve offsets and measure how often the tagger attaches a funding cue to the right transaction in multi-transaction speech.

1. Train a small offline sequence tagger with character features, adjacent words, punctuation, and currency cues on labeled Egyptian Arabic examples and consented, sanitized STT output. A generic downloaded tagger lacks BudgetWise's domain labels. Compare a pretrained Arabic encoder such as MARBERT only if the lightweight baseline warrants it.
2. Compare against the repaired parser on held-out phrases with separate speakers and templates where possible. Include wrong or missing amounts, negation, corrections, unknown accounts, ambiguous categories, and multiple transactions. Measure exact amount and currency, wrong prefill, unresolved fields, full-draft accuracy, and Realme stop-to-review latency, memory, and APK size.
3. If the tagger improves field accuracy without unsafe guesses, evaluate it as a source of candidate spans. Keep exact numeric parsing, account and category eligibility checks, and user confirmation in the existing pipeline. Evaluate confidence and abstention on held-out recordings.

[Spoken intent and slot filling](https://aclanthology.org/D19-1214/) · [ARBERT and MARBERT](https://aclanthology.org/2021.acl-long.551/)

## Implementation results

The parser and resolver changes are in local commit `b79b147`. Flutter analysis passed and the updated app hot reloaded on the Android emulator.

| Input or condition | Result after the change |
|---|---|
| `صرفت متين جنيه اكل.\nكاش.` | One 200 EGP expense. The detached cash cue selects the sole eligible EGP cash account even when a card is the default. The only eligible Food category is suggested. This replay uses a disposable catalogue. |
| `دفعت ألف ومتين جنيه. كاش.` and `دفعت متين وخمسين جنيه. كاش.` | One 1,200 EGP expense and one 250 EGP expense, respectively. The parser preserves conjunctions and original amount spans. |
| `اشتريت كرسي متين`, bare `ألف ومتين`, and signed expressions | The adjective leaves the amount empty. The unresolved joined form and signed forms require amount review. |
| `الأكل` and `للأكل` | Bounded food aliases apply on whole words. Exact compatible category titles take priority. Multiple matches leave the category empty. |
| A detached cash cue after one completed, unambiguous amount | The cue remains separate from the draft source and description. The parser consumes it only after a period, when it stands alone and ends with a period or the end of the transcript. |
| Conflicting funding, explicit unknown account, multiple eligible cash accounts, or only cash in the wrong currency | The resolver leaves the account unset. This includes `بالفيزا. كاش.` and a correction after the detached cue such as `كاش. لا بالفيزا.`. A unique named cash account can still be selected when it is currency-compatible and the funding cues agree. |
| Multi-amount owner, questions, negation, hypothetical speech, and transfers | The detached cue is not attached to ambiguous owners. The existing unsupported speech and account-movement safeguards apply. |

The standalone baseline evaluator passed 46/46 cases. The expanded review evaluator passed 63/63 parser cases, 13/13 account cases, and 19/19 transcript-to-suggestion replays. The first regression run before the parser changes failed five of the incident-related cases and reproduced the blank amount and unsupported cash warning.

Both account and category resolution use the existing eligibility and diagnostic flow. The new parser event reports the attachment and source offsets without logging the cue's text. No catalogue refresh was added because the supplied run did not establish a readiness failure. Recording, the STT runtime, and transaction persistence were outside the change.

The Realme appeared in ADB, but a fresh microphone replay remains pending. Repeat the screenshot phrase three times with a pause before `كاش` and compare the exact transcript, draft amount, account, and category. On the same device, try `دفعت ألف ومتين جنيه كاش` and a catalogue with two eligible cash accounts. If the text contains the information and parsing still fails repeatedly, use those examples to start the slot-tagging experiment. If information is missing or substituted in the STT transcript, measure that recognition failure separately.
