import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../diagnostics/voice_diagnostics.dart';

/// Android owns the microphone, PCM buffer, model and worker threads.
abstract final class VoiceInput {
  static const _channel = MethodChannel('com.budget_wise/voice');
  static final _pendingLogs = <Map<String, Object>>[];
  static Timer? _flushTimer;

  static Future<void> initializeDiagnostics() async {
    if (!VoiceDiagnostics.enabled) return;
    final trace = VoiceDiagnostics.session('startup');
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      trace?.event(
        'Voice',
        'startup.unavailable',
        fields: () => {
          'platform': defaultTargetPlatform.name,
          'build_mode': 'debug',
        },
      );
      return;
    }
    try {
      await _channel.invokeMethod<void>('configureDiagnostics', {
        'performance': VoiceDiagnostics.performance,
        'transcripts': VoiceDiagnostics.transcripts,
        'financial': VoiceDiagnostics.finances,
        'verbose_parser': VoiceDiagnostics.verbose,
      });
      VoiceDiagnostics.platformSink = _queueLog;
      trace?.event('Voice', 'bridge.ready');
    } on Object catch (error, stack) {
      trace?.event(
        'Voice',
        'bridge.failed',
        level: VoiceLogLevel.error,
        error: error,
        stack: stack,
        reason: 'diagnostic_bridge_unavailable',
      );
    }
  }

  static void _queueLog(String tag, int level, String line) {
    var bounded = line;
    if (utf8.encode(line).length > 3600) {
      final original = jsonDecode(line) as Map;
      bounded = jsonEncode({
        'timestamp': original['timestamp'],
        'severity': original['severity'],
        'component': original['component'],
        'event': 'diagnostic.payload_omitted',
        'session': original['session'],
        'original_event': original['event'],
        'operation': original['operation'],
      });
    }
    _pendingLogs.add({'tag': tag, 'level': level, 'line': bounded});
    if (_pendingLogs.length >= 64) {
      _flushLogs();
    } else {
      _flushTimer ??= Timer(const Duration(milliseconds: 100), _flushLogs);
    }
  }

  static void _flushLogs() {
    _flushTimer?.cancel();
    _flushTimer = null;
    final batch = List.of(_pendingLogs);
    _pendingLogs.clear();
    unawaited(
      _channel
          .invokeMethod<void>('diagnosticLogs', batch)
          .catchError((Object _) {}),
    );
  }

  static Future<void> start([VoiceTrace? trace]) =>
      _channel.invokeMethod<void>('start', trace?.id);
  static Future<void> cancel([VoiceTrace? trace]) =>
      _channel.invokeMethod<void>('cancel', trace?.id);

  static Future<double> level() async =>
      (await _channel.invokeMethod<double>('level')) ?? 0;

  static Future<Map<String, Object?>> stop([VoiceTrace? trace]) async =>
      (await _channel.invokeMapMethod<String, Object?>('stop', trace?.id)) ??
      const {};

  static Future<Map<String, Object?>> evaluatePcm(
    Uint8List littleEndianPcm, [
    VoiceTrace? trace,
  ]) async => (await _channel.invokeMapMethod<String, Object?>('evaluatePcm', {
    'pcm': littleEndianPcm,
    'session': trace?.id,
  }))!;
}
