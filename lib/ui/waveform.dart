import 'dart:math';
import 'package:flutter/material.dart';

class Waveform extends StatelessWidget {
  final List<double> values;
  final Color color;
  const Waveform(this.values, {super.key, this.color = Colors.cyanAccent});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _P(values, color), size: const Size(double.infinity, 90));
}

class _P extends CustomPainter {
  final List<double> v;
  final Color c;
  _P(this.v, this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = c
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    const maxBars = 120;
    final step = s.width / maxBars;
    final off = maxBars - v.length;
    for (var i = 0; i < v.length; i++) {
      final h = min(1.0, sqrt(v[i]) * 2.5) * s.height / 2;
      final x = (off + i) * step + step / 2;
      canvas.drawLine(Offset(x, s.height / 2 - h - 1), Offset(x, s.height / 2 + h + 1), p);
    }
  }

  @override
  bool shouldRepaint(_P o) => true;
}
