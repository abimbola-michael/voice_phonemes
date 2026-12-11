import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:record/record.dart';

/// 16 kHz mono mic stream with platform noise suppression.
class AudioEngine {
  final _rec = AudioRecorder();
  StreamSubscription<Uint8List>? _sub;
  Uint8List? _rem;
  void Function(Float32List chunk, double rms)? onChunk;

  Future<bool> start() async {
    if (!await _rec.hasPermission()) return false;
    final s = await _rec.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: 16000,
      numChannels: 1,
      noiseSuppress: true,
      autoGain: true,
      echoCancel: true,
    ));
    _sub = s.listen(_onBytes);
    return true;
  }

  void _onBytes(Uint8List b) {
    var d = b;
    if (_rem != null) {
      d = Uint8List.fromList([..._rem!, ...b]);
      _rem = null;
    }
    final n = d.length ~/ 2;
    if (d.length.isOdd) _rem = Uint8List.fromList([d.last]);
    final bd = ByteData.sublistView(d);
    final f = Float32List(n);
    double sum = 0;
    for (var i = 0; i < n; i++) {
      final v = bd.getInt16(i * 2, Endian.little) / 32768.0;
      f[i] = v;
      sum += v * v;
    }
    onChunk?.call(f, n == 0 ? 0 : sqrt(sum / n));
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    if (await _rec.isRecording()) await _rec.stop();
  }

  /// Records one utterance: waits for speech, stops after 500 ms of silence.
  Future<Float32List> capture({int maxMs = 5000, void Function(double)? onLevel}) async {
    final done = Completer<Float32List>();
    final buf = <Float32List>[];
    var noise = 0.01, ms = 0, silent = 0;
    var spoke = false;
    onChunk = (f, rms) {
      buf.add(f);
      ms += f.length ~/ 16;
      onLevel?.call(rms);
      if (!spoke) noise = 0.9 * noise + 0.1 * rms;
      final voiced = rms > max(0.015, noise * 3);
      if (voiced) {
        spoke = true;
        silent = 0;
      } else if (spoke) {
        silent += f.length ~/ 16;
      }
      if ((spoke && silent >= 500) || ms >= maxMs) {
        if (!done.isCompleted) done.complete(concat(buf));
      }
    };
    if (!await start()) return Float32List(0);
    final r = await done.future;
    await stop();
    return r;
  }

  static Float32List concat(List<Float32List> l, {int maxSamples = 1 << 30}) {
    var n = l.fold<int>(0, (a, b) => a + b.length);
    final out = Float32List(min(n, maxSamples));
    var skip = n - out.length, o = 0;
    for (final c in l) {
      if (skip >= c.length) {
        skip -= c.length;
        continue;
      }
      out.setRange(o, o + c.length - skip, c, skip);
      o += c.length - skip;
      skip = 0;
    }
    return out;
  }
}
