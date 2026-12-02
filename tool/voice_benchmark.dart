// Debug-only Android target. See OFFLINE_VOICE.md.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:budget_wise/sst/data/parser/voice_parser.dart';
import 'package:budget_wise/sst/data/service/voice_input.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const init = MethodChannel('com.budget_wise/init');
  await init.invokeMethod<void>('onFlutterReady');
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
      for (final row in samples) {
        final sample = Map<String, Object?>.from(row as Map);
        final id = sample['id'] as String;
        final reference = sample['reference'] as String;
        final file = sample['file'] as String;
        if (!RegExp(r'^[a-zA-Z0-9_.-]+\.pcm$').hasMatch(file)) {
          throw FormatException('Invalid PCM basename', file);
        }
        final record = <String, Object?>{'id': id, 'reference': reference};
        final stopwatch = Stopwatch()..start();
        try {
          final bytes = await File('${input.path}/$file').readAsBytes();
          stopwatch.reset();
          final result = await VoiceInput.evaluatePcm(bytes);
          final text = result['text'] as String;
          record.addAll(result);
          record['wallMs'] = stopwatch.elapsedMilliseconds;
          record['durationSeconds'] = bytes.length / 32000;
          final normalizedText = _normalize(text);
          final normalizedReference = _normalize(reference);
          record['normalizedTranscript'] = normalizedText;
          record['normalizedReference'] = normalizedReference;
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
        } on PlatformException catch (error) {
          record['error'] = error.code;
        } on FileSystemException {
          record['error'] = 'input';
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
        final transcript = await VoiceInput.stop();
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
        await VoiceInput.start();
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

Map<String, int> _distance<T>(List<T> reference, List<T> hypothesis) {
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
  };
}
