import 'package:flutter/services.dart';

/// Android owns the microphone, PCM buffer, model and worker threads.
abstract final class VoiceInput {
  static const _channel = MethodChannel('com.budget_wise/voice');

  static Future<void> start() => _channel.invokeMethod<void>('start');
  static Future<void> cancel() => _channel.invokeMethod<void>('cancel');

  static Future<double> level() async =>
      (await _channel.invokeMethod<double>('level')) ?? 0;

  static Future<String> stop() async {
    final result = await _channel.invokeMapMethod<String, Object?>('stop');
    return (result?['text'] as String?) ?? '';
  }

  static Future<Map<String, Object?>> evaluatePcm(
    Uint8List littleEndianPcm,
  ) async => (await _channel.invokeMapMethod<String, Object?>(
    'evaluatePcm',
    littleEndianPcm,
  ))!;
}
