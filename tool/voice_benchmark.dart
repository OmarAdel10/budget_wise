// Debug-only Android target. See OFFLINE_VOICE.md.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:budget_wise/sst/data/parser/voice_amount.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:budget_wise/sst/data/diagnostics/voice_diagnostics.dart';
import 'package:budget_wise/sst/data/parser/voice_parser.dart';
import 'package:uuid/uuid.dart';
import 'package:budget_wise/sst/data/service/voice_input.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const init = MethodChannel('com.budget_wise/init');
  await init.invokeMethod<void>('onFlutterReady');
  await VoiceInput.initializeDiagnostics();
  runApp(const MaterialApp(home: _Benchmark()));
}

class _Benchmark extends StatefulWidget {
  const _Benchmark();

  @override
  State<_Benchmark> createState() => _BenchmarkState();
}

class _BenchmarkState extends State<_Benchmark> {
  String _status = 'Looking for benchmark manifest…';
  bool _recording = false;
  bool _running = false;
  VoiceTrace? _microphoneTrace;
  String? _microphoneSession;

  @override
  void initState() {
    super.initState();
    _evaluate();
  }

  Future<void> _evaluate() async {
    setState(() => _running = true);
    try {
      final support = await getApplicationSupportDirectory();
      final input = Directory('${support.path}/voice-input');
      final manifest = File('${input.path}/manifest.json');
      if (!await manifest.exists()) {
        if (mounted) {
          setState(() => _status = 'Ready for a microphone smoke check.');
        }
        return;
      }
      final samples =
          jsonDecode(await manifest.readAsString()) as List<dynamic>;
      final results = <Map<String, Object?>>[];
      final runTrace = VoiceDiagnostics.session(
        'benchmark-${const Uuid().v4()}',
      );
      runTrace?.event(
        'Benchmark',
        'run.started',
        fields: () => {'samples': samples.length},
      );
      for (final row in samples) {
        final sample = Map<String, Object?>.from(row as Map);
        final id = sample['id'] as String;
        final reference = sample['reference'] as String;
        final file = sample['file'] as String;
        if (!RegExp(r'^[a-zA-Z0-9_.-]+\.pcm$').hasMatch(file)) {
          throw FormatException('Invalid PCM basename', file);
        }
        final trace = VoiceDiagnostics.session('sample-${const Uuid().v4()}');
        final record = <String, Object?>{
          'id': id,
          if (VoiceDiagnostics.transcripts)
            'reference': _safeBenchmarkSpeech(reference),
        };
        trace?.event(
          'Benchmark',
          'sample.started',
          operation: runTrace?.id,
          fields: () => {'sample_index': results.length},
        );
        final stopwatch = Stopwatch()..start();
        try {
          final bytes = await File('${input.path}/$file').readAsBytes();
          stopwatch.reset();
          final result = await VoiceInput.evaluatePcm(bytes, trace);
          final text = result['text'] as String;
          record.addAll(
            Map.of(result)
              ..remove('text')
              ..remove('rawText'),
          );
          record['empty'] = text.trim().isEmpty;
          if (VoiceDiagnostics.transcripts) {
            record['text'] = _safeBenchmarkSpeech(text);
            record['rawText'] = _safeBenchmarkSpeech(
              result['rawText'] as String? ?? text,
            );
          }
          record['wallMs'] = stopwatch.elapsedMilliseconds;
          record['durationSeconds'] = bytes.length / 32000;
          final originalPrediction = result['rawText'] as String? ?? text;
          final normalizedText = _normalize(text);
          final normalizedReference = _normalize(reference);
          record['repeatedTrigram'] = _hasRepeatedTrigram(normalizedText);
          if (VoiceDiagnostics.transcripts) {
            record['normalizedTranscript'] =
                VoiceDiagnostics.permitsSpeech(originalPrediction)
                ? _safeBenchmarkSpeech(normalizedText)
                : '[redacted]';
            record['normalizedReference'] =
                VoiceDiagnostics.permitsSpeech(reference)
                ? _safeBenchmarkSpeech(normalizedReference)
                : '[redacted]';
          }
          record['scores'] = {
            'rawWords': _distance(_words(reference), _words(text)),
            'rawChars': _distance(_characters(reference), _characters(text)),
            'normalizedWords': _distance(
              _words(normalizedReference),
              _words(normalizedText),
            ),
            'normalizedChars': _distance(
              _characters(normalizedReference),
              _characters(normalizedText),
            ),
          };
          final comparison = _compareFinancial(reference, text);
          if (comparison != null) record['financialComparison'] = comparison;
          trace?.event(
            'Benchmark',
            'sample.measured',
            operation: runTrace?.id,
            fields: () => {
              'sample_index': results.length,
              'empty': record['empty'],
              'scores': record['scores'],
              'financial_comparison': comparison,
              if (VoiceDiagnostics.performance) 'wall_ms': record['wallMs'],
              if (VoiceDiagnostics.transcripts) ...{
                'reference': record['reference'],
                'raw_prediction': record['rawText'],
                'normalized_reference': record['normalizedReference'],
                'normalized_prediction': record['normalizedTranscript'],
              },
            },
          );
        } on PlatformException catch (error, stack) {
          record['error'] = error.code;
          trace?.event(
            'Benchmark',
            'sample.failed',
            level: VoiceLogLevel.error,
            error: error,
            stack: stack,
            reason: 'device_inference_failed',
          );
        } on FileSystemException catch (error, stack) {
          record['error'] = 'input';
          trace?.event(
            'Benchmark',
            'sample.failed',
            level: VoiceLogLevel.error,
            error: error,
            stack: stack,
            reason: 'local_pcm_read_failed',
          );
        }
        results.add(record);
      }
      final report = {
        'model': 'Moonshine Tiny Streaming Arabic',
        'revision': 'quantized_26_08_24',
        'runtime': 'ai.moonshine:moonshine-voice:0.1.6',
        'inference': 'transcribeWithoutStreaming; 16000 Hz mono PCM16 / 32768',
        'samples': results,
      };
      await File('${support.path}/voice-benchmark.json').writeAsString(
        const JsonEncoder.withIndent('  ').convert(report),
        flush: true,
      );
      runTrace?.event(
        'Benchmark',
        'run.completed',
        fields: () => {
          'samples': results.length,
          'errors': results.where((row) => row.containsKey('error')).length,
        },
      );
      if (mounted) {
        setState(() => _status = 'Wrote ${results.length} benchmark rows.');
      }
    } on Object {
      if (mounted) {
        setState(() => _status = 'Benchmark input or output failed.');
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _toggleMicrophone() async {
    setState(() => _running = true);
    try {
      if (_recording) {
        final result = await VoiceInput.stop(_microphoneSession!);
        final transcript = result['text'] as String? ?? '';
        _microphoneTrace?.event(
          'Benchmark',
          'microphone.completed',
          fields: () => {
            'empty': transcript.isEmpty,
            if (VoiceDiagnostics.transcripts)
              'raw_prediction': _safeBenchmarkSpeech(
                result['rawText'] as String? ?? transcript,
              ),
          },
        );
        if (mounted) {
          setState(
            () => _status = transcript.isEmpty ? 'No speech.' : transcript,
          );
        }
      } else {
        if (!(await Permission.microphone.request()).isGranted) {
          if (mounted) setState(() => _status = 'Microphone denied.');
          return;
        }
        final sessionId = const Uuid().v4();
        _microphoneSession = sessionId;
        _microphoneTrace = VoiceDiagnostics.session(sessionId);
        await VoiceInput.start(sessionId);
        if (mounted) setState(() => _status = 'Recording…');
      }
      if (mounted) setState(() => _recording = !_recording);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _recording = false;
          _status = error.code;
        });
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('BudgetWise voice diagnostics')),
    body: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(_status),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _running ? null : _toggleMicrophone,
            child: Text(_recording ? 'Stop recording' : 'Start recording'),
          ),
          TextButton(
            onPressed: _running || _recording ? null : _evaluate,
            child: const Text('Run benchmark'),
          ),
        ],
      ),
    ),
  );
}

String _safeBenchmarkSpeech(String text) => VoiceDiagnostics.safeSpeech(
  text,
  includeAmounts: VoiceDiagnostics.finances,
);

bool _hasRepeatedTrigram(String text) {
  final words = _words(text);
  for (var i = 0; i + 8 < words.length; i++) {
    if (Iterable<int>.generate(3).every(
      (j) =>
          words[i + j] == words[i + j + 3] && words[i + j] == words[i + j + 6],
    )) {
      return true;
    }
  }
  return false;
}

/// Agreement with the deterministic parser applied to both transcripts.
/// Reference transcript fields serve as the comparison source, not labels.
Map<String, Object?>? _compareFinancial(String reference, String text) {
  final date = DateTime(2026, 1, 1);
  final expected = parseVoiceTransactions(reference, now: date).drafts;
  if (expected.isEmpty || expected.any((draft) => draft.amount == null)) {
    return null;
  }
  final actual = parseVoiceTransactions(text, now: date).drafts;
  final sameCount = expected.length == actual.length;
  bool matches<T>(T Function(VoiceDraft) field) =>
      sameCount &&
      expected.indexed.every(
        (entry) => field(entry.$2) == field(actual[entry.$1]),
      );
  return {
    'basis': 'parser_applied_to_reference_and_prediction',
    'amounts_match': matches((draft) {
      final amount = draft.amount;
      if (amount == null) return null;
      var coefficient = amount.coefficient;
      var decimals = amount.decimals;
      while (decimals > 0 && coefficient % 10 == 0) {
        coefficient ~/= 10;
        decimals--;
      }
      return (coefficient, decimals);
    }),
    'currencies_match': expected.any((d) => d.currency != null)
        ? matches((draft) => draft.currency)
        : null,
    'transaction_types_match': matches((draft) => draft.income),
  };
}

String _normalize(String text) => normalizeVoiceText(
  text.replaceAllMapped(
    RegExp(r'([0-9٠-٩۰-۹])([.,٫٬])(?=[0-9٠-٩۰-۹])'),
    (match) => '${match[1]}${match[2] == "." || match[2] == "٫" ? "٫" : "٬"}',
  ),
);

List<String> _words(String text) =>
    text.trim().split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();

List<int> _characters(String text) => _words(text).join().runes.toList();

typedef _Edits = ({int sub, int ins, int del});

int _cost(_Edits edits) => edits.sub + edits.ins + edits.del;

Map<String, num?> _distance<T>(List<T> reference, List<T> hypothesis) {
  var previous = List<_Edits>.generate(
    hypothesis.length + 1,
    (i) => (sub: 0, ins: i, del: 0),
  );
  for (var i = 1; i <= reference.length; i++) {
    final current = <_Edits>[(sub: 0, ins: 0, del: i)];
    for (var j = 1; j <= hypothesis.length; j++) {
      if (reference[i - 1] == hypothesis[j - 1]) {
        current.add(previous[j - 1]);
        continue;
      }
      final sub = previous[j - 1];
      final ins = current[j - 1];
      final del = previous[j];
      final least = math.min(_cost(sub), math.min(_cost(ins), _cost(del)));
      current.add(switch (least) {
        _ when least == _cost(sub) => (
          sub: sub.sub + 1,
          ins: sub.ins,
          del: sub.del,
        ),
        _ when least == _cost(del) => (
          sub: del.sub,
          ins: del.ins,
          del: del.del + 1,
        ),
        _ => (sub: ins.sub, ins: ins.ins + 1, del: ins.del),
      });
    }
    previous = current;
  }
  final edits = previous.last;
  return {
    'reference': reference.length,
    'substitutions': edits.sub,
    'insertions': edits.ins,
    'deletions': edits.del,
    'error_rate': reference.isEmpty ? null : _cost(edits) / reference.length,
  };
}
