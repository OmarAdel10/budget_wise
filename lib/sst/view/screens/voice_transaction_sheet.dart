import 'dart:async';
import 'dart:math' as math;

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/view/widgets/account_field.dart';
import 'package:budget_wise/accounts/view_model/account_view_model.dart';
import 'package:budget_wise/category/data/models/category_model.dart';
import 'package:budget_wise/category/view_model/category_view_model.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/sst/data/service/voice_learning_service.dart';
import 'package:budget_wise/sst/data/service/voice_noise_filter.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/widgets/custom_button.dart';
import 'package:budget_wise/shared/widgets/date_picker_field.dart';
import 'package:budget_wise/shared/widgets/type_tab_bar.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/transaction/view/widgets/amount_field.dart';
import 'package:budget_wise/transaction/view/widgets/category_field.dart';
import 'package:budget_wise/transaction/view/widgets/description_field.dart';
import 'package:budget_wise/transaction/view/widgets/notes_field.dart';
import 'package:budget_wise/transaction/view_model/transaction_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:permission_handler/permission_handler.dart';
import 'package:shimmer/shimmer.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/animation.dart';

import '../../data/diagnostics/voice_diagnostics.dart';
import '../../data/parser/voice_amount.dart';
import '../../data/parser/voice_parser.dart';
import '../../data/service/voice_draft_resolution.dart';
import '../../data/service/voice_input.dart';

enum _Phase { idle, requesting, recording, processing, review, saving }

class VoiceTransactionSheet extends StatefulWidget {
  const VoiceTransactionSheet({
    super.key,
    this.showWaveform = false,
    this.onReviewExpanded,
  });

  static const overlayTransitionDuration = Duration(milliseconds: 340);

  final bool showWaveform;
  final Future<void> Function(bool)? onReviewExpanded;

  @override
  State<VoiceTransactionSheet> createState() => _VoiceTransactionSheetState();
}

class _EditableDraft {
  _EditableDraft(this.original)
    : amount = TextEditingController(
        text: original.amount == null
            ? ''
            : formatVoiceAmount(original.amount!),
      ),
      description = TextEditingController(),
      notes = TextEditingController() {
    final type = original.income
        ? TransactionType.income
        : TransactionType.expense;
    selectedType = ValueNotifier<TransactionType>(type);
    lastType = type;
    selectedDate = ValueNotifier<DateTime>(original.date);
    selectedCurrency = ValueNotifier<String?>(original.currency);
    selectedAccountId = ValueNotifier<String?>(null);
    selectedCategoryId = ValueNotifier<String?>(null);
    accountTitle = ValueNotifier<String>('');
    accountIcon = ValueNotifier<IconData>(
      Icons.account_balance_wallet_outlined,
    );
    accountSelected = ValueNotifier<bool>(false);
    categoryTitle = ValueNotifier<String>('');
    categoryIcon = ValueNotifier<IconData>(Icons.category_outlined);
    categorySelected = ValueNotifier<bool>(false);
    descriptionFocus = FocusNode();
    categoryByType[type] = null;
  }

  final VoiceDraft original;
  final id = const Uuid().v4();
  final TextEditingController amount;
  final TextEditingController description;
  final TextEditingController notes;
  late final ValueNotifier<TransactionType> selectedType;
  late final ValueNotifier<DateTime> selectedDate;
  late final ValueNotifier<String?> selectedCurrency;
  late final ValueNotifier<String?> selectedAccountId;
  late final ValueNotifier<String?> selectedCategoryId;
  late final ValueNotifier<String> accountTitle;
  late final ValueNotifier<IconData> accountIcon;
  late final ValueNotifier<bool> accountSelected;
  late final ValueNotifier<String> categoryTitle;
  late final ValueNotifier<IconData> categoryIcon;
  late final ValueNotifier<bool> categorySelected;
  late final FocusNode descriptionFocus;
  final categoryByType = <TransactionType, String?>{};
  final loggedTextEdits = <String>{};
  late TransactionType lastType;
  bool dateReviewed = false;
  bool currencyReviewed = false;
  bool currencyTouched = false;
  bool saved = false;
  bool staged = false;
  bool isSaving = false;
  AnimationController? _saveAnimCtrl;
  Animation<double>? _saveAnim;
  TransactionModel? submitted;

  void dispose() {
    amount.dispose();
    description.dispose();
    notes.dispose();
    selectedType.dispose();
    selectedDate.dispose();
    selectedCurrency.dispose();
    selectedAccountId.dispose();
    selectedCategoryId.dispose();
    accountTitle.dispose();
    accountIcon.dispose();
    accountSelected.dispose();
    categoryTitle.dispose();
    categoryIcon.dispose();
    categorySelected.dispose();
    descriptionFocus.dispose();
    _saveAnimCtrl?.dispose();
  }
}

class _VoiceTransactionSheetState extends State<VoiceTransactionSheet>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final _drafts = <_EditableDraft>[];
  final _elapsed = Stopwatch();
  _Phase _phase = _Phase.idle;
  VoiceParseResult? _parsed;
  Timer? _levelTimer;
  Animation<double>? _openingAnimation;
  bool _autoStarted = false;
  bool _overlayCallbackScheduled = false;
  int _request = 0;
  double _level = 0;
  List<double> _waveform = const [];
  bool _polling = false;
  bool _openSettings = false;
  String? _message;
  String? _sessionUserId;
  String? _recordingSessionId;
  VoiceTrace? _trace;
  int? _phaseStartedMs;
  bool _summarySent = false;
  VoiceLogFields _recordingMetrics = {};

  void _transition(_Phase next, String trigger) {
    final previous = _phase;
    final now = _trace?.elapsedMs;
    _trace?.event(
      'Voice',
      'state.changed',
      fields: () => {
        'previous': previous.name,
        'next': next.name,
        'trigger': trigger,
        if (_phaseStartedMs != null && now != null)
          'previous_state_ms': now - _phaseStartedMs!,
      },
    );
    _phase = next;
    _phaseStartedMs = now;
  }

  void _finishSession(String outcome) {
    final trace = _trace;
    if (_summarySent || trace == null) return;
    _summarySent = true;
    trace.event(
      'Voice',
      'session.summary',
      fields: () => {
        ..._recordingMetrics,
        'outcome': outcome,
        'drafts': _drafts.length,
        'persisted': _savedCount,
        'confirmed_attempts': _drafts
            .where((draft) => draft.submitted != null)
            .length,
        'rejected_clauses': trace.rejectedClauses,
        'errors': trace.errors,
        'warnings':
            (_parsed?.warnings.length ?? 0) +
            _drafts.fold(
              0,
              (total, draft) => total + draft.original.warnings.length,
            ),
        'pending_unacknowledged': _drafts
            .where((draft) => draft.submitted != null && !draft.saved)
            .length,
        'balance_status': _savedCount == 0
            ? 'no_acknowledged_balance_write'
            : 'acknowledged_for_saved_drafts',
      },
    );
  }

  void _cancelNative(String sessionId, VoiceTrace? trace) {
    unawaited(
      VoiceInput.cancel(sessionId).catchError((Object error, StackTrace stack) {
        trace?.event(
          'Audio',
          'cancel.failed',
          level: VoiceLogLevel.error,
          error: error,
          stack: stack,
          reason: 'native_cancel_failed',
        );
      }),
    );
  }

  void _edited(_EditableDraft draft, String field, {bool text = false}) {
    if (_trace == null || text && !draft.loggedTextEdits.add(field)) return;
    _trace?.event(
      'Draft',
      'draft.edited',
      operation: draft.id,
      level: VoiceLogLevel.debug,
      fields: () => {'field': field},
    );
  }

  bool get _hasSubmitted => _drafts.any((d) => d.submitted != null);
  int get _savedCount => _drafts.where((d) => d.saved).length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VoiceLearningService().init();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.showWaveform) return;
    final isCurrent = ModalRoute.isCurrentOf(context) == true;
    final animation = ModalRoute.of(context)?.animation;
    if (!_autoStarted && !identical(animation, _openingAnimation)) {
      _openingAnimation?.removeStatusListener(_startWhenOpen);
      _openingAnimation = animation;
      animation?.addStatusListener(_startWhenOpen);
    }
    if (isCurrent) {
      _startWhenOpen(animation?.status ?? AnimationStatus.completed);
    }
  }

  void _startWhenOpen(AnimationStatus status) {
    if (status != AnimationStatus.completed ||
        _overlayCallbackScheduled ||
        (_autoStarted && (_phase != _Phase.idle || _message == null))) {
      return;
    }
    _overlayCallbackScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _overlayCallbackScheduled = false;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (_autoStarted) {
        final message = _message;
        if (_phase == _Phase.idle && message != null) {
          _dismissWithRecordingError(message, showSettings: _openSettings);
        }
        return;
      }
      _autoStarted = true;
      _openingAnimation?.removeStatusListener(_startWhenOpen);
      _openingAnimation = null;
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
        _dismissWithRecordingError(context.l10n.voiceInterrupted);
        return;
      }
      unawaited(_start());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _trace?.event(
      'Voice',
      'app.lifecycle',
      level: VoiceLogLevel.debug,
      fields: () => {'state': state.name, 'phase': _phase.name},
    );
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive) {
      return;
    }
    if (_phase == _Phase.requesting ||
        _phase == _Phase.recording ||
        _phase == _Phase.processing) {
      _cancelCapture(context.l10n.voiceInterrupted, 'app_interrupted');
    }
  }

  void _stopActiveRequest() {
    _request++;
    _levelTimer?.cancel();
    _elapsed.stop();
    final sessionId = _recordingSessionId;
    _recordingSessionId = null;
    if (sessionId != null) _cancelNative(sessionId, _trace);
  }

  void _cancelCapture(
    String message,
    String reason, {
    String outcome = 'CANCELLED',
  }) {
    _stopActiveRequest();
    _recordingMetrics['recording_ui_ms'] = VoiceDiagnostics.performance
        ? _elapsed.elapsedMilliseconds
        : null;
    setState(() {
      _transition(_Phase.idle, reason);
      _waveform = const [];
      _message = message;
    });
    _finishSession(outcome);
    if (widget.showWaveform) _dismissWithRecordingError(message);
  }

  void _dismissWithRecordingError(String message, {bool showSettings = false}) {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final messenger = ScaffoldMessenger.of(context);
    final settingsLabel = context.l10n.voiceOpenSettings;
    Navigator.of(context).pop(_savedCount);
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        action: showSettings
            ? SnackBarAction(label: settingsLabel, onPressed: openAppSettings)
            : null,
      ),
    );
  }

  @override
  void dispose() {
    _trace?.event(
      'Voice',
      'review.dismissed',
      fields: () => {'phase': _phase.name},
    );
    _finishSession(
      _savedCount > 0
          ? 'PARTIAL_SUCCESS'
          : _hasSubmitted
          ? 'RECOVERY_PENDING'
          : 'CANCELLED',
    );
    WidgetsBinding.instance.removeObserver(this);
    _openingAnimation?.removeStatusListener(_startWhenOpen);
    _stopActiveRequest();
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  Future<void> _start() async {
    if (_phase != _Phase.idle && _phase != _Phase.review) return;
    _finishSession('CANCELLED');
    final sessionId = const Uuid().v4();
    _recordingSessionId = sessionId;
    final trace = VoiceDiagnostics.session(sessionId);
    _trace = trace;
    _summarySent = false;
    _recordingMetrics = {};
    _phaseStartedMs = trace?.elapsedMs;
    trace?.event(
      'Voice',
      'session.started',
      fields: () => {'retry': _phase == _Phase.review},
    );
    final request = ++_request;
    final l10n = context.l10n;
    unawaited(widget.onReviewExpanded?.call(false));
    setState(() {
      for (final draft in _drafts) {
        draft.dispose();
      }
      _drafts.clear();
      _parsed = null;
      _waveform = const [];
      _elapsed.reset();
      _transition(_Phase.requesting, 'record_requested');
      _message = null;
      _openSettings = false;
    });
    try {
      if (trace != null) {
        try {
          final previousPermission = await Permission.microphone.status;
          trace.event(
            'Audio',
            'permission.checked',
            fields: () => {'status': previousPermission.name},
          );
        } on Object catch (error, stack) {
          trace.event(
            'Audio',
            'permission.check_failed',
            level: VoiceLogLevel.warning,
            error: error,
            stack: stack,
            reason: 'request_continues',
          );
        }
        if (!mounted || request != _request) return;
      }
      trace?.event('Audio', 'permission.requested');
      final permission = await Permission.microphone.request();
      trace?.event(
        'Audio',
        'permission.result',
        fields: () => {'status': permission.name},
      );
      if (!mounted || request != _request) return;
      if (!permission.isGranted) {
        _recordingSessionId = null;
        setState(() {
          _transition(_Phase.idle, 'permission_denied');
          _openSettings = permission.isPermanentlyDenied;
          _message = _openSettings
              ? l10n.voicePermissionSettings
              : l10n.voicePermission;
        });
        _finishSession('PERMISSION_DENIED');
        if (widget.showWaveform) {
          _dismissWithRecordingError(_message!, showSettings: _openSettings);
        }
        return;
      }
      await VoiceInput.start(sessionId);
      if (!mounted || request != _request) {
        trace?.event('Audio', 'start.result_stale');
        _cancelNative(sessionId, trace);
        return;
      }
      _elapsed
        ..reset()
        ..start();
      setState(() {
        _transition(_Phase.recording, 'recorder_started');
        _level = 0;
      });
      _levelTimer = Timer.periodic(
        const Duration(milliseconds: 120),
        (_) => _readLevel(request),
      );
    } on Object catch (error, stack) {
      final code = error is PlatformException ? error.code : 'recording';
      trace?.event(
        'Audio',
        'start.failed',
        level: VoiceLogLevel.error,
        error: error,
        stack: stack,
        reason: _platformReason(code),
      );
      if (mounted && request == _request) {
        _cancelCapture(
          _recordingError(code),
          'start_failed',
          outcome: 'RECORDING_ERROR',
        );
      }
    }
  }

  Future<void> _readLevel(int request) async {
    if (_polling || _phase != _Phase.recording) return;
    if (_elapsed.elapsed.inSeconds >= 30) {
      await _stop();
      return;
    }
    _polling = true;
    final trace = _trace;
    try {
      final level = await VoiceInput.level();
      if (mounted && request == _request && _phase == _Phase.recording) {
        setState(() {
          _level = level.clamp(0, 1);
          if (widget.showWaveform) {
            _waveform = [
              ..._waveform.skip(math.max(0, _waveform.length - 71)),
              _level,
            ];
          }
        });
      }
    } on PlatformException catch (error, stack) {
      trace?.event(
        'Audio',
        'level.failed',
        level: VoiceLogLevel.warning,
        error: error,
        stack: stack,
        reason: _platformReason(error.code),
      );
      if (mounted && request == _request && _phase == _Phase.recording) {
        _cancelCapture(
          _recordingError(error.code),
          'capture_interrupted',
          outcome: 'RECORDING_ERROR',
        );
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _stop() async {
    final sessionId = _recordingSessionId;
    if (_phase != _Phase.recording || sessionId == null) return;
    final request = _request;
    final trace = _trace;
    final stopStarted = trace?.elapsedMs;
    trace?.event('Audio', 'stop.requested');
    _levelTimer?.cancel();
    _elapsed.stop();
    setState(() => _transition(_Phase.processing, 'recording_stopped'));
    final expansion = widget.onReviewExpanded?.call(true);
    try {
      final result = await VoiceInput.stop(sessionId);
      if (!mounted || request != _request) {
        trace?.event(
          'STT',
          'result.stale',
          reason: 'session_replaced_or_closed',
        );
        return;
      }
      _recordingSessionId = null;
      final transcript = result['text'] as String? ?? '';
      final filteredTranscript = VoiceNoiseFilter().filter(transcript);
      if (filteredTranscript != transcript) {
        trace?.event(
          'STT',
          'transcript.filtered',
          fields: () => {
            'original': VoiceDiagnostics.safeSpeech(
              transcript,
              includeAmounts: VoiceDiagnostics.finances,
            ),
            'filtered': VoiceDiagnostics.safeSpeech(
              filteredTranscript,
              includeAmounts: VoiceDiagnostics.finances,
            ),
          },
        );
      }
      if (trace != null) {
        _recordingMetrics = {
          'device': result['device'],
          'api': result['api'],
          'abi': result['abi'],
          'model': 'moonshine-ar-v1',
          'runtime': 'moonshine-voice:0.1.6',
          'audio': result['audio'],
          'samples': result['samples'],
          if (VoiceDiagnostics.performance) ...{
            'model_initialization_ms': result['modelInitializationMs'],
            'inference_ms': result['recognitionMs'],
            'preprocess_ms': result['preprocessMs'],
            'stop_to_transcript_ms': trace.elapsedMs! - stopStarted!,
          },
        };
        final raw = result['rawText'] as String?;
        if (raw != null) trace.exactTranscript(raw);
        if (VoiceDiagnostics.transcripts) {
          if (raw != null) {
            trace.event(
              'STT',
              'transcript.native_redacted',
              fields: () => {
                'text': VoiceDiagnostics.safeSpeech(
                  raw,
                  includeAmounts: VoiceDiagnostics.finances,
                ),
              },
            );
          }
          trace.event(
            'STT',
            'transcript.trimmed',
            fields: () => {
              'text': VoiceDiagnostics.safeSpeech(
                transcript,
                includeAmounts: VoiceDiagnostics.finances,
              ),
            },
          );
        }
      }
      final parserStarted = trace?.elapsedMs;
      trace?.event('Voice', 'stage.parsing');
      late final VoiceParseResult parsed;
      try {
        parsed = parseVoiceTransactions(
          filteredTranscript.replaceAll('\$1', ''),
          now: DateTime.now(),
          trace: trace,
        );
      } on Object catch (error, stack) {
        trace?.event(
          'Parser',
          'parsing.failed',
          level: VoiceLogLevel.error,
          error: error,
          stack: stack,
          reason: 'transcript_parse_failed',
        );
        _cancelCapture(
          context.l10n.voiceInferenceError,
          'parsing_failed',
          outcome: 'PARSER_ERROR',
        );
        return;
      }
      final parserDuration = parserStarted == null
          ? null
          : trace!.elapsedMs! - parserStarted;
      if (expansion != null) {
        await expansion;
        if (!mounted || request != _request) return;
      }
      final resolutionStarted = trace?.elapsedMs;
      if (parserDuration != null) {
        _recordingMetrics['parser_ms'] = parserDuration;
      }
      final userId =
          context.read<TransactionBloc>().authRepository.currentUser?.uid ?? '';
      final accounts = voiceAccounts(
        context.read<AccountBloc>().state.accountsList,
        userId,
      );
      final categories = context.read<CategoryBloc>().state.categoriesList;
      setState(() {
        _sessionUserId = userId;
        _parsed = parsed;
        for (final original in parsed.drafts) {
          final draft = _EditableDraft(original);
          final account = suggestVoiceAccount(
            original,
            accounts,
            trace: trace,
            operation: draft.id,
          );
          _applyAccount(draft, account, context.l10n.selectAccount);
          if (original.currency == null && account != null) {
            draft.selectedCurrency.value = account.currency;
          }
          final category = suggestVoiceCategory(
            original,
            voiceCategories(categories, userId, draft.selectedType.value),
            trace: trace,
            operation: draft.id,
          );
          _applyCategory(draft, category.category, context.l10n.selectCategory);
          draft.categoryByType[draft.selectedType.value] =
              category.category?.id;
          draft.description.text = _residualDescription(
            original.description,
            category.matchedPhrase,
          );
          draft.notes.text = draft.description.text;
          draft.selectedType.addListener(() => _handleTypeChanged(draft));
          draft.amount.addListener(() => _edited(draft, 'amount', text: true));
          draft.description.addListener(
            () => _edited(draft, 'description', text: true),
          );
          draft.notes.addListener(() => _edited(draft, 'notes', text: true));
          _drafts.add(draft);
          trace?.event(
            'Draft',
            'draft.editable',
            operation: draft.id,
            fields: () => {
              'type': draft.selectedType.value.name,
              'has_amount': original.amount != null,
              'has_account': draft.selectedAccountId.value != null,
              'has_category': draft.selectedCategoryId.value != null,
              'warnings': original.warnings
                  .map((warning) => warning.name)
                  .toList(),
              if (VoiceDiagnostics.finances &&
                  VoiceDiagnostics.permitsSpeech(original.source)) ...{
                'amount': original.amount == null
                    ? null
                    : formatVoiceAmount(original.amount!),
                'currency': VoiceDiagnostics.safeCurrency(original.currency),
                'date': original.date.toIso8601String(),
                if (VoiceDiagnostics.transcripts)
                  'description': VoiceDiagnostics.safeSpeech(
                    original.description,
                  ),
              },
            },
          );
        }
        _transition(_Phase.review, 'drafts_prepared');
      });
      if (trace != null) {
        final complete = _drafts
            .where((draft) => _issue(draft, trace: trace) == null)
            .length;
        _recordingMetrics.addAll({
          'initial_complete_drafts': complete,
          'initial_incomplete_drafts': _drafts.length - complete,
          if (stopStarted != null)
            'stop_to_review_state_ms': trace.elapsedMs! - stopStarted,
          if (resolutionStarted != null)
            'resolution_ms': trace.elapsedMs! - resolutionStarted,
        });
        trace.event(
          'Draft',
          'review.ready',
          fields: () => {
            ..._recordingMetrics,
            'drafts': _drafts.length,
            'rejected_clauses': trace.rejectedClauses,
          },
        );
        if (parserStarted != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && request == _request && _phase == _Phase.review) {
              trace.event(
                'Performance',
                'review.frame_completed',
                fields: () => {
                  'transcript_to_review_frame_ms':
                      trace.elapsedMs! - parserStarted,
                  'stop_to_review_frame_ms': trace.elapsedMs! - stopStarted!,
                },
              );
            }
          });
        }
      }
      if (transcript.isEmpty) _finishSession('NO_SPEECH');
    } on PlatformException catch (error, stack) {
      trace?.event(
        'STT',
        'stop.failed',
        level: VoiceLogLevel.error,
        error: error,
        stack: stack,
        reason: _platformReason(error.code),
      );
      if (mounted && request == _request) {
        _cancelCapture(
          _recordingError(error.code),
          'recognition_failed',
          outcome: error.code == 'model'
              ? 'MODEL_ERROR'
              : error.code == 'cancelled'
              ? 'CANCELLED'
              : 'RECOGNITION_ERROR',
        );
      }
    } on Object catch (error, stack) {
      trace?.event(
        'Resolver',
        'review.preparation_failed',
        level: VoiceLogLevel.error,
        error: error,
        stack: stack,
        reason: 'draft_preparation_failed',
      );
      if (mounted && request == _request) {
        _cancelCapture(
          context.l10n.voiceInferenceError,
          'review_preparation_failed',
          outcome: 'REVIEW_ERROR',
        );
      }
    }
  }

  void _applyAccount(
    _EditableDraft draft,
    AccountModel? account,
    String emptyLabel,
  ) {
    draft.selectedAccountId.value = account?.id;
    draft.accountTitle.value = account?.title ?? emptyLabel;
    draft.accountIcon.value =
        account?.accountIcon ?? Icons.account_balance_wallet_outlined;
    draft.accountSelected.value = account != null;
  }

  void _applyCategory(
    _EditableDraft draft,
    CategoryModel? category,
    String emptyLabel,
  ) {
    draft.selectedCategoryId.value = category?.id;
    draft.categoryTitle.value = category?.categoryTitle ?? emptyLabel;
    draft.categoryIcon.value =
        category?.categoryIcon ?? Icons.category_outlined;
    draft.categorySelected.value = category != null;
  }

  String _residualDescription(String description, String? matchedPhrase) {
    if (matchedPhrase == null) return description;
    final phrase = normalizeVoiceText(matchedPhrase);
    if (phrase.isEmpty) return description;
    final tokens = description
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList();
    final normalized = tokens.map(normalizeVoiceText).toList();
    final phraseTokens = phrase.split(' ');
    for (
      var start = 0;
      start <= normalized.length - phraseTokens.length;
      start++
    ) {
      var matches = true;
      for (var offset = 0; offset < phraseTokens.length; offset++) {
        if (normalized[start + offset] != phraseTokens[offset]) {
          matches = false;
          break;
        }
      }
      if (matches) {
        tokens.removeRange(start, start + phraseTokens.length);
        return tokens.join(' ').replaceAll('.', '').trim();
      }
    }
    return description;
  }

  void _handleTypeChanged(_EditableDraft draft) {
    if (!mounted) return;
    final type = draft.selectedType.value;
    if (type == draft.lastType) return;
    draft.categoryByType[draft.lastType] = draft.selectedCategoryId.value;
    draft.lastType = type;
    final categories = voiceCategories(
      context.read<CategoryBloc>().state.categoriesList,
      _sessionUserId ?? '',
      type,
    );
    final restored = categories
        .where((category) => category.id == draft.categoryByType[type])
        .firstOrNull;
    _applyCategory(draft, restored, context.l10n.selectCategory);
    _edited(draft, 'type');
    setState(() {});
  }

  void _onAccountSelected(
    _EditableDraft draft,
    String? accountId,
    List<AccountModel> accounts,
  ) {
    final account = accounts.where((a) => a.id == accountId).firstOrNull;
    if (draft.original.currency == null && !draft.currencyTouched) {
      draft.selectedCurrency.value = account?.currency;
    }
    _edited(draft, 'account');
    setState(() {});
  }

  void _onCategorySelected(
    _EditableDraft draft,
    String? categoryId,
    List<CategoryModel> categories,
  ) {
    final category = categories.where((c) => c.id == categoryId).firstOrNull;
    draft.categoryByType[draft.selectedType.value] = category?.id;
    _edited(draft, 'category');
    setState(() {});
    // Learn the user's manual category choice so the app recognizes this
    // phrase on future voice inputs.
    final phrase = draft.description.text.trim();
    if (phrase.isNotEmpty && categoryId != null) {
      VoiceLearningService().learn(phrase, categoryId);
    } else if (draft.original.source.trim().isNotEmpty && categoryId != null) {
      VoiceLearningService().learn(draft.original.source, categoryId);
    }
  }

  String _platformReason(String code) =>
      const {
        'permission',
        'tooShort',
        'model',
        'inference',
        'busy',
        'cancelled',
        'recording',
      }.contains(code)
      ? code
      : 'unexpected_platform_failure';

  String _recordingError(String code) {
    final l10n = context.l10n;
    return switch (code) {
      'permission' => l10n.voicePermission,
      'tooShort' => l10n.voiceTooShort,
      'model' => l10n.voiceModelError,
      'inference' => l10n.voiceInferenceError,
      'busy' => l10n.voiceFinishingPrevious,
      'cancelled' => l10n.voiceInterrupted,
      _ => l10n.voiceRecordingError,
    };
  }

  String? _issue(_EditableDraft draft, {VoiceTrace? trace}) {
    final started = trace?.elapsedMs;
    String? report([String? reason, String? message]) {
      trace?.event(
        'Draft',
        'validation.completed',
        operation: draft.id,
        level: VoiceLogLevel.debug,
        reason: reason,
        fields: () => {
          'valid': reason == null,
          if (started != null) 'duration_ms': trace.elapsedMs! - started,
        },
      );
      return message;
    }

    final l10n = context.l10n;
    if (draft.submitted != null) return report();
    final user = _sessionUserId ?? '';
    final accounts = voiceAccounts(
      context.read<AccountBloc>().state.accountsList,
      user,
    );
    final account = accounts
        .where((a) => a.id == draft.selectedAccountId.value)
        .firstOrNull;
    if (account == null) {
      return report('account_missing_or_invalid', l10n.selectAccountLabel);
    }
    final currency = draft.selectedCurrency.value ?? account.currency;
    if (draft.original.warnings.contains(VoiceWarning.ambiguousCurrency) &&
        draft.original.currency == null &&
        !draft.currencyReviewed) {
      return report('ambiguous_currency', l10n.voiceCheckCurrency);
    }
    if (currency != account.currency) {
      return report('currency_mismatch', l10n.voiceCurrencyMismatch);
    }
    final amount = readVoiceDecimal(draft.amount.text);
    final precision =
        NumberFormat.simpleCurrency(name: currency).decimalDigits ?? 2;
    if (amount == null || amount.decimals > precision) {
      return report('invalid_amount_or_precision', l10n.voiceCheckAmount);
    }
    final categories = voiceCategories(
      context.read<CategoryBloc>().state.categoriesList,
      user,
      draft.selectedType.value,
    );
    if (!categories.any((c) => c.id == draft.selectedCategoryId.value)) {
      return report(
        'missing_or_incompatible_category',
        l10n.voiceCheckCategory,
      );
    }
    if (draft.original.warnings.contains(VoiceWarning.ambiguousDate) &&
        !draft.dateReviewed) {
      return report('ambiguous_date', l10n.voiceCheckDate);
    }
    return report();
  }

  Future<void> _save() async {
    final trace = _trace;
    final started = trace?.elapsedMs;
    if (_phase != _Phase.review || _drafts.isEmpty) {
      trace?.event(
        'Persistence',
        'confirmation.rejected',
        reason: 'already_saving_or_no_drafts',
      );
      return;
    }
    trace?.event(
      'Persistence',
      'confirmation.requested',
      fields: () => {'drafts': _drafts.length, 'previously_saved': _savedCount},
    );
    final transactionBloc = context.read<TransactionBloc>();
    final accountBloc = context.read<AccountBloc>();
    final l10n = context.l10n;
    final userId = _sessionUserId;
    if (userId == null ||
        (transactionBloc.authRepository.currentUser?.uid ?? '') != userId) {
      trace?.event(
        'Persistence',
        'confirmation.rejected',
        level: VoiceLogLevel.warning,
        reason: 'application_session_changed',
      );
      setState(() => _message = l10n.voiceSessionChanged);
      return;
    }
    final toPersist = _drafts.where((d) => d.staged && !d.saved).toList();
    if (toPersist.any((d) => _issue(d, trace: trace) != null)) {
      trace?.event(
        'Persistence',
        'confirmation.rejected',
        level: VoiceLogLevel.warning,
        reason: 'draft_validation_failed',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _transition(_Phase.saving, 'confirmation_accepted');
      _message = null;
    });
    for (final draft in toPersist) {
      try {
        if (draft.submitted == null) {
          final account = accountBloc.state.accountsList.firstWhere(
            (a) => a.id == draft.selectedAccountId.value,
          );
          final amount = readVoiceDecimal(draft.amount.text)!;
          final now = DateTime.now();
          final description = draft.description.text.trim();
          final notes = draft.notes.text.trim();
          draft.submitted = TransactionModel(
            id: draft.id,
            userId: userId,
            type: draft.selectedType.value,
            transactionAmount: double.parse(formatVoiceAmount(amount)),
            transactionCurrency:
                draft.selectedCurrency.value ?? account.currency,
            accountId: account.id,
            categoryId: draft.selectedCategoryId.value!,
            description: description.isEmpty ? null : description,
            transactionNotes: notes.isEmpty ? null : notes,
            transactionDate: draft.selectedDate.value,
            createdAt: now,
            updatedAt: now,
          );
        }
        if (trace != null &&
            VoiceDiagnostics.finances &&
            (draft.loggedTextEdits.contains('amount') ||
                !VoiceDiagnostics.permitsSpeech(draft.original.source))) {
          trace.withholdFinancialDetails(draft.id);
        }
        trace?.event(
          'Persistence',
          'transaction.requested',
          operation: draft.id,
          fields: () => {
            'type': draft.selectedType.value.name,
            if (trace.allowsFinancialDetails(draft.id)) ...{
              'amount': VoiceDiagnostics.safeMoney(
                draft.submitted!.transactionAmount,
              ),
              'currency': VoiceDiagnostics.safeCurrency(
                draft.submitted!.transactionCurrency,
              ),
            },
          },
        );
        await transactionBloc.confirmVoiceTransaction(
          draft.submitted!,
          trace: trace,
          onBudgetExceeded: () {
            trace?.event(
              'Persistence',
              'budget.threshold_callback',
              operation: draft.id,
            );
            if (mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(content: Text(l10n.budgetLimitExceeded)),
              );
            }
          },
        );
        trace?.event('Persistence', 'draft.acknowledged', operation: draft.id);
        if (!mounted) return;
        setState(() {
          draft.saved = true;
          draft.staged = false;
        });
      } on Object catch (error, stack) {
        trace?.event(
          'Persistence',
          'confirmation.failed',
          operation: draft.id,
          level: VoiceLogLevel.error,
          error: error,
          stack: stack,
          reason: 'local_acknowledgement_failed',
          fields: () => {
            'persisted': _savedCount,
            'selected': toPersist.length,
            'recovery_pending': transactionBloc.hasPendingVoiceTransaction(
              draft.id,
            ),
            if (started != null) 'duration_ms': trace.elapsedMs! - started,
          },
        );
        if (!mounted) return;
        // Keep an emitted transaction's immutable payload for an idempotent retry.
        if (!transactionBloc.hasPendingVoiceTransaction(draft.id)) {
          draft.submitted = null;
        }
        setState(() {
          _transition(_Phase.review, 'save_failed_retry_available');
          _message = l10n.voiceSaveError;
        });
        return;
      }
    }
    trace?.event(
      'Persistence',
      'confirmation.completed',
      fields: () => {
        'persisted': _savedCount,
        if (started != null) 'duration_ms': trace.elapsedMs! - started,
      },
    );
    _finishSession('SUCCESS');
    if (mounted) Navigator.of(context).pop(_savedCount);
  }

  Future<void> _saveDraft(_EditableDraft draft) async {
    final trace = _trace;
    if (_phase != _Phase.review || draft.saved || draft.staged) {
      trace?.event(
        'Persistence',
        'confirmation.rejected',
        reason: 'already_saving_or_no_drafts',
      );
      return;
    }
    final issue = _issue(draft);
    if (issue != null) {
      trace?.event(
        'Persistence',
        'confirmation.rejected',
        level: VoiceLogLevel.warning,
        reason: 'draft_validation_failed',
      );
      return;
    }
    trace?.event(
      'Persistence',
      'confirmation.requested',
      fields: () => {'draft_id': draft.id},
    );
    final transactionBloc = context.read<TransactionBloc>();
    final accountBloc = context.read<AccountBloc>();
    final l10n = context.l10n;
    final userId = _sessionUserId;
    if (userId == null ||
        (transactionBloc.authRepository.currentUser?.uid ?? '') != userId) {
      trace?.event(
        'Persistence',
        'confirmation.rejected',
        level: VoiceLogLevel.warning,
        reason: 'application_session_changed',
      );
      setState(() => _message = l10n.voiceSessionChanged);
      return;
    }
    final account = accountBloc.state.accountsList.firstWhere(
      (a) => a.id == draft.selectedAccountId.value,
    );
    final amount = readVoiceDecimal(draft.amount.text)!;
    final now = DateTime.now();
    final description = draft.description.text.trim();
    final notes = draft.notes.text.trim();
    draft.submitted = TransactionModel(
      id: draft.id,
      userId: userId,
      type: draft.selectedType.value,
      transactionAmount: double.parse(formatVoiceAmount(amount)),
      transactionCurrency: draft.selectedCurrency.value ?? account.currency,
      accountId: account.id,
      categoryId: draft.selectedCategoryId.value!,
      description: description.isEmpty ? null : description,
      transactionNotes: notes.isEmpty ? null : notes,
      transactionDate: draft.selectedDate.value,
      createdAt: now,
      updatedAt: now,
    );
    if (trace != null &&
        VoiceDiagnostics.finances &&
        (draft.loggedTextEdits.contains('amount') ||
            !VoiceDiagnostics.permitsSpeech(draft.original.source))) {
      trace.withholdFinancialDetails(draft.id);
    }
    trace?.event(
      'Persistence',
      'transaction.requested',
      operation: draft.id,
      fields: () => {
        'type': draft.selectedType.value.name,
        if (trace.allowsFinancialDetails(draft.id)) ...{
          'amount': VoiceDiagnostics.safeMoney(
            draft.submitted!.transactionAmount,
          ),
          'currency': VoiceDiagnostics.safeCurrency(
            draft.submitted!.transactionCurrency,
          ),
        },
      },
    );
    trace?.event('Persistence', 'draft.staged', operation: draft.id);
    if (!mounted) return;
    setState(() {
      draft.staged = true;
      draft.isSaving = false;
    });
    _startSaveAnimation(draft);
  }

  void _startSaveAnimation(_EditableDraft draft) {
    draft._saveAnimCtrl?.dispose();
    draft._saveAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    draft._saveAnim = CurvedAnimation(
      parent: draft._saveAnimCtrl!,
      curve: Curves.easeInOut,
    );
    draft._saveAnimCtrl!.forward();
  }

  Widget _recordingOverlay(BuildContext context) {
    final l10n = context.l10n;
    final recording = _phase == _Phase.recording;
    final milliseconds = _elapsed.elapsedMilliseconds;
    final seconds = (milliseconds ~/ 1000).toString().padLeft(2, '0');
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final dotVisible =
        recording && (reduceMotion || milliseconds ~/ 500 % 2 == 0);

    final controls = Row(
      children: [
        Expanded(
          child: Center(
            child: IconButton(
              tooltip: l10n.close,
              onPressed: () => Navigator.of(context).pop(_savedCount),
              icon: const Icon(Icons.close, color: Colors.white),
            ),
          ),
        ),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                AnimatedOpacity(
                  opacity: dotVisible ? 1 : 0,
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 140),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.danger,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(dimension: 8),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Semantics(
                  label: recording
                      ? l10n.voiceRecording(milliseconds ~/ 1000)
                      : null,
                  excludeSemantics: recording,
                  child: Text(
                    '00:$seconds',
                    style: AppTextStyles.heading2.copyWith(
                      color: Colors.white,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: IconButton(
              tooltip: l10n.voiceStop,
              color: Colors.white,
              onPressed: recording ? _stop : null,
              icon: const Icon(Icons.stop_rounded),
            ),
          ),
        ),
      ],
    );
    final waveform = Semantics(
      label: l10n.voiceAudioLevel,
      child: RepaintBoundary(
        child: CustomPaint(painter: _WaveformPainter(_waveform)),
      ),
    );

    return LayoutBuilder(
      builder: (_, bounds) {
        final height = bounds.maxHeight;
        final controlsHeight = math.min(kMinInteractiveDimension, height);
        final controlsTop = (height * .30 - controlsHeight / 2).clamp(
          0.0,
          height - controlsHeight,
        );
        final controlsBottom = controlsTop + controlsHeight;
        final waveformHeight = math.min(height / 3, height - controlsBottom);
        final waveformTop = (height * .64 - waveformHeight / 2).clamp(
          controlsBottom,
          height - waveformHeight,
        );

        return Stack(
          children: [
            Positioned(
              top: controlsTop,
              height: controlsHeight,
              left: AppSpacing.sm,
              right: AppSpacing.sm,
              child: controls,
            ),
            if (waveformHeight > 0)
              Positioned(
                top: waveformTop,
                height: waveformHeight,
                left: 0,
                right: 0,
                child: waveform,
              ),
          ],
        );
      },
    );
  }

  Widget _processingOverlay(BuildContext context) {
    final l10n = context.l10n;
    final loading = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var card = 0; card < 3; card++) ...[
          Container(
            height: card == 0 ? 92 : 148,
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: IconButton(
            tooltip: l10n.close,
            onPressed: () => Navigator.of(context).pop(_savedCount),
            icon: const Icon(Icons.close),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Semantics(
              label: l10n.voiceProcessing,
              liveRegion: true,
              child: MediaQuery.disableAnimationsOf(context)
                  ? loading
                  : Shimmer.fromColors(
                      baseColor: AppColors.cardBackground,
                      highlightColor: AppColors.borderColor,
                      child: loading,
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _dismissible({required bool canPop, required Widget child}) =>
      PopScope<int>(
        canPop: canPop,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) _stopActiveRequest();
        },
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    context.watch<AccountBloc>();
    context.watch<CategoryBloc>();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final recording = _phase == _Phase.recording;
    final saving = _phase == _Phase.saving;
    final inReview = _phase == _Phase.review || saving;
    if (widget.showWaveform && !inReview) {
      return _dismissible(
        canPop: true,
        child: _phase == _Phase.processing
            ? _processingOverlay(context)
            : _recordingOverlay(context),
      );
    }
    final busy =
        _phase == _Phase.processing || _phase == _Phase.requesting || saving;
    final keyboard = widget.showWaveform
        ? 0.0
        : MediaQuery.viewInsetsOf(context).bottom;
    final canSave =
        _drafts.any((d) => d.staged && !d.saved) &&
        _drafts
            .where((d) => d.staged && !d.saved)
            .every((d) => _issue(d) == null);

    final header = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(l10n.voiceTitle, style: theme.textTheme.titleLarge),
          ),
          IconButton(
            tooltip: l10n.close,
            onPressed: saving
                ? null
                : () => Navigator.of(context).pop(_savedCount),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
    final body = <Widget>[
      if (!inReview) Text(l10n.voiceOffline),
      if (_message != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _message!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        ),
      if (_openSettings)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: openAppSettings,
            child: Text(l10n.voiceOpenSettings),
          ),
        ),
      if (_phase == _Phase.idle) ...[
        const SizedBox(height: 16),
        Text(l10n.voiceExample),
      ],
      if (recording) ...[
        const SizedBox(height: 24),
        Icon(Icons.mic, size: 52, color: theme.colorScheme.error),
        const SizedBox(height: 12),
        Text(
          l10n.voiceRecording(_elapsed.elapsed.inSeconds),
          textAlign: TextAlign.center,
        ),
        if (!widget.showWaveform) ...[
          const SizedBox(height: 16),
          LinearProgressIndicator(
            value: _level,
            semanticsLabel: l10n.voiceAudioLevel,
          ),
        ],
      ],
      if (busy) ...[
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: LinearProgressIndicator(),
        ),
        Semantics(
          liveRegion: true,
          child: Text(saving ? l10n.voiceSaving : l10n.voiceProcessing),
        ),
      ],
      if (inReview) ..._review(context),
    ];
    final actions = Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          if (_phase == _Phase.idle)
            FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.mic),
              label: Text(l10n.voiceStart),
            ),
          if (recording)
            FilledButton.icon(
              onPressed: _stop,
              icon: const Icon(Icons.stop),
              label: Text(l10n.voiceStop),
            ),
          if (recording || _phase == _Phase.processing)
            TextButton(
              onPressed: () =>
                  _cancelCapture(l10n.voiceCancelled, 'user_cancelled'),
              child: Text(l10n.cancel),
            ),
          if (_phase == _Phase.review) ...[
            SizedBox(
              width: MediaQuery.of(context).size.width - 40,
              child: Row(
                mainAxisAlignment: .spaceEvenly,
                children: [
                  // if (!_hasSubmitted)
                  CustomButton(
                    hasWidthInfinity: false,
                    text: l10n.voiceRecordAgain,
                    type: CustomButtonType.secondary,
                    onPressed: _start,
                    enabled: !saving,
                    height: 48,
                    scallingFactor: 0.95,
                  ),
                  // if (!_hasSubmitted && _drafts.isNotEmpty)
                  if (_drafts.isNotEmpty) const SizedBox(width: 12),
                  if (_drafts.isNotEmpty)
                    CustomButton(
                      hasWidthInfinity: false,
                      text: l10n.voiceConfirmAll,
                      onPressed: _save,
                      enabled: canSave,
                      isLoading: saving,
                      height: 50,
                      scallingFactor: 0.95,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    const bodyPadding = EdgeInsets.fromLTRB(20, 8, 20, 20);

    final controls = Column(
      children: [
        header,
        Expanded(
          child: ListView(padding: bodyPadding, children: body),
        ),
        actions,
      ],
    );

    return _dismissible(
      canPop: !saving,
      child: SafeArea(
        top: false,
        bottom: !widget.showWaveform,
        left: !widget.showWaveform,
        right: !widget.showWaveform,
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: FractionallySizedBox(
            heightFactor: widget.showWaveform ? 1 : .92,
            child: widget.showWaveform
                ? ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      header,
                      Padding(
                        padding: bodyPadding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: body,
                        ),
                      ),
                      actions,
                    ],
                  )
                : controls,
          ),
        ),
      ),
    );
  }

  List<Widget> _review(BuildContext context) {
    final l10n = context.l10n;
    final parsed = _parsed!;
    return [
      if (parsed.transcript.isNotEmpty)
        Card(
          color: AppColors.cardBackground,
          margin: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.voiceTranscript,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.primaryAccent,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: SelectableText(
                    parsed.transcript,
                    style: AppTextStyles.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
        ),
      Semantics(
        liveRegion: true,
        child: Text(l10n.voiceDraftCount(_drafts.length)),
      ),
      if (_savedCount > 0) Text(l10n.voiceSavedCount(_savedCount)),
      if (parsed.transcript.trim().isEmpty) Text(l10n.voiceNoSpeech),
      if (parsed.warnings.isNotEmpty) Text(l10n.voiceUnsupported),
      for (final draft in _drafts) _draftCard(context, draft),
    ];
  }

  Widget _draftCard(BuildContext context, _EditableDraft draft) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final accounts = voiceAccounts(
      context.read<AccountBloc>().state.accountsList,
      _sessionUserId!,
    );
    final categories = voiceCategories(
      context.read<CategoryBloc>().state.categoriesList,
      _sessionUserId!,
      draft.selectedType.value,
    );
    final account = accounts
        .where((a) => a.id == draft.selectedAccountId.value)
        .firstOrNull;
    final currency = draft.selectedCurrency.value ?? account?.currency;
    final editable = _phase == _Phase.review && !draft.staged && !draft.saved;
    final issue = draft.saved || draft.staged ? null : _issue(draft);
    final isIncome = draft.selectedType.value == TransactionType.income;
    final accent = isIncome ? AppColors.income : AppColors.expense;

    final canSaveDraft =
        editable &&
        draft.selectedAccountId.value != null &&
        draft.selectedCategoryId.value != null &&
        draft.amount.text.isNotEmpty &&
        _issue(draft) == null;

    final cardFields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        TypeTabBar.forTransactionTypes(
          selectionNotifier: draft.selectedType,
          enableTransferTab: false,
          isScrollable: false,
          padding: EdgeInsets.zero,
        ),
        AmountField(
          amountController: draft.amount,
          selectedCurrency: draft.selectedCurrency,
          enableAutoFocus: false,
          readOnly: !editable,
          onCurrencySelected: (_) {
            draft.currencyTouched = true;
            draft.currencyReviewed = true;
            _edited(draft, 'currency');
            setState(() {});
          },
        ),
        if (editable &&
            account != null &&
            (currency != account.currency ||
                draft.original.warnings.contains(
                      VoiceWarning.ambiguousCurrency,
                    ) &&
                    draft.original.currency == null &&
                    !draft.currencyReviewed))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() {
                draft.selectedCurrency.value = account.currency;
                draft.currencyTouched = true;
                draft.currencyReviewed = true;
                _edited(draft, 'currency');
              }),
              child: Text(l10n.voiceUseAccountCurrency(account.currency)),
            ),
          ),
        DescriptionField(
          controller: draft.description,
          focusNode: draft.descriptionFocus,
          selectedType: draft.selectedType.value,
        ),
        AccountField(
          selectedAccountIdNotifier: draft.selectedAccountId,
          titleNotifier: draft.accountTitle,
          iconNotifier: draft.accountIcon,
          isSelectedNotifier: draft.accountSelected,
          accounts: accounts,
          onAccountSelected: (id) => _onAccountSelected(draft, id, accounts),
        ),
        CategoryField(
          iconBackgroundColor: accent,
          selectedTypeNotifier: draft.selectedType,
          selectedCategoryIdNotifier: draft.selectedCategoryId,
          titleNotifier: draft.categoryTitle,
          iconNotifier: draft.categoryIcon,
          isSelectedNotifier: draft.categorySelected,
          onCategorySelected: (id) =>
              _onCategorySelected(draft, id, categories),
        ),
        DatePickerField(
          label: l10n.dateLabel,
          selectedDate: draft.selectedDate,
          activeColor: accent,
          firstDate: DateTime(1900),
          lastDate: DateTime.now(),
          onDateSelected: (_) => setState(() {
            draft.dateReviewed = true;
            _edited(draft, 'date');
          }),
        ),
        NotesField(
          controller: draft.notes,
          selectedType: draft.selectedType.value,
        ),
      ],
    );

    return Card(
      key: ValueKey(draft.id),
      color: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: const BorderSide(color: AppColors.borderColor),
      ),
      margin: const EdgeInsets.only(top: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            IgnorePointer(
              ignoring: !editable,
              child: Opacity(
                opacity: editable ? 1 : 0.6,
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!draft.saved && !draft.staged) cardFields,
                      if (draft.saved || draft.staged)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.check_circle,
                                color: AppColors.primaryAccent,
                                size: 16,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  l10n.voiceSavedSuccessfully,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: AppColors.primaryAccent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(() {
                                  draft.staged = false;
                                  draft.saved = false;
                                  draft.submitted = null;
                                }),
                                style: TextButton.styleFrom(
                                  foregroundColor: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.6),
                                ),
                                child: Text(l10n.voiceUndo),
                              ),
                            ],
                          ),
                        ),
                      if (!draft.saved &&
                          !draft.staged &&
                          draft.original.warnings.contains(
                            VoiceWarning.ambiguousAmount,
                          ))
                        Text(
                          l10n.voiceAmbiguousAmount,
                          style: theme.textTheme.bodySmall,
                        ),
                      if (draft.saved && issue != null)
                        Text(
                          issue,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      if (!draft.saved && !draft.staged)
                        const SizedBox(height: AppSpacing.md),
                      if (!draft.saved && !draft.staged)
                        Row(
                          children: [
                            CustomButton(
                              borderColor: AppColors.danger,
                              textColor: AppColors.danger,
                              hasWidthInfinity: false,
                              text: l10n.voiceDelete,
                              type: CustomButtonType.secondary,
                              onPressed: () => setState(() {
                                _trace?.event(
                                  'Draft',
                                  'draft.deleted',
                                  operation: draft.id,
                                );
                                _drafts.remove(draft);
                                WidgetsBinding.instance.addPostFrameCallback(
                                  (_) => draft.dispose(),
                                );
                              }),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: CustomButton(
                                hasWidthInfinity: false,
                                text: l10n.voiceConfirm,
                                onPressed: () => _saveDraft(draft),
                                enabled: canSaveDraft && !draft.saved,
                                isLoading: draft.isSaving,
                                height: 48,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter(this.levels);

  final List<double> levels;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.height / 2;
    const bars = 72;
    final step = size.width / bars;
    final paint = Paint()
      ..color = AppColors.primaryAccent
      ..strokeCap = StrokeCap.round
      ..strokeWidth = step * .48;
    for (var bar = 0; bar < bars; bar++) {
      final index = bar - bars + levels.length;
      final level = index < 0 ? 0.0 : levels[index];
      final amplitude = math.max(1.0, math.sqrt(level) * center * .8);
      final x = (bar + .5) * step;
      canvas.drawLine(
        Offset(x, center - amplitude),
        Offset(x, center + amplitude),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) =>
      oldDelegate.levels != levels;
}
