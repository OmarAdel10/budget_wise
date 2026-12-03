import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../diagnostics/voice_diagnostics.dart';

/// Android owns the microphone, PCM buffer, model and worker threads.
abstract final class VoiceInput {
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _channel = MethodChannel('com.budget_wise/voice');
  static final _pendingLogs = <Map<String, Object>>[];
  static Timer? _flushTimer;
  static bool _forwarding = false;
  static int _failedBatches = 0;
  static int _droppedEvents = 0;
  static final _forwardingClock = Stopwatch()..start();
  static int? _lastForwardingReport;

  static Future<void> initializeDiagnostics() async {
    if (!VoiceDiagnostics.enabled) return;
    final trace = VoiceDiagnostics.session('startup');
    if (!isSupported) {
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
        'raw_transcripts': VoiceDiagnostics.rawTranscripts,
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
    if (_pendingLogs.length >= 128) {
      _reportDrop('forwarding_queue_full', events: 1);
      return;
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
    if (_forwarding || _pendingLogs.isEmpty) return;
    final batch = List.of(_pendingLogs);
    _pendingLogs.clear();
    _forwarding = true;
    unawaited(_forward(batch));
  }

  static Future<void> _forward(List<Map<String, Object>> batch) async {
    try {
      await _channel
          .invokeMethod<void>('diagnosticLogs', batch)
          .timeout(const Duration(seconds: 2));
    } on Object catch (error) {
      _failedBatches++;
      _reportDrop(
        error is TimeoutException
            ? 'forwarding_timeout'
            : 'platform_delivery_failed',
        events: batch.length,
      );
    } finally {
      _forwarding = false;
      _flushLogs();
    }
  }

  static void _reportDrop(String reason, {required int events}) {
    _droppedEvents += events;
    final elapsed = _forwardingClock.elapsedMilliseconds;
    final previous = _lastForwardingReport;
    if (previous != null && elapsed - previous < 10000) return;
    _lastForwardingReport = elapsed;
    developer.log(
      jsonEncode({
        'event': 'diagnostic.forwarding_failed',
        'reason': reason,
        'failed_batches': _failedBatches,
        'dropped_events': _droppedEvents,
      }),
      name: 'BW.Voice',
      level: 900,
    );
  }

  static Future<void> start(String sessionId) =>
      _channel.invokeMethod<void>('start', sessionId);
  static Future<void> cancel(String sessionId) =>
      _channel.invokeMethod<void>('cancel', sessionId);

  static Future<double> level() async =>
      (await _channel.invokeMethod<double>('level')) ?? 0;

  static Future<Map<String, Object?>> stop(String sessionId) async =>
      (await _channel.invokeMapMethod<String, Object?>('stop', sessionId)) ??
      const {};

  static Future<Map<String, Object?>> evaluatePcm(
    Uint8List littleEndianPcm, [
    VoiceTrace? trace,
  ]) async => (await _channel.invokeMapMethod<String, Object?>('evaluatePcm', {
    'pcm': littleEndianPcm,
    'session': trace?.id,
  }))!;
}
