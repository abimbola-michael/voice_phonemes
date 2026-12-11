import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class Cand {
  final String word;
  final double score;
  Cand(this.word, this.score);
}

class _Entry {
  final String word;
  final Int32List ph;
  _Entry(this.word, this.ph);
}

List<(String, String?)> align(List<String> a, List<String> b) {
  final n = a.length, m = b.length;
  final d = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = 0; i <= n; i++) {
    d[i][0] = i;
  }
  for (var j = 0; j <= m; j++) {
    d[0][j] = j;
  }
  for (var i = 1; i <= n; i++) {
    for (var j = 1; j <= m; j++) {
      d[i][j] = min(min(d[i - 1][j] + 1, d[i][j - 1] + 1),
          d[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
    }
  }
  var i = n, j = m;
  final out = <(String, String?)>[];
  while (i > 0 && j > 0) {
    if (d[i][j] == d[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)) {
      out.add((a[i - 1], b[j - 1]));
      i--;
      j--;
    } else if (d[i][j] == d[i - 1][j] + 1) {
      out.add((a[i - 1], null));
      i--;
    } else {
      j--;
    }
  }
  while (i > 0) {
    out.add((a[i - 1], null));
    i--;
  }
  return out;
}

/// Per-user, per-language accent profile: how this user realises each sound.
class Profile {
  final String lang;
  final Map<String, Map<String, int>> counts = {};
  int samples = 0;
  Profile(this.lang);

  static Future<File> _file(String lang) async =>
      File('${(await getApplicationSupportDirectory()).path}/$lang.profile.json');

  static Future<Profile> load(String lang) async {
    final p = Profile(lang);
    final f = await _file(lang);
    if (await f.exists()) {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      p.samples = j['samples'] ?? 0;
      (j['counts'] as Map<String, dynamic>).forEach((e, m) {
        p.counts[e] = (m as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int));
      });
    }
    return p;
  }

  Future<void> save() async =>
      (await _file(lang)).writeAsString(jsonEncode({'samples': samples, 'counts': counts}));

  Future<void> reset() async {
    counts.clear();
    samples = 0;
    await save();
  }

  void learn(List<String> expected, List<String> heard) {
    for (final (e, h) in align(expected, heard)) {
      if (h == null) continue;
      counts.putIfAbsent(e, () => {}).update(h, (c) => c + 1, ifAbsent: () => 1);
    }
    samples++;
  }
}

class Matcher {
  final Map<String, int> index;
  final int V;
  final List<_Entry> _entries = [];
  late Profile profile;
  late Float32List _cost;
  late final Float32List _plain = () {
    final p = Float32List(V * V)..fillRange(0, V * V, 1.0);
    for (var i = 0; i < V; i++) {
      p[i * V + i] = 0;
    }
    return p;
  }();
  final _r1 = Float32List(130), _r2 = Float32List(130);
  Matcher._(this.index, this.V);

  int get size => _entries.length;

  static Future<Matcher> load(String lang, Map<String, int> index, int v) async {
    final m = Matcher._(index, v);
    final j = jsonDecode(await rootBundle.loadString('assets/lang/$lang/lexicon.json'));
    for (final w in j['words']) {
      final ids = (w[1] as String).split(' ').map((t) => index[t]).whereType<int>().toList();
      if (ids.isEmpty || ids.length > 60) continue;
      m._entries.add(_Entry(w[0] as String, Int32List.fromList(ids)));
    }
    m.profile = await Profile.load(lang);
    m.rebuild();
    return m;
  }

  /// Rebuild substitution costs from the profile: sounds the user habitually
  /// swaps become cheap (down to 0.15).
  void rebuild() {
    _cost = Float32List.fromList(_plain);
    profile.counts.forEach((e, m) {
      final ei = index[e];
      if (ei == null) return;
      final tot = m.values.fold<int>(0, (a, b) => a + b);
      m.forEach((h, c) {
        final hi = index[h];
        if (hi == null || hi == ei) return;
        _cost[ei * V + hi] = 1.0 - 0.85 * (c / tot);
      });
    });
  }

  double _dist(Int32List a, Int32List b, Float32List c, double limit) {
    final n = a.length, m = b.length;
    var prev = _r1, cur = _r2;
    for (var j = 0; j <= m; j++) {
      prev[j] = j.toDouble();
    }
    for (var i = 1; i <= n; i++) {
      cur[0] = i.toDouble();
      var mn = cur[0];
      final ai = a[i - 1];
      for (var j = 1; j <= m; j++) {
        final bj = b[j - 1];
        final s = bj < 0 ? 1.0 : c[ai * V + bj];
        var v = prev[j - 1] + s;
        final d1 = prev[j] + 1;
        if (d1 < v) v = d1;
        final d2 = cur[j - 1] + 1;
        if (d2 < v) v = d2;
        cur[j] = v;
        if (v < mn) mn = v;
      }
      if (mn > limit) return double.infinity;
      final t = prev;
      prev = cur;
      cur = t;
    }
    return prev[m];
  }

  /// Closest dictionary words to a heard phoneme sequence (best first).
  List<Cand> search(List<String> heard, {int k = 5}) {
    final h = Int32List.fromList(heard.take(60).map((t) => index[t] ?? -1).toList());
    final n = h.length;
    if (n == 0) return [];
    final top = <Cand>[];
    var worst = double.infinity;
    for (var r = 0; r < _entries.length; r++) {
      final e = _entries[r];
      final m = e.ph.length;
      if ((m - n).abs() > max(2, n * 0.5)) continue;
      final norm = max(m, n).toDouble();
      final d = _dist(e.ph, h, _cost, worst.isFinite ? worst * norm : double.infinity);
      if (d.isInfinite) continue;
      final s = d / norm + 0.03 * r / _entries.length; // tiny frequency-rank bias
      if (top.length < k || s < worst) {
        top.add(Cand(e.word, s));
        top.sort((a, b) => a.score.compareTo(b.score));
        if (top.length > k) top.removeLast();
        if (top.length == k) worst = top.last.score;
      }
    }
    return top;
  }

  /// Un-personalised normalised distance, used to verify training attempts.
  double plainDistance(List<String> expected, List<String> heard) {
    final a = Int32List.fromList(expected.map((t) => index[t]).whereType<int>().toList());
    final b = Int32List.fromList(heard.take(60).map((t) => index[t] ?? -1).toList());
    if (a.isEmpty) return 9;
    return _dist(a, b, _plain, double.infinity) / max(max(a.length, b.length), 1);
  }
}
