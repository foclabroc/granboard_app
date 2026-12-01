import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dartboard.dart' show kBoardOrder;
import 'theme.dart';

/// Cible en carte de chaleur : chaque zone (o20, i20, d20, t20, b, B) est
/// colorée selon le nombre de fléchettes (bleu → jaune → rouge).
class HeatBoard extends StatelessWidget {
  final Map<String, num> zones;
  final double size;
  const HeatBoard({super.key, required this.zones, required this.size});

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: HeatBoardPainter(zones)),
      );
}

/// Couleur d'intensité 0-1 (froid → chaud).
Color heatColor(double t) {
  const stops = [
    Color(0xFF1B3A7A),
    Color(0xFF1FA7C9),
    Color(0xFF3CCB6A),
    Color(0xFFF2D43B),
    Color(0xFFFF8A2A),
    Color(0xFFE8303A),
  ];
  final x = t.clamp(0.0, 1.0) * (stops.length - 1);
  final i = x.floor().clamp(0, stops.length - 2);
  return Color.lerp(stops[i], stops[i + 1], x - i)!;
}

class HeatBoardPainter extends CustomPainter {
  final Map<String, num> zones;
  HeatBoardPainter(this.zones);

  // Même géométrie que la cible de l'appli (dartboard.dart)
  static const rDoubleIn = 0.86;
  static const rTripleOut = 0.63;
  static const rTripleIn = 0.49;
  static const rBullOut = 0.12;
  static const rBullIn = 0.055;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 * 0.84;
    final maxN = zones.entries
        .where((e) => e.key != 'm')
        .fold<num>(0, (m, e) => math.max(m, e.value));

    // Fond (contour où sont écrits les numéros)
    canvas.drawCircle(c, r / 0.84, Paint()..color = const Color(0xFF101216));

    Color fill(String key, bool dark) {
      final n = zones[key] ?? 0;
      final base = dark ? const Color(0xFF1E2128) : const Color(0xFF2A2E37);
      if (n <= 0 || maxN <= 0) return base;
      // racine : les zones peu touchées restent visibles
      final t = math.sqrt(n / maxN);
      return Color.lerp(base, heatColor(t), 0.35 + 0.65 * t)!;
    }

    void wedge(double r0, double r1, double a0, double sweep, Color col) {
      final path = Path()
        ..addArc(Rect.fromCircle(center: c, radius: r * r1), a0, sweep)
        ..arcTo(Rect.fromCircle(center: c, radius: r * r0), a0 + sweep, -sweep,
            false)
        ..close();
      canvas.drawPath(path, Paint()..color = col);
    }

    const seg = math.pi * 2 / 20;
    for (var i = 0; i < 20; i++) {
      final n = kBoardOrder[i];
      final a0 = -math.pi / 2 - seg / 2 + seg * i;
      final dark = i.isEven;
      wedge(rDoubleIn, 1, a0, seg, fill('d$n', dark));
      wedge(rTripleOut, rDoubleIn, a0, seg, fill('o$n', dark));
      wedge(rTripleIn, rTripleOut, a0, seg, fill('t$n', dark));
      wedge(rBullOut, rTripleIn, a0, seg, fill('i$n', dark));
    }
    canvas.drawCircle(c, r * rBullOut, Paint()..color = fill('b', false));
    canvas.drawCircle(c, r * rBullIn, Paint()..color = fill('B', true));

    // Fils
    final wire = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, r * 0.006);
    for (final rr in [
      1.0,
      rDoubleIn,
      rTripleOut,
      rTripleIn,
      rBullOut,
      rBullIn
    ]) {
      canvas.drawCircle(c, r * rr, wire);
    }
    for (var i = 0; i < 20; i++) {
      final a = -math.pi / 2 - seg / 2 + seg * i;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + d * (r * rBullOut), c + d * r, wire);
    }

    // Numéros
    for (var i = 0; i < 20; i++) {
      final a = -math.pi / 2 + seg * i;
      final at = c + Offset(math.cos(a), math.sin(a)) * (r * 1.1);
      final tp = TextPainter(
        text: TextSpan(
            text: '${kBoardOrder[i]}',
            style: Tv.title(math.max(8, r * 0.11), color: Colors.white)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(HeatBoardPainter old) => old.zones != zones;
}

/// Légende de la carte (froid → chaud).
class HeatLegend extends StatelessWidget {
  const HeatLegend({super.key});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('PEU', style: Tv.label(10)),
          const SizedBox(width: 6),
          Container(
            width: 90,
            height: 8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              gradient: LinearGradient(
                  colors: [for (var i = 0; i <= 5; i++) heatColor(i / 5)]),
            ),
          ),
          const SizedBox(width: 6),
          Text('SOUVENT', style: Tv.label(10)),
        ],
      );
}
