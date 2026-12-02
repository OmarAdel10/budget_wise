import 'dart:async';

import 'package:budget_wise/accounts/view_model/account_view_model.dart';
import 'package:budget_wise/category/view_model/category_view_model.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/transaction/view_model/transaction_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../../data/parser/voice_amount.dart';
import '../../data/parser/voice_parser.dart';
import '../../data/service/voice_draft_resolution.dart';
import '../../data/service/voice_input.dart';

enum _Phase { idle, requesting, recording, processing, review, saving }

class VoiceTransactionSheet extends StatefulWidget {
  const VoiceTransactionSheet({super.key});

  @override
  State<VoiceTransactionSheet> createState() => _VoiceTransactionSheetState();
}

class _EditableDraft {
  _EditableDraft(this.original)
    : type = original.income ? TransactionType.income : TransactionType.expense,
      date = original.date,
      currency = original.currency,
      amount = TextEditingController(
        text: original.amount == null
            ? ''
            : formatVoiceAmount(original.amount!),
      );

  final VoiceDraft original;
  final id = const Uuid().v4();
  final TextEditingController amount;
  final description = TextEditingController();
  TransactionType type;
  DateTime date;
  String? accountId;
  String? categoryId;
  String? currency;
  bool dateReviewed = false;
  bool saved = false;
  TransactionModel? submitted;

  void dispose() {
    amount.dispose();
    description.dispose();
  }
}

class _VoiceTransactionSheetState extends State<VoiceTransactionSheet>
    with WidgetsBindingObserver {
  final _drafts = <_EditableDraft>[];
  final _elapsed = Stopwatch();
  _Phase _phase = _Phase.idle;
  VoiceParseResult? _parsed;
  Timer? _levelTimer;
  int _request = 0;
  double _level = 0;
  bool _polling = false;
  bool _openSettings = false;
  String? _message;
  String? _sessionUserId;

  bool get _hasSubmitted => _drafts.any((d) => d.submitted != null);
  int get _savedCount => _drafts.where((d) => d.saved).length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive) {
      return;
    }
    if (_phase == _Phase.recording || _phase == _Phase.processing) {
      _cancelCapture(context.l10n.voiceInterrupted);
    }
  }

  void _cancelCapture(String message) {
    _request++;
    _levelTimer?.cancel();
    _elapsed.stop();
    unawaited(VoiceInput.cancel().catchError((Object _) {}));
    setState(() {
      _phase = _Phase.idle;
      _message = message;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _request++;
    _levelTimer?.cancel();
    if (_phase == _Phase.recording ||
        _phase == _Phase.requesting ||
        _phase == _Phase.processing) {
      unawaited(VoiceInput.cancel().catchError((Object _) {}));
    }
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  Future<void> _start() async {
    if (_phase != _Phase.idle && _phase != _Phase.review) return;
    final request = ++_request;
    final l10n = context.l10n;
    setState(() {
      for (final draft in _drafts) {
        draft.dispose();
      }
      _drafts.clear();
      _parsed = null;
      _phase = _Phase.requesting;
      _message = null;
      _openSettings = false;
    });
    try {
      final permission = await Permission.microphone.request();
      if (!mounted || request != _request) return;
      if (!permission.isGranted) {
        setState(() {
          _phase = _Phase.idle;
          _openSettings = permission.isPermanentlyDenied;
          _message = _openSettings
              ? l10n.voicePermissionSettings
              : l10n.voicePermission;
        });
        return;
      }
      await VoiceInput.start();
      if (!mounted || request != _request) {
        await VoiceInput.cancel();
        return;
      }
      _elapsed
        ..reset()
        ..start();
      setState(() {
        _phase = _Phase.recording;
        _level = 0;
      });
      _levelTimer = Timer.periodic(
        const Duration(milliseconds: 120),
        (_) => _readLevel(request),
      );
    } on PlatformException catch (error) {
      if (mounted && request == _request) {
        _cancelCapture(_recordingError(error.code));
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
    try {
      final level = await VoiceInput.level();
      if (mounted && request == _request && _phase == _Phase.recording) {
        setState(() => _level = level.clamp(0, 1));
      }
    } on PlatformException catch (error) {
      if (mounted && request == _request && _phase == _Phase.recording) {
        _cancelCapture(_recordingError(error.code));
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _stop() async {
    if (_phase != _Phase.recording) return;
    final request = _request;
    _levelTimer?.cancel();
    _elapsed.stop();
    setState(() => _phase = _Phase.processing);
    try {
      final transcript = await VoiceInput.stop();
      if (!mounted || request != _request) return;
      final parsed = parseVoiceTransactions(transcript, now: DateTime.now());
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
          draft.accountId = suggestVoiceAccount(original, accounts)?.id;
          draft.categoryId = suggestVoiceCategory(
            original,
            voiceCategories(categories, userId, draft.type),
          )?.id;
          _drafts.add(draft);
        }
        _phase = _Phase.review;
      });
    } on PlatformException catch (error) {
      if (mounted && request == _request) {
        _cancelCapture(_recordingError(error.code));
      }
    }
  }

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

  String? _issue(_EditableDraft draft) {
    final l10n = context.l10n;
    if (draft.submitted != null) return null;
    final user = _sessionUserId ?? '';
    final accounts = voiceAccounts(
      context.read<AccountBloc>().state.accountsList,
      user,
    );
    final account = accounts.where((a) => a.id == draft.accountId).firstOrNull;
    if (account == null) return l10n.selectAccountLabel;
    final currency = draft.currency ?? account.currency;
    if (draft.original.warnings.contains(VoiceWarning.ambiguousCurrency) &&
        draft.currency == null) {
      return l10n.voiceCheckCurrency;
    }
    if (currency != account.currency) return l10n.voiceCurrencyMismatch;
    final amount = readVoiceDecimal(draft.amount.text);
    final precision =
        NumberFormat.simpleCurrency(name: currency).decimalDigits ?? 2;
    if (amount == null || amount.decimals > precision) {
      return l10n.voiceCheckAmount;
    }
    final categories = voiceCategories(
      context.read<CategoryBloc>().state.categoriesList,
      user,
      draft.type,
    );
    if (!categories.any((c) => c.id == draft.categoryId)) {
      return l10n.voiceCheckCategory;
    }
    if (draft.original.warnings.contains(VoiceWarning.ambiguousDate) &&
        !draft.dateReviewed) {
      return l10n.voiceCheckDate;
    }
    return null;
  }

  Future<void> _save() async {
    if (_phase != _Phase.review || _drafts.isEmpty) return;
    final transactionBloc = context.read<TransactionBloc>();
    final accountBloc = context.read<AccountBloc>();
    final l10n = context.l10n;
    final userId = _sessionUserId;
    if (userId == null ||
        (transactionBloc.authRepository.currentUser?.uid ?? '') != userId) {
      setState(() => _message = l10n.voiceSessionChanged);
      return;
    }
    final unsaved = _drafts.where((d) => !d.saved).toList();
    if (unsaved.any((d) => _issue(d) != null)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _phase = _Phase.saving;
      _message = null;
    });
    for (final draft in unsaved) {
      try {
        if (draft.submitted == null) {
          final account = accountBloc.state.accountsList.firstWhere(
            (a) => a.id == draft.accountId,
          );
          final amount = readVoiceDecimal(draft.amount.text)!;
          final now = DateTime.now();
          final description = draft.description.text.trim();
          draft.submitted = TransactionModel(
            id: draft.id,
            userId: userId,
            type: draft.type,
            transactionAmount: double.parse(formatVoiceAmount(amount)),
            transactionCurrency: draft.currency ?? account.currency,
            accountId: account.id,
            categoryId: draft.categoryId!,
            description: description.isEmpty ? null : description,
            transactionDate: draft.date,
            createdAt: now,
            updatedAt: now,
          );
        }
        await transactionBloc.confirmVoiceTransaction(
          draft.submitted!,
          onBudgetExceeded: () {
            if (mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(content: Text(l10n.budgetLimitExceeded)),
              );
            }
          },
        );
        if (!mounted) return;
        setState(() => draft.saved = true);
      } on Object {
        if (!mounted) return;
        // Keep an emitted transaction's immutable payload for an idempotent retry.
        if (!transactionBloc.hasPendingVoiceTransaction(draft.id)) {
          draft.submitted = null;
        }
        setState(() {
          _phase = _Phase.review;
          _message = l10n.voiceSaveError;
        });
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(_savedCount);
  }

  Future<void> _pickDate(_EditableDraft draft) async {
    final date = await showDatePicker(
      context: context,
      initialDate: draft.date,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (mounted && date != null) {
      setState(() {
        draft.date = date;
        draft.dateReviewed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AccountBloc>();
    context.watch<CategoryBloc>();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final recording = _phase == _Phase.recording;
    final saving = _phase == _Phase.saving;
    final inReview = _phase == _Phase.review || saving;
    final busy =
        _phase == _Phase.processing || _phase == _Phase.requesting || saving;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final canSave =
        _drafts.any((d) => !d.saved) &&
        _drafts.where((d) => !d.saved).every((d) => _issue(d) == null);

    return PopScope(
      canPop: !saving,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: FractionallySizedBox(
            heightFactor: .92,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.voiceTitle,
                          style: theme.textTheme.titleLarge,
                        ),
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
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    children: [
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
                        Icon(
                          Icons.mic,
                          size: 52,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l10n.voiceRecording(_elapsed.elapsed.inSeconds),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        LinearProgressIndicator(
                          value: _level,
                          semanticsLabel: l10n.voiceAudioLevel,
                        ),
                      ],
                      if (busy) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: LinearProgressIndicator(),
                        ),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            saving ? l10n.voiceSaving : l10n.voiceProcessing,
                          ),
                        ),
                      ],
                      if (inReview) ..._review(context),
                    ],
                  ),
                ),
                Padding(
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
                          onPressed: () => _cancelCapture(l10n.voiceCancelled),
                          child: Text(l10n.cancel),
                        ),
                      if (_phase == _Phase.review) ...[
                        if (!_hasSubmitted)
                          TextButton(
                            onPressed: _start,
                            child: Text(l10n.voiceRecordAgain),
                          ),
                        if (_drafts.isNotEmpty)
                          FilledButton(
                            onPressed: canSave ? _save : null,
                            child: Text(
                              l10n.voiceConfirm(_drafts.length - _savedCount),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _review(BuildContext context) {
    final l10n = context.l10n;
    final parsed = _parsed!;
    return [
      if (parsed.transcript.isNotEmpty) ...[
        Text(
          l10n.voiceTranscript,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        Directionality(
          textDirection: TextDirection.rtl,
          child: SelectableText(parsed.transcript),
        ),
        const SizedBox(height: 16),
      ],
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
      draft.type,
    );
    final account = accounts.where((a) => a.id == draft.accountId).firstOrNull;
    final currency = draft.currency ?? account?.currency;
    final editable = _phase == _Phase.review && draft.submitted == null;
    final issue = draft.saved ? null : _issue(draft);
    final type = draft.type == TransactionType.income
        ? l10n.income
        : l10n.expense;

    return Card(
      key: ValueKey(draft.id),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(type, style: theme.textTheme.titleMedium)),
                if (draft.saved) Text(l10n.voiceSaved),
                if (!draft.saved && draft.submitted != null)
                  Text(l10n.voiceUnconfirmed),
                if (editable)
                  IconButton(
                    tooltip: l10n.voiceRemove,
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () => setState(() {
                      _drafts.remove(draft);
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => draft.dispose(),
                      );
                    }),
                  ),
              ],
            ),
            Directionality(
              textDirection: TextDirection.rtl,
              child: Text(
                draft.original.source,
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 8),
            _dropdown<TransactionType>(
              label: l10n.transactionType,
              value: draft.type,
              options: {
                TransactionType.expense: l10n.expense,
                TransactionType.income: l10n.income,
              },
              onChanged: editable
                  ? (type) => setState(() {
                      draft.type = type;
                      draft.categoryId = null;
                    })
                  : null,
            ),
            TextField(
              controller: draft.amount,
              enabled: editable,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: l10n.amount,
                suffixText: currency,
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (currency != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  draft.currency == null
                      ? l10n.voiceAccountCurrency(currency)
                      : l10n.voiceCurrency(currency),
                ),
              ),
            if (editable &&
                account != null &&
                (currency != account.currency ||
                    draft.original.warnings.contains(
                          VoiceWarning.ambiguousCurrency,
                        ) &&
                        draft.currency == null))
              TextButton(
                onPressed: () =>
                    setState(() => draft.currency = account.currency),
                child: Text(l10n.voiceUseAccountCurrency(account.currency)),
              ),
            _dropdown<String>(
              label: l10n.account,
              value: account?.id,
              options: {
                for (final a in accounts) a.id: '${a.title} · ${a.currency}',
              },
              onChanged: editable
                  ? (id) => setState(() => draft.accountId = id)
                  : null,
            ),
            _dropdown<String>(
              label: l10n.category,
              value: draft.categoryId,
              options: {for (final c in categories) c.id: c.categoryTitle},
              onChanged: editable
                  ? (id) => setState(() => draft.categoryId = id)
                  : null,
            ),
            TextField(
              controller: draft.description,
              enabled: editable,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: l10n.description,
                counterText: '',
              ),
            ),
            OutlinedButton.icon(
              onPressed: editable ? () => _pickDate(draft) : null,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                MaterialLocalizations.of(context).formatMediumDate(draft.date),
              ),
            ),
            if (draft.original.warnings.contains(VoiceWarning.ambiguousAmount))
              Text(l10n.voiceAmbiguousAmount, style: theme.textTheme.bodySmall),
            if (issue != null)
              Text(issue, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ),
      ),
    );
  }

  Widget _dropdown<T extends Object>({
    required String label,
    required T? value,
    required Map<T, String> options,
    required ValueChanged<T>? onChanged,
  }) => InputDecorator(
    decoration: InputDecoration(labelText: label),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: options.containsKey(value) ? value : null,
        isExpanded: true,
        hint: Text(label),
        items: [
          for (final entry in options.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text(entry.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: onChanged == null
            ? null
            : (value) {
                if (value != null) onChanged(value);
              },
      ),
    ),
  );
}
