import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'audio_engine.dart';
import 'matcher.dart';
import 'phoneme_model.dart';

/// Live pipeline: mic -> VAD -> phonemes (every ~450 ms) -> words.
class LiveSession extends ChangeNotifier {
  LiveSession(this.model);
  final PhonemeModel model;
  Matcher? matcher;
  final eng = AudioEngine();
  bool running = false;
  String error = '';
  final wave = <double>[];
  String phonemes = '';
  final committed = <String>[];
  List<String> live = [];

  double _noise = 0.01;
  bool _speaking = false;
  int _silent = 0, _since = 0, _preMs = 0, _queued = 0;
  final _seg = <Float32List>[], _pre = <Float32List>[];
  final _cache = <String, String>{};
  Future<void> _chain = Future.value();

  void setMatcher(Matcher m) {
    matcher = m;
    _cache.clear();
    committed.clear();
    live = [];
    phonemes = '';
    notifyListeners();
  }

  void clear() {
    committed.clear();
    live = [];
    phonemes = '';
    notifyListeners();
  }

  Future<void> start() async {
    error = '';
    eng.onChunk = _onChunk;
    running = await eng.start();
    if (!running) error = 'Microphone permission denied';
    notifyListeners();
  }

  Future<void> stop() async {
    await eng.stop();
    running = false;
    if (_speaking) _finish();
    notifyListeners();
  }

  void _onChunk(Float32List f, double rms) {
    final ms = f.length ~/ 16;
    wave.add(rms);
    if (wave.length > 120) wave.removeAt(0);
    if (!_speaking) _noise = 0.95 * _noise + 0.05 * rms;
    final voiced = rms > max(0.012, _noise * 3);
    if (voiced) {
      if (!_speaking) {
        _speaking = true;
        _seg.addAll(_pre);
        _pre.clear();
        _preMs = 0;
        _since = 0;
      }
      _seg.add(f);
      _silent = 0;
      _since += ms;
      if (_since >= 450) {
        _since = 0;
        _submit(_snapshot(), false);
      }
    } else if (_speaking) {
      _seg.add(f);
      _silent += ms;
      if (_silent >= 500) _finish();
    } else {
      _pre.add(f);
      _preMs += ms;
      while (_preMs > 300 && _pre.length > 1) {
        _preMs -= _pre.removeAt(0).length ~/ 16;
      }
    }
    notifyListeners();
  }

  Float32List _snapshot() => AudioEngine.concat(_seg, maxSamples: 16000 * 8);

  void _finish() {
    _speaking = false;
    _silent = 0;
    final a = _snapshot();
    _seg.clear();
    _submit(a, true);
  }

  void _submit(Float32List a, bool fin) {
    if (!fin && _queued > 0) return; // drop live ticks if busy
    _queued++;
    _chain = _chain.then((_) => _run(a, fin)).whenComplete(() => _queued--);
  }

  Future<void> _run(Float32List a, bool fin) async {
    final m = matcher;
    if (a.length < 4800 || m == null) {
      if (fin) live = [];
      notifyListeners();
      return;
    }
    final groups = await model.phonemes(a);
    phonemes = groups.map((g) => g.join()).join('  ');
    final words = <String>[];
    for (final g in groups) {
      final key = g.join(' ');
      final w = _cache[key] ??= () {
        final c = m.search(g, k: 1);
        return c.isEmpty ? '' : c.first.word;
      }();
      if (w.isNotEmpty) words.add(w);
    }
    if (fin) {
      committed.addAll(words);
      live = [];
    } else {
      live = words;
    }
    notifyListeners();
  }
}
