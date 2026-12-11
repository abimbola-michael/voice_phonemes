import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:onnxruntime/onnxruntime.dart';

/// wav2vec2 (xlsr-53 espeak) CTC phoneme recognizer running on ONNX Runtime.
class PhonemeModel {
  late OrtSession _s;
  late List<String> tokens;
  late int blank;
  late Map<String, int> index;
  int get vocabSize => tokens.length;

  static Future<PhonemeModel> load() async {
    OrtEnv.instance.init();
    final m = PhonemeModel();
    final bytes = (await rootBundle.load('assets/model/model.int8.onnx')).buffer.asUint8List();
    final opts = OrtSessionOptions()..setIntraOpNumThreads(4);
    m._s = OrtSession.fromBuffer(bytes, opts);
    final v = jsonDecode(await rootBundle.loadString('assets/model/vocab.json'));
    m.tokens = (v['tokens'] as List).cast<String>();
    m.blank = v['blank'] as int;
    m.index = {for (var i = 0; i < m.tokens.length; i++) m.tokens[i]: i};
    return m;
  }

  /// Returns phoneme groups. A new group starts after [gap] blank frames
  /// (~20 ms each), which acts as a cheap word-boundary detector.
  Future<List<List<String>>> phonemes(Float32List a, {int gap = 7}) async {
    double mean = 0;
    for (final v in a) {
      mean += v;
    }
    mean /= a.length;
    double varr = 0;
    for (final v in a) {
      varr += (v - mean) * (v - mean);
    }
    final std = sqrt(varr / a.length + 1e-7);
    final x = Float32List(a.length);
    for (var i = 0; i < a.length; i++) {
      x[i] = (a[i] - mean) / std;
    }
    final input = OrtValueTensor.createTensorWithDataList(x, [1, x.length]);
    final ro = OrtRunOptions();
    final out = await _s.runAsync(ro, {'input_values': input});
    input.release();
    ro.release();
    if (out == null || out.isEmpty) return [];
    final frames = (out[0]!.value as List).first as List;
    final groups = <List<String>>[];
    var cur = <String>[];
    int prev = -1, run = 0;
    for (final fr in frames) {
      final row = fr as List;
      var best = 0;
      num bv = row[0] as num;
      for (var k = 1; k < row.length; k++) {
        final v = row[k] as num;
        if (v > bv) {
          bv = v;
          best = k;
        }
      }
      if (best == blank) {
        run++;
        continue;
      }
      if (best == prev && run == 0) continue;
      if (cur.isNotEmpty && run >= gap) {
        groups.add(cur);
        cur = [];
      }
      final t = tokens[best];
      if (t == '|' || t == ' ') {
        if (cur.isNotEmpty) groups.add(cur);
        cur = [];
      } else if (!t.startsWith('<')) {
        cur.add(t);
      }
      prev = best;
      run = 0;
    }
    if (cur.isNotEmpty) groups.add(cur);
    for (final o in out) {
      o?.release();
    }
    return groups;
  }
}
