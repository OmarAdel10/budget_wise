import 'dart:convert';
import 'dart:developer' as developer;

import 'voice_platform_details_stub.dart'
    if (dart.library.ui) 'voice_platform_details.dart';

import '../parser/voice_amount.dart';
import '../service/voice_recovery_conflict.dart';

enum VoiceLogLevel {
  trace(300),
  debug(500),
  info(800),
  warning(900),
  error(1000),
  critical(1200);

  const VoiceLogLevel(this.value);
  final int value;
}

typedef VoiceLogFields = Map<String, Object?>;

abstract final class VoiceDiagnostics {
  static const enabled =
      !bool.fromEnvironment('dart.vm.product') &&
      !bool.fromEnvironment('dart.vm.profile') &&
      bool.fromEnvironment('BW_VOICE_DIAGNOSTICS');
  static const verbose = enabled && bool.fromEnvironment('BW_VOICE_PARSER');
  static const transcripts =
      enabled && bool.fromEnvironment('BW_VOICE_TRANSCRIPTS');
  static const rawTranscripts =
      enabled && bool.fromEnvironment('BW_VOICE_RAW_TRANSCRIPTS');
  static const finances = enabled && bool.fromEnvironment('BW_VOICE_FINANCIAL');
  static const performance =
      enabled && bool.fromEnvironment('BW_VOICE_PERFORMANCE');

  static void Function(String tag, int level, String line)? platformSink;

  static VoiceTrace? session(String id) => enabled ? VoiceTrace._(id) : null;

  /// Allow only known financial vocabulary in opt-in free-text fields.
  /// Unknown words, identifier-like values and credential cues are redacted.
  static bool permitsSpeech(String source) {
    return source.length <= 600 && !_resemblesCredentials(source);
  }

  static bool _resemblesCredentials(String source, {bool exact = false}) {
    final normalized = source
        .toLowerCase()
        .replaceAll(RegExp('[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'[\u064b-\u065f\u0670ـ]'), '');
    if (_credentials.hasMatch(normalized) ||
        (!exact && _digits.allMatches(source).length >= 13) ||
        _identifier.hasMatch(source) ||
        (exact && _containsUnqualifiedCode(normalized)) ||
        (exact && _credentialToken.hasMatch(source))) {
      return true;
    }
    var spokenDigits = 0;
    for (final match in _speechTokens.allMatches(normalized)) {
      final word = match[0]!;
      final value =
          voiceNumberWords[word] ??
          (word.startsWith('و') ? voiceNumberWords[word.substring(1)] : null);
      if (value != null && value >= 0 && value < 10 ||
          word == 'صفر' ||
          RegExp(r'^[0-9٠-٩۰-۹]$').hasMatch(word)) {
        if (++spokenDigits >= 4) return true;
      } else if (word != 'و' && !RegExp(r'^[,،.()/+-]$').hasMatch(word)) {
        spokenDigits = 0;
      }
    }
    return false;
  }

  static final _embeddedCode = RegExp(
    r'(?<![0-9٠-٩۰-۹])[0-9٠-٩۰-۹]{4,8}(?![0-9٠-٩۰-۹])',
  );
  static bool _containsUnqualifiedCode(String text) => _embeddedCode
      .allMatches(text)
      .any(
        (match) =>
            !_precedingAmountCue.hasMatch(text.substring(0, match.start)) &&
            !_followingCurrencyCue.hasMatch(text.substring(match.end)),
      );

  static final _credentialToken = RegExp(
    r'(?=[A-Za-z0-9._-]{20,})(?=[A-Za-z0-9._-]*[0-9])[A-Za-z0-9._-]+',
  );

  static String safeSpeech(String source, {bool includeAmounts = false}) {
    if (!permitsSpeech(source)) {
      return '[redacted: credential-like or oversized speech]';
    }
    return source.replaceAllMapped(_speechTokens, (match) {
      final word = match[0]!;
      if (_numeric.hasMatch(word)) {
        final preceding = source.substring(0, match.start);
        final following = source.substring(match.end);
        return includeAmounts &&
                word.length <= 3 &&
                (_precedingAmountCue.hasMatch(preceding) ||
                    _followingCurrencyCue.hasMatch(following))
            ? word
            : '[redacted]';
      }
      final canonical = word
          .toLowerCase()
          .replaceAll(RegExp('[أإآٱ]'), 'ا')
          .replaceAll('ة', 'ه')
          .replaceAll('ى', 'ي')
          .replaceAll('ئ', 'ي')
          .replaceAll(RegExp(r'[\u064b-\u065f\u0670ـ]'), '');
      bool allowed(String value) =>
          _vocabulary.contains(value) ||
          includeAmounts &&
              (voiceNumberWords.containsKey(value) ||
                  voiceScales.containsKey(value) ||
                  voiceFractions.containsKey(value)) ||
          voiceCurrencies.containsKey(value);
      if (allowed(canonical) ||
          canonical.length > 1 &&
              (canonical.startsWith('و') || canonical.startsWith('ب')) &&
              allowed(canonical.substring(1))) {
        return word;
      }
      return '[redacted]';
    });
  }

  static String? safeCurrency(String? value) =>
      value != null && RegExp(r'^[A-Z]{3}$').hasMatch(value) ? value : null;

  static num? safeMoney(num value) =>
      value.isFinite && value.abs() < 10000000 ? value : null;

  static final _digits = RegExp(r'[0-9٠-٩۰-۹]');
  static final _identifier = RegExp(
    r'(?:[0-9٠-٩۰-۹][^\p{L}\p{N}]*){10,}',
    unicode: true,
  );
  static final _precedingAmountCue = RegExp(
    r'(?:صرفت|دفعت|اشتريت|قبضت|مبلغ)\s*$',
  );
  static final _followingCurrencyCue = RegExp(
    r'^\s*(?:جنيه|دولار|يورو|قرش)(?:\s|[.,،؟!?]|$)',
  );
  static final _numeric = RegExp(r'^[0-9٠-٩۰-۹]{1,7}$');
  static final _speechTokens = RegExp(
    r'[\p{L}\p{M}\p{N}_]+|[^\s.,!?;:،؟؛/+\-]',
    unicode: true,
  );
  static final _credentials = RegExp(
    r'password|passcode|\bpin\b|\bcvv\b|\bcvc\b|\botp\b|verification.?code|security.?code|one.?time|\biban\b|secret|token|api.?key|كلمه السر|باسورد|رمز|رقم سري|الرقم السري|سي في في|رقم الكارت|رقم البطاقه|كود الدخول|كود تسجيل الدخول|رمز الدخول|رقم التحقق|كود التحقق|رمز التحقق|كود الامان|كود التاكيد|مفتاح|توكن|@',
  );
  static const _vocabulary = {
    'صرفت',
    'دفعت',
    'قبضت',
    'اشتريت',
    'جبت',
    'طلبت',
    'كسبت',
    'استلمت',
    'جالي',
    'وصلني',
    'المرتب',
    'مرتب',
    'نزل',
    'تحويل',
    'حولت',
    'سحبت',
    'حولنا',
    'لا',
    'قصدي',
    'اقصد',
    'من',
    'في',
    'علي',
    'و',
    'مع',
    'عن',
    'امبارح',
    'اول',
    'النهارده',
    'انهارده',
    'اليوم',
    'بكره',
    'يوم',
    'الشهر',
    'السنه',
    'كام',
    'مش',
    'لسه',
    'اكل',
    'مواصلات',
    'اوبر',
    'بنزين',
    'قهوه',
    'فاتوره',
    'كهربا',
    'هدوم',
    'فودافون',
    'كاش',
    'البنك',
    'المحفظه',
    'نقدا',
    'الاهلي',
    'مبلغ',
    'جنيهات',
    'قرش',
    'مصري',
    'دولار',
  };
}

class VoiceTrace {
  VoiceTrace._(this.id);

  final String id;
  final _clock = Stopwatch()..start();
  int _traceEvents = 0;
  int errors = 0;
  int rejectedClauses = 0;
  bool suppressAllFinancialDetails = false;
  final _withheldOperations = <String>{};

  void withholdFinancialDetails(String operation) =>
      _withheldOperations.add(operation);

  bool allowsFinancialDetails(String? operation) =>
      VoiceDiagnostics.finances &&
      !suppressAllFinancialDetails &&
      !_withheldOperations.contains(operation);

  int? get elapsedMs =>
      VoiceDiagnostics.performance ? _clock.elapsedMilliseconds : null;

  void exactTranscript(String source) {
    if (!VoiceDiagnostics.rawTranscripts) return;
    if (VoiceDiagnostics._resemblesCredentials(source, exact: true)) {
      event(
        'STT',
        'transcript.exact_withheld',
        reason: 'credential_like_speech',
      );
      return;
    }
    const chunkSize = 240;
    final characters = source.runes.toList();
    final chunks = characters.isEmpty
        ? 1
        : (characters.length + chunkSize - 1) ~/ chunkSize;
    for (var index = 0; index < chunks; index++) {
      final from = index * chunkSize;
      final text = String.fromCharCodes(characters.skip(from).take(chunkSize));
      event(
        'STT',
        'transcript.exact_chunk',
        fields: () => {'sequence': index + 1, 'chunks': chunks, 'text': text},
      );
    }
  }

  static const _errorMessages = {
    'permission': 'Microphone permission is unavailable.',
    'busy': 'The recorder or inference worker is occupied or backgrounded.',
    'cancelled': 'Recording or recognition was cancelled.',
    'tooShort': 'The recording contains too few audio samples.',
    'recording': 'Audio capture failed. Restart the recording.',
    'model': 'The bundled recognizer could not be prepared.',
    'inference': 'The recognizer failed while decoding the recording.',
    'audio_init': 'Android could not initialize or start AudioRecord.',
    'asset_missing': 'A required bundled model asset could not be opened.',
    'configuration_invalid': 'The bundled model configuration is invalid.',
    'checksum_mismatch': 'An extracted model asset did not match its checksum.',
    'storage_unavailable':
        'Private model storage has insufficient space or is unavailable.',
    'runtime_linkage': 'The Moonshine native library could not be linked.',
    'runtime_initialization':
        'The Moonshine runtime could not initialize the verified model.',
    'native_inference':
        'Moonshine failed to decode PCM or returned no transcript.',
  };

  static VoiceLogFields _errorFields(Object error, String? reason) {
    final fields = <String, Object?>{
      'error_type': error.runtimeType.toString(),
    };
    final platform = voicePlatformDetails(error);
    if (platform != null) {
      final code = _errorMessages.containsKey(platform.code)
          ? platform.code
          : null;
      final details = platform.details;
      final native = details is Map ? details['native_code'] : null;
      final nativeCode = native is String && _errorMessages.containsKey(native)
          ? native
          : null;
      final checkpoint = details is Map ? details['checkpoint'] : null;
      return {
        ...fields,
        'native_code': ?nativeCode,
        'platform_code': ?code,
        if (const {'capture', 'model', 'inference'}.contains(checkpoint))
          'checkpoint': checkpoint,
        if (details is Map && details['recoverable'] is bool)
          'recoverable': details['recoverable'],
        'error_message':
            _errorMessages[nativeCode ?? code] ??
            'The platform call failed unexpectedly.',
      };
    }
    if (error is VoiceRecoveryConflict) {
      return {
        ...fields,
        'checkpoint': error.code,
        'error_message':
            'The recorded transaction and balance could not be safely reconciled.',
        'recoverable': error.temporary,
        'recovery_action': error.temporary
            ? 'retry_original_account'
            : 'review_saved_records',
      };
    }
    return {
      ...fields,
      if (const {
        'prepare_transaction',
        'persist_balance',
        'publish_transaction',
        'account_snapshot_write_failed',
        'apply_balance',
      }.contains(reason)) ...{
        'checkpoint': reason,
        'error_message': 'The local financial checkpoint could not complete.',
        'recovery_action': 'retry_same_transaction_id',
      } else
        'error_message': 'The operation failed. Consult the stage and reason.',
    };
  }

  void event(
    String component,
    String event, {
    VoiceLogLevel level = VoiceLogLevel.info,
    String? operation,
    VoiceLogFields Function()? fields,
    Object? error,
    StackTrace? stack,
    String? reason,
  }) {
    if (level.value >= VoiceLogLevel.error.value) errors++;
    if (level == VoiceLogLevel.trace && _traceEvents++ >= 180) return;
    try {
      final now = DateTime.fromMillisecondsSinceEpoch(
        DateTime.now().millisecondsSinceEpoch,
        isUtc: true,
      );
      final line = jsonEncode({
        'timestamp': now.toIso8601String(),
        'severity': level.name.toUpperCase(),
        'component': component,
        'event': event,
        'session': id,
        'operation': ?operation,
        if (elapsedMs != null) 'session_elapsed_ms': elapsedMs,
        ...?fields?.call(),
        if (error != null) ..._errorFields(error, reason),
        'reason': ?reason,
        if (stack != null) 'stack': _safeStack(stack),
      });
      final tag = 'BW.$component';
      developer.log(line, name: tag, level: level.value, time: now);
      VoiceDiagnostics.platformSink?.call(tag, level.value, line);
    } on Object {
      // Diagnostics must not impede recording or financial operations.
    }
  }

  static List<String> _safeStack(StackTrace stack) => stack
      .toString()
      .split('\n')
      .map(
        (line) => RegExp(
          r'\(package:budget_wise/([\w/.-]+:\d+:\d+)\)',
        ).firstMatch(line)?[1],
      )
      .nonNulls
      .take(8)
      .toList();
}
