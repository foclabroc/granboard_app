// Casse-mur : mur de briques (rangées décalées) sur un fond illustré ;
// chaque fléchette lance un boulet vers la case visée, les briques cassées
// volent en éclats (poussière, secousse), le fer fait « CLANG », les
// explosifs flashent.

import 'dart:math';

import 'package:flutter/material.dart';

import '../../game/practice.dart';
import '../theme.dart';
import 'common.dart';

class WallScene extends StatefulWidget {
  final PracticeGame game;
  final Color Function(int) colorOf;
  const WallScene({super.key, required this.game, required this.colorOf});
  @override
  State<WallScene> createState() => _WallSceneState();
}

class _WallSceneState extends State<WallScene>
    with TickerProviderStateMixin, ArcadeEvents {
  @override
  PracticeGame get game => widget.game;
  final _pops = GlobalKey<PopLayerState>();

  /// Tir en cours : vol du boulet (0-0,22) puis éclats.
  late final AnimationController _shot = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500));
  Map<String, dynamic>? _ev;

  @override
  void onEvent(Map<String, dynamic> e) {
    if (e['type'] != 'hit') return;
    _ev = e;
    _shot.forward(from: 0);
    final p = e['p'] as int? ?? game.current;
    final pts = e['pts'] as int? ?? 0;
    final pos = _cellOffset(e['c'] as int? ?? 0);
    final pops = _pops.currentState;
    Future.delayed(const Duration(milliseconds: 330), () {
      if (!mounted) return;
      if (e['clear'] == true) {
        pops?.add(Pop(
            'MUR DÉTRUIT !', const Color(0xFFFFD34F), const Offset(.5, .42),
            size: 50));
      } else if ((e['booms'] as List?)?.isNotEmpty ?? false) {
        pops?.add(Pop('BOUM !', const Color(0xFFFF7A2A), pos, size: 44));
      } else if (pts == 0 && ((e['cracked'] as List?)?.isNotEmpty ?? false)) {
        pops?.add(Pop('CLANG !', const Color(0xFFB9C6D6), pos, size: 34));
      }
      if (pts > 0) {
        pops?.add(Pop('+$pts', widget.colorOf(p), pos + const Offset(0, -.1),
            size: 30));
      }
    });
  }

  /// Centre d'une case, en fraction de la scène (pour les textes).
  Offset _cellOffset(int i) {
    final x = i % kWallCols, y = i ~/ kWallCols;
    return Offset(
        _WallPainter.left +
            (x + .5 + (y.isOdd ? .5 : 0)) /
                (kWallCols + .5) *
                _WallPainter.width,
        _WallPainter.top + (y + .5) / kWallRows * _WallPainter.height);
  }

  @override
  void dispose() {
    _shot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    checkEvent();
    final g = game;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(children: [
        const ArcadeBackdrop('wall', veil: .25),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _shot,
            builder: (context, _) => CustomPaint(
              painter: _WallPainter(
                wall: wallState(g),
                ev: _shot.isAnimating ? _ev : null,
                t: _shot.value,
                color: widget.colorOf(g.current),
                round: g.round,
                rounds: g.roundLimit ?? 5,
                darts: g.currentTurn.darts.length,
                lite: Perf.lite,
              ),
            ),
          ),
        ),
        Positioned(
            left: 6,
            right: 6,
            bottom: 6,
            child: ScoreStrip(game: g, colorOf: widget.colorOf, sub: g.infoOf)),
        Positioned.fill(child: PopLayer(key: _pops)),
      ]),
    );
  }
}

class _WallPainter extends CustomPainter {
  /// Rectangle du mur dans la scène (fractions).
  static const left = .14, top = .13, width = .72, height = .6;

  final List<int> wall;
  final Map<String, dynamic>? ev;
  final double t;
  final Color color;
  final int round, rounds, darts;
  final bool lite;
  _WallPainter(
      {required this.wall,
      required this.ev,
      required this.t,
      required this.color,
      required this.round,
      required this.rounds,
      required this.darts,
      required this.lite});

  static const _fly = .22; // fin du vol du boulet

  @override
  void paint(Canvas c, Size s) {
    final broken = ((ev?['broken'] as List?) ?? const []).cast<int>();
    final cracked = ((ev?['cracked'] as List?) ?? const []).cast<int>();
    final booms = ((ev?['booms'] as List?) ?? const []).cast<int>();
    final impact = ev != null && t >= _fly;
    final after = ev == null ? 0.0 : ((t - _fly) / (1 - _fly)).clamp(0.0, 1.0);

    // secousse à l'impact
    c.save();
    if (impact && after < .35) {
      final k = (1 - after / .35) * (booms.isNotEmpty ? 10 : 5);
      c.translate(sin(after * 90) * k, cos(after * 70) * k * .6);
    }

    final wx = s.width * left, wy = s.height * top;
    final ww = s.width * width, wh = s.height * height;
    final bw = ww / (kWallCols + .5), bh = wh / kWallRows;

    // ombre du mur + mortier
    c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(wx - 6, wy - 6, ww + 12, wh + 12),
            const Radius.circular(6)),
        Paint()..color = Colors.black.withValues(alpha: .45));

    Rect cell(int i) {
      final x = i % kWallCols, y = i ~/ kWallCols;
      return Rect.fromLTWH(
          wx + (x + (y.isOdd ? .5 : 0)) * bw, wy + y * bh, bw, bh);
    }

    final rnd = Random(round * 7 + 1);
    final tones = [for (var i = 0; i < wall.length; i++) rnd.nextDouble()];
    for (var i = 0; i < wall.length; i++) {
      var kind = wall[i];
      // avant l'impact, les briques cassées par ce tir sont encore là
      if (!impact && broken.contains(i)) {
        kind = booms.contains(i) ? kWallBomb : kWallBrick;
      }
      if (!impact && cracked.contains(i)) kind = kWallIron;
      if (kind == kWallGone) continue;
      _brick(c, cell(i).deflate(1.6), kind, tones[i]);
    }

    // boulet qui vole vers la case visée
    if (ev != null && !impact) {
      final target = cell(ev!['c'] as int? ?? 0).center;
      final from = Offset(s.width * .5, s.height * 1.05);
      final k = t / _fly;
      final p = Offset.lerp(from, target, k)! + Offset(0, -sin(k * pi) * 40);
      final r = bh * (.62 - .3 * k);
      c.drawCircle(p + Offset(r * .3, r * .4), r,
          Paint()..color = Colors.black.withValues(alpha: .35));
      paintBall(c, p, r, const Color(0xFF3A3D44));
    }

    if (impact) {
      // flash des explosifs
      for (final i in booms) {
        final o = cell(i).center;
        final k = (after / .45).clamp(0.0, 1.0);
        if (k >= 1) continue;
        c.drawCircle(
            o,
            bw * (.6 + 1.8 * k),
            Paint()
              ..shader = RadialGradient(colors: [
                Colors.white.withValues(alpha: 1 - k),
                const Color(0xFFFFB13B).withValues(alpha: (1 - k) * .9),
                const Color(0xFFFF3B1F).withValues(alpha: 0),
              ]).createShader(Rect.fromCircle(center: o, radius: bw * 2.4)));
      }
      // éclats de briques
      for (final i in broken) {
        final r = cell(i);
        final rr = Random(i * 31 + (ev!['c'] as int? ?? 0));
        final base =
            booms.contains(i) ? const Color(0xFFD8402C) : _brickColor(tones[i]);
        final n = lite ? 4 : 7;
        for (var j = 0; j < n; j++) {
          final vx = (rr.nextDouble() - .5) * s.width * .5;
          final vy = -s.height * (.15 + rr.nextDouble() * .35);
          final g = s.height * 1.6;
          final tt = after * 1.1;
          final p = r.center +
              Offset((rr.nextDouble() - .5) * bw * .6, 0) +
              Offset(vx * tt, vy * tt + g * tt * tt);
          final sz = bh * (.18 + rr.nextDouble() * .25) * (1 - after * .5);
          c.save();
          c.translate(p.dx, p.dy);
          c.rotate(rr.nextDouble() * 6 + after * (rr.nextDouble() - .5) * 14);
          c.drawRect(
              Rect.fromCenter(center: Offset.zero, width: sz * 1.5, height: sz),
              Paint()..color = base.withValues(alpha: 1 - after * .6));
          c.restore();
        }
        // poussière
        if (!lite) {
          final k = after.clamp(0.0, 1.0);
          c.drawCircle(
              r.center,
              bw * (.4 + k * 1.1),
              Paint()
                ..color =
                    const Color(0xFFCBB79A).withValues(alpha: (1 - k) * .35)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
        }
      }
      // onde de choc au point d'impact
      final o = cell(ev!['c'] as int? ?? 0).center;
      final k = (after / .3).clamp(0.0, 1.0);
      if (k < 1) {
        c.drawCircle(
            o,
            bw * (.3 + k * 1.6),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4 * (1 - k)
              ..color = color.withValues(alpha: 1 - k));
      }
    }
    c.restore();

    // manche et boulets restants
    paintText(c, 'MANCHE $round / $rounds',
        Offset(s.width * .5, s.height * .055), 15, Colors.white);
    for (var i = 0; i < 3; i++) {
      final o = Offset(s.width * (.86 + i * .035), s.height * .055);
      paintBall(c, o, s.height * .016,
          i < 3 - darts ? const Color(0xFF3A3D44) : const Color(0x33FFFFFF));
    }
  }

  Color _brickColor(double tone) =>
      Color.lerp(const Color(0xFFB4532F), const Color(0xFFD9774A), tone)!;

  void _brick(Canvas c, Rect r, int kind, double tone) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height * .12));
    switch (kind) {
      case kWallBrick:
        final base = _brickColor(tone);
        c.drawRRect(
            rr,
            Paint()
              ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(base, Colors.white, .18)!,
                    base,
                    Color.lerp(base, Colors.black, .3)!
                  ]).createShader(r));
        // petits trous
        final dot = Paint()..color = Colors.black.withValues(alpha: .18);
        c.drawCircle(r.topLeft + Offset(r.width * .25, r.height * .4),
            r.height * .06, dot);
        c.drawCircle(r.topLeft + Offset(r.width * .7, r.height * .62),
            r.height * .05, dot);
      case kWallIron || kWallCracked:
        c.drawRRect(
            rr,
            Paint()
              ..shader = const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFC9D3DF),
                    Color(0xFF7D8896),
                    Color(0xFF4E5764)
                  ]).createShader(r));
        final rivet = Paint()..color = const Color(0xFF3A414B);
        for (final f in const [
          Offset(.12, .25),
          Offset(.88, .25),
          Offset(.12, .75),
          Offset(.88, .75)
        ]) {
          c.drawCircle(r.topLeft + Offset(r.width * f.dx, r.height * f.dy),
              r.height * .07, rivet);
        }
        if (kind == kWallCracked) {
          final p = Path()
            ..moveTo(r.left + r.width * .3, r.top)
            ..lineTo(r.left + r.width * .45, r.top + r.height * .45)
            ..lineTo(r.left + r.width * .38, r.top + r.height * .6)
            ..lineTo(r.left + r.width * .55, r.bottom)
            ..moveTo(r.left + r.width * .45, r.top + r.height * .45)
            ..lineTo(r.left + r.width * .72, r.top + r.height * .35);
          c.drawPath(
              p,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2
                ..color = const Color(0xFF1C2026));
        }
      case kWallBomb:
        c.drawRRect(
            rr,
            Paint()
              ..shader = const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFFF5A44),
                    Color(0xFFC8261A),
                    Color(0xFF7E130C)
                  ]).createShader(r));
        // bandes jaune / noir + TNT
        final band = Paint()..color = const Color(0xFFFFD23F);
        c.drawRect(
            Rect.fromLTWH(
                r.left, r.top + r.height * .12, r.width, r.height * .1),
            band);
        c.drawRect(
            Rect.fromLTWH(
                r.left, r.bottom - r.height * .22, r.width, r.height * .1),
            band);
        paintText(c, 'TNT', r.center, r.height * .38, Colors.white);
    }
  }

  @override
  bool shouldRepaint(_WallPainter o) =>
      o.t != t ||
      o.ev != ev ||
      o.darts != darts ||
      o.round != round ||
      !_same(o.wall, wall);

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
