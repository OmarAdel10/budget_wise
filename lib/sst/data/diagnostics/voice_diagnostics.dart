import 'dart:convert';
import 'dart:developer' as developer;

import '../parser/voice_amount.dart';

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
  static const finances = enabled && bool.fromEnvironment('BW_VOICE_FINANCIAL');
  static const performance =
      enabled && bool.fromEnvironment('BW_VOICE_PERFORMANCE');

  static void Function(String tag, int level, String line)? platformSink;

  static VoiceTrace? session(String id) => enabled ? VoiceTrace._(id) : null;

  /// Allow only known financial vocabulary in opt-in free-text fields.
  /// Unknown words, identifier-like values and credential cues are redacted.
  static bool permitsSpeech(String source) {
    if (source.length > 600) return false;
    final normalized = source
        .toLowerCase()
        .replaceAll(RegExp('[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'[\u064b-\u065f\u0670ـ]'), '');
    if (_credentials.hasMatch(normalized) ||
        _digits.allMatches(source).length >= 13 ||
        _identifier.hasMatch(source)) {
      return false;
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
        if (++spokenDigits >= 4) return false;
      } else if (word != 'و' && !RegExp(r'^[,،.()/+-]$').hasMatch(word)) {
        spokenDigits = 0;
      }
    }
    return true;
  }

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
    r'password|passcode|\bpin\b|\bcvv\b|\bcvc\b|\botp\b|verification.?code|security.?code|one.?time|\biban\b|secret|token|api.?key|كلمه السر|باسورد|رمز|رقم سري|الرقم السري|سي في في|رقم الكارت|رقم البطاقه|كود التحقق|رمز التحقق|كود الامان|كود التاكيد|مفتاح|توكن|@',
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
        if (error != null) 'error_type': error.runtimeType.toString(),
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
