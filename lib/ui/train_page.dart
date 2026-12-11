import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../core/audio_engine.dart';
import '../core/matcher.dart';
import '../core/phoneme_model.dart';

const ttsLocale = {'en': 'en-US', 'yo': 'yo-NG', 'fr': 'fr-FR'};

class TrainPage extends StatefulWidget {
  final PhonemeModel model;
  final Matcher matcher;
  final String lang;
  const TrainPage({super.key, required this.model, required this.matcher, required this.lang});
  @override
  State<TrainPage> createState() => _TrainState();
}

class _TrainState extends State<TrainPage> {
  List<List<String>> prompts = [];
  int i = 0, tries = 0;
  String msg = 'Tap Listen, then Record and repeat the word.';
  String heard = '';
  double dist = 0, level = 0;
  bool busy = false;
  final tts = FlutterTts();
  final eng = AudioEngine();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TrainPage o) {
    super.didUpdateWidget(o);
    if (o.lang != widget.lang) _load();
  }

  Future<void> _load() async {
    try {
      final j = jsonDecode(await rootBundle.loadString('assets/lang/${widget.lang}/prompts.json'));
      prompts = (j as List).map((e) => [e[0] as String, e[1] as String]).toList();
    } catch (_) {
      prompts = [];
    }
    i = 0;
    tries = 0;
    heard = '';
    if (mounted) setState(() {});
  }

  Future<void> _listen() async {
    try {
      await tts.setLanguage(ttsLocale[widget.lang] ?? 'en-US');
      await tts.speak(prompts[i][0]);
    } catch (_) {
      setState(() => msg = 'No offline voice for this language on this device.');
    }
  }

  void _next() {
    tries = 0;
    i = (i + 1) % prompts.length;
  }

  Future<void> _record() async {
    final expected = prompts[i][1].split(' ');
    setState(() {
      busy = true;
      msg = 'Listening…';
    });
    final audio = await eng.capture(onLevel: (l) => setState(() => level = l));
    if (audio.length < 4800) {
      setState(() {
        busy = false;
        msg = "Didn't hear anything, try again.";
      });
      return;
    }
    final groups = await widget.model.phonemes(audio, gap: 999);
    final tokens = groups.expand((g) => g).toList();
    final d = widget.matcher.plainDistance(expected, tokens);
    final p = widget.matcher.profile;
    var text = '';
    if (d <= 0.65) {
      p.learn(expected, tokens);
      text = 'Good, learned your pronunciation ✔';
      _next();
    } else {
      tries++;
      if (tries >= 3) {
        if (d < 0.85) p.learn(expected, tokens);
        text = 'Moving on.';
        _next();
      } else {
        text = 'Too different from the target, try again ($tries/3).';
      }
    }
    await p.save();
    widget.matcher.rebuild();
    if (mounted) {
      setState(() {
        busy = false;
        heard = tokens.join();
        dist = d;
        msg = text;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (prompts.isEmpty) {
      return const Center(child: Text('No prompts.json for this language yet.\nRun tools/build_language.py'));
    }
    final w = prompts[i];
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LinearProgressIndicator(value: (i + 1) / prompts.length),
        Text('Prompt ${i + 1}/${prompts.length}   •   sounds learned from ${widget.matcher.profile.samples} samples',
            style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 24),
        Center(child: Text(w[0], style: const TextStyle(fontSize: 48, fontWeight: FontWeight.bold))),
        Center(child: Text('/${w[1].replaceAll(' ', '')}/',
            style: const TextStyle(fontSize: 22, color: Colors.amberAccent, fontFamily: 'monospace'))),
        const SizedBox(height: 16),
        Center(child: Text('You said: ${heard.isEmpty ? '–' : '/$heard/'}   (distance ${dist.toStringAsFixed(2)})')),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: busy ? (level * 8).clamp(0.0, 1.0) : 0),
        const SizedBox(height: 12),
        Center(child: Text(msg)),
        const Spacer(),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: _listen, icon: const Icon(Icons.volume_up), label: const Text('Listen'))),
          const SizedBox(width: 12),
          Expanded(child: FilledButton.icon(onPressed: busy ? null : _record, icon: const Icon(Icons.mic), label: const Text('Record'))),
        ]),
        TextButton(onPressed: () => setState(_next), child: const Text('Skip')),
        TextButton(
          onPressed: () async {
            await widget.matcher.profile.reset();
            widget.matcher.rebuild();
            setState(() => msg = 'Profile reset.');
          },
          child: const Text('Reset my profile'),
        ),
      ]),
    );
  }
}
