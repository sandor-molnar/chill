import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../model/session.dart';
import 'theme.dart';

/// Időzítő: tárcsa, gyors beállítások, leúsztatás hossza. A lámpafényes ív a leúsztatás.
class TimerScreen extends StatefulWidget {
  final TimerConfig initial;
  const TimerScreen({super.key, required this.initial});
  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  late int? minutes = widget.initial.minutes;
  late double fade = widget.initial.fadeOutSec.toDouble();
  static const presets = [15, 30, 45, 60, 90];
  static const maxMinutes = 180;

  void _dragTo(Offset local, Size size) {
    final c = size.center(Offset.zero);
    var a = math.atan2(local.dx - c.dx, -(local.dy - c.dy)); // 0 = fent, óramutató szerint
    if (a < 0) a += 2 * math.pi;
    final m = ((a / (2 * math.pi)) * maxMinutes / 5).round() * 5;
    setState(() => minutes = m.clamp(5, maxMinutes));
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final m = minutes;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Időzítő', style: tt.headlineMedium),
            const SizedBox(height: 16),
            Center(
              child: SizedBox(
                width: 240,
                height: 240,
                child: LayoutBuilder(
                  builder: (context, box) => GestureDetector(
                    onPanDown: (d) => _dragTo(d.localPosition, box.biggest),
                    onPanUpdate: (d) => _dragTo(d.localPosition, box.biggest),
                    child: CustomPaint(
                      painter: _Dial(m == null ? 1 : m / maxMinutes, m == null ? 0 : (fade / 60) / maxMinutes),
                      child: Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(m == null ? '∞' : fmtDuration(Duration(minutes: m)),
                              style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w300, fontFeatures: [FontFeature.tabularFigures()])),
                          Text(m == null ? 'nem kapcsol ki' : 'kikapcsol ${fmtClock(DateTime.now().add(Duration(minutes: m)))}-kor', style: tt.bodySmall),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              for (final p in [...presets, null])
                ChoiceChip(
                  label: Text(p == null ? '∞' : '$p'),
                  selected: minutes == p,
                  showCheckmark: false,
                  selectedColor: C.moon,
                  backgroundColor: C.surf,
                  side: BorderSide.none,
                  labelStyle: TextStyle(color: minutes == p ? C.bg : C.fg, fontWeight: FontWeight.w600),
                  onSelected: (_) => setState(() => minutes = p),
                ),
            ]),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 4),
              decoration: BoxDecoration(color: C.surf, borderRadius: BorderRadius.circular(16)),
              child: Column(children: [
                Row(children: [const Text('Leúsztatás a végén'), const Spacer(), Text('${fade.round()} mp', style: tt.bodySmall), const SizedBox(width: 8)]),
                Slider(value: fade, min: 5, max: 60, divisions: 11, onChanged: (v) => setState(() => fade = v)),
              ]),
            ),
            const Spacer(),
            FilledButton(onPressed: () => Navigator.pop(context, TimerConfig(minutes: minutes, fadeOutSec: fade.round())), child: const Text('Beállítás')),
          ]),
        ),
      ),
    );
  }
}

class _Dial extends CustomPainter {
  final double frac, fadeFrac;
  _Dial(this.frac, this.fadeFrac);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2 - 10;
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: r);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, p..color = C.surf2);
    final sweep = 2 * math.pi * frac.clamp(0.0, 1.0);
    canvas.drawArc(rect, -math.pi / 2, sweep, false, p..color = C.moon);
    if (fadeFrac > 0) {
      final fs = 2 * math.pi * fadeFrac.clamp(0.0, frac);
      canvas.drawArc(rect, -math.pi / 2 + sweep - math.max(fs, 0.04), math.max(fs, 0.04), false, p..color = C.lamp.withValues(alpha: 0.9));
    }
  }

  @override
  bool shouldRepaint(_Dial old) => old.frac != frac || old.fadeFrac != fadeFrac;
}
