// Tour d'horloge (entraînement, v0.6.46, maquette `nine_lives_horloge.html`
// validée par foclabroc) : la cible devient une horloge dorée. Les 20
// numéros sont des petits cadrans ronds qui s'allument à la couleur du
// joueur, des engrenages transparents tournent derrière le cadran, une
// aiguille d'horloge ancienne (anneaux évidés) pivote vers le cadran à
// toucher, une trotteuse rouge tourne en continu.

import 'dart:math';

import 'package:flutter/material.dart';

import '../../game/practice.dart';
import 'common.dart';

const _gold = Color(0xFFE8B63C);
const _goldLight = Color(0xFFFFD877);
const _goldDark = Color(0xFF8C6716);

class ClockScene extends StatefulWidget {
  final PracticeGame game;
  final Color Function(int) colorOf;
  const ClockScene({super.key, required this.game, required this.colorOf});
  @override
  State<ClockScene> createState() => _ClockSceneState();
}

class _ClockSceneState extends State<ClockScene>
    with TickerProviderStateMixin, ArcadeEvents, AmbientTicker {
  @override
  PracticeGame get game => widget.game;

  /// Aiguille : angle cumulé (toujours dans le sens des aiguilles).
  late final AnimationController _hand = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));
  late final AnimationController _flash = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));
  double _from = 0, _to = 0;
  int? _aim; // index (0-19) du cadran visé par l'aiguille
  int? _flashIdx; // cadran qui vient de s'allumer (-1 = tous : midi)
  final _face = BakedLayer();

  @override
  void initState() {
    super.initState();
    startAmbient();
    _aim = _aimIndex();
    _from = _to = _aim! * 2 * pi / 20;
    _hand.value = 1;
  }

  int _aimIndex() {
    final g = game;
    final step = clockStep(g, g.current).clamp(0, kClockSteps - 1);
    return kArcadeBoardOrder.indexOf(kClockOrder[step]);
  }

  double get _angle =>
      _from + (_to - _from) * Curves.elasticOut.transform(_hand.value);

  void _follow() {
    final want = _aimIndex();
    if (want == _aim) return;
    _aim = want;
    final now = _angle;
    final target = want * 2 * pi / 20;
    var d = (target - now) % (2 * pi);
    if (d < 0) d += 2 * pi;
    _from = now;
    _to = now + d;
    _hand.forward(from: 0);
  }

  @override
  void onEvent(Map<String, dynamic> e) {
    switch (e['type']) {
      case 'tick':
        _flashIdx = kArcadeBoardOrder.indexOf(e['num'] as int);
        _flash.forward(from: 0);
      case 'noon':
        _flashIdx = -1;
        _flash.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _hand.dispose();
    _flash.dispose();
    stopAmbient();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    checkEvent();
    final g = game;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _follow();
    });
    final p = g.current;
    final step = clockStep(g, p);
    final st = g.stateOf(p);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(children: [
        Positioned.fill(
          child: LayoutBuilder(builder: (context, c) {
            return AnimatedBuilder(
              animation: Listenable.merge([_hand, _flash, ambient]),
              builder: (context, _) => CustomPaint(
                size: c.biggest,
                painter: _ClockPainter(
                  face: _face,
                  step: step,
                  done: st.done,
                  color: widget.colorOf(p),
                  angle: _angle,
                  t: ambient.value,
                  flash: _flash.isAnimating ? _flash.value : null,
                  flashIdx: _flashIdx,
                  target: g.targetLabel,
                  darts: st.darts,
                  name: g.players[p].name.toUpperCase(),
                  bottom: 52,
                ),
              ),
            );
          }),
        ),
        Positioned(
            left: 6,
            right: 6,
            bottom: 6,
            child: ScoreStrip(game: g, colorOf: widget.colorOf)),
      ]),
    );
  }
}

/// Un engrenage : centre et rayon en unités du cadran (rayon 194),
/// [turn] = nombre de dents parcourues par cycle de l'ambiance (12 s ; un
/// nombre entier de motifs : pas de saut à la boucle).
class _Gear {
  final double x, y, r;
  final int teeth, spokes, turn;
  final double alpha;
  const _Gear(
      this.x, this.y, this.r, this.teeth, this.spokes, this.turn, this.alpha);
}

const _gears = [
  _Gear(-46, 58, 92, 24, 6, 4, .40),
  _Gear(84, -30, 58, 16, 4, -4, .36),
  _Gear(46, 104, 40, 12, 4, -3, .32),
  _Gear(-96, -74, 48, 14, 7, -2, .30),
  _Gear(14, -10, 26, 10, 5, 2, .40),
];

class _ClockPainter extends CustomPainter {
  final BakedLayer face;
  final int step;
  final bool done;
  final Color color;
  final double angle, t;
  final double? flash;
  final int? flashIdx;
  final String target, name;
  final int darts;
  final double bottom;
  _ClockPainter(
      {required this.face,
      required this.step,
      required this.done,
      required this.color,
      required this.angle,
      required this.t,
      required this.flash,
      required this.flashIdx,
      required this.target,
      required this.darts,
      required this.name,
      required this.bottom});

  static Offset _pt(double r, double deg) {
    final a = deg * pi / 180;
    return Offset(r * sin(a), -r * cos(a));
  }

  @override
  void paint(Canvas c, Size s) {
    final h = s.height - bottom;
    final o = Offset(s.width / 2, h / 2 + 4);
    // rayon extérieur de la lunette = 213 unités
    final outer = min(s.width / 2 - 8, h / 2 - 6);
    if (outer <= 20) return;
    final u = outer / 213;

    face.draw(c, s, (outer, bottom), (c, s) => _paintStatic(c, s, o, u));

    c.save();
    c.translate(o.dx, o.dy);
    c.scale(u);
    _paintGears(c);
    _paintDials(c);
    _paintSeconds(c);
    _paintHand(c);
    _paintCap(c);
    // reflet du verre
    c.drawCircle(
        Offset.zero,
        194,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.3, -0.5),
            radius: 0.9,
            colors: [
              Colors.white.withValues(alpha: 0.10),
              Colors.white.withValues(alpha: 0)
            ],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: 194)));
    // midi : la lunette s'illumine
    if (flash != null && flashIdx == -1) {
      final f = flash!;
      c.drawCircle(
          Offset.zero,
          206 + 30 * f,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14 * (1 - f)
            ..color = _goldLight.withValues(alpha: (1 - f) * 0.9)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    }
    c.restore();

    _paintSide(c, s, o, outer);
  }

  // ─── Décor fixe (cuit) ───

  void _paintStatic(Canvas c, Size s, Offset o, double u) {
    final full = Offset.zero & s;
    c.drawRect(
        full,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(0, (o.dy / s.height) * 2 - 1.15),
            radius: 1.0,
            colors: const [Color(0xFF16203A), Color(0xFF080B14)],
          ).createShader(full));
    c.save();
    c.translate(o.dx, o.dy);
    c.scale(u);
    // ombre portée de l'horloge
    c.drawCircle(
        const Offset(0, 10),
        212,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    // lunette dorée
    final bezel = Rect.fromCircle(center: Offset.zero, radius: 213);
    c.drawCircle(
        Offset.zero,
        213,
        Paint()
          ..shader = const SweepGradient(colors: [
            Color(0xFFFFF1C2),
            Color(0xFFE8B63C),
            Color(0xFF7A5812),
            Color(0xFFD9A535),
            Color(0xFF5C420D),
            Color(0xFFE8B63C),
            Color(0xFFFFF1C2),
          ], transform: GradientRotation(-pi / 3))
              .createShader(bezel));
    c.drawCircle(Offset.zero, 204, Paint()..color = const Color(0xFF0A0D16));
    c.drawCircle(
        Offset.zero,
        200,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFF1C2), _gold, _goldDark, _gold],
          ).createShader(bezel));
    // cadran
    c.drawCircle(
        Offset.zero,
        194,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0, -0.2),
            radius: 0.65 * 1.6,
            colors: [Color(0xFF1B2438), Color(0xFF0C111D), Color(0xFF05070D)],
            stops: [0, 0.7, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: 194)));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _gold.withValues(alpha: 0.25);
    c.drawCircle(Offset.zero, 128, ring);
    c.drawCircle(Offset.zero, 172, ring);
    // graduations des minutes (une grande tous les 3 = un numéro)
    for (var k = 0; k < 60; k++) {
      final big = k % 3 == 0;
      c.drawLine(
          _pt(big ? 176 : 180, k * 6.0),
          _pt(188, k * 6.0),
          Paint()
            ..strokeWidth = big ? 2.4 : 1
            ..color = _gold.withValues(alpha: big ? 0.9 : 0.45));
    }
    paintText(
        c, 'FOCLABOARD', const Offset(0, -62), 13, _gold.withValues(alpha: 0.8),
        weight: FontWeight.w800);
    paintText(
        c, 'TOUR D\'HORLOGE', const Offset(0, 74), 11, const Color(0xFF8B93A8),
        weight: FontWeight.w600);
    c.restore();
  }

  // ─── Engrenages ───

  static final _gearPaths = <_Gear, Path>{};

  static Path _gearPath(_Gear g) => _gearPaths.putIfAbsent(g, () {
        final r0 = g.r * 0.84, step = 360 / g.teeth;
        final path = Path();
        for (var k = 0; k < g.teeth; k++) {
          final a = k * step;
          final pts = [
            _pt(r0, a - step * .32),
            _pt(g.r, a - step * .2),
            _pt(g.r, a + step * .2),
            _pt(r0, a + step * .32),
            _pt(r0, a + step * .68),
          ];
          for (var i = 0; i < pts.length; i++) {
            if (k == 0 && i == 0) {
              path.moveTo(pts[i].dx, pts[i].dy);
            } else {
              path.lineTo(pts[i].dx, pts[i].dy);
            }
          }
        }
        return path..close();
      });

  void _paintGears(Canvas c) {
    c.save();
    c.clipPath(
        Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 194)));
    for (final g in _gears) {
      c.save();
      c.translate(g.x, g.y);
      c.rotate(t * g.turn * 2 * pi / g.teeth);
      final a = g.alpha;
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..color = _gold.withValues(alpha: a);
      c.drawPath(
          _gearPath(g),
          Paint()
            ..shader = RadialGradient(colors: [
              _gold.withValues(alpha: 0.05 * a / .4),
              _gold.withValues(alpha: 0.22 * a / .4),
            ], stops: const [
              0.6,
              1
            ]).createShader(Rect.fromCircle(center: Offset.zero, radius: g.r)));
      c.drawPath(_gearPath(g), stroke..strokeWidth = 1.2);
      final rim = g.r * 0.62, hub = g.r * 0.22;
      c.drawCircle(Offset.zero, rim, stroke..strokeWidth = g.r * 0.07);
      final spoke = Paint()
        ..color = _gold.withValues(alpha: a)
        ..strokeWidth = g.r * 0.09
        ..strokeCap = StrokeCap.round;
      for (var k = 0; k < g.spokes; k++) {
        c.drawLine(
            _pt(hub, k * 360 / g.spokes), _pt(rim, k * 360 / g.spokes), spoke);
      }
      c.drawCircle(Offset.zero, hub, stroke..strokeWidth = 2);
      c.restore();
    }
    c.restore();
  }

  // ─── Petits cadrans des numéros ───

  void _paintDials(Canvas c) {
    // cadrans passés (le 20 compte comme passé dès le 1er pas, sauf quand
    // il redevient la cible au retour à midi)
    final passed = <int>{
      for (var i = 0; i < min(step, kClockSteps); i++) kClockOrder[i]
    };
    final aimNum = done ? null : kClockOrder[min(step, kClockSteps - 1)];
    final pulse = 0.5 + 0.5 * sin(t * 2 * pi * 8);
    for (var i = 0; i < 20; i++) {
      final n = kArcadeBoardOrder[i];
      final at = _pt(150, i * 18.0);
      final isAim = n == aimNum;
      final lit = passed.contains(n) && !isAim;
      if (isAim) {
        c.drawCircle(
            at,
            24 + 3 * pulse,
            Paint()
              ..color = _goldLight.withValues(alpha: 0.25 + 0.25 * pulse)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      }
      if (lit) {
        c.drawCircle(
            at,
            22,
            Paint()
              ..color = color.withValues(alpha: 0.35)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      }
      final rect = Rect.fromCircle(center: at, radius: 19);
      c.drawCircle(
          at,
          19,
          Paint()
            ..shader = lit
                ? RadialGradient(
                    center: const Alignment(-0.3, -0.4),
                    colors: [
                      Color.lerp(color, Colors.white, 0.35)!,
                      color,
                      Color.lerp(color, Colors.black, 0.35)!
                    ],
                    stops: const [0, 0.55, 1],
                  ).createShader(rect)
                : RadialGradient(colors: [
                    isAim ? const Color(0xFF3A3115) : const Color(0xFF141A2A),
                    isAim ? const Color(0xFF221C0B) : const Color(0xFF0A0E18),
                  ]).createShader(rect));
      c.drawCircle(
          at,
          19,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFF1C2), _gold, _goldDark],
            ).createShader(rect));
      // cadran qui vient de s'allumer : onde
      if (flash != null && (flashIdx == i || flashIdx == -1)) {
        final f = flash!;
        c.drawCircle(
            at,
            19 + 22 * f,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4 * (1 - f)
              ..color = (flashIdx == -1 ? _goldLight : color)
                  .withValues(alpha: 1 - f));
      }
      final txt = lit
          ? (color.computeLuminance() > 0.45
              ? const Color(0xFF0B0D14)
              : Colors.white)
          : isAim
              ? _goldLight
              : const Color(0xFFD9DEEA);
      paintText(c, '$n', at, isAim ? 18 : 16, txt, weight: FontWeight.w800);
    }
  }

  // ─── Aiguilles ───

  void _paintSeconds(Canvas c) {
    final now = DateTime.now();
    final sec = now.second + now.millisecond / 1000;
    c.save();
    c.rotate(sec / 60 * 2 * pi);
    final red = Paint()
      ..color = const Color(0xFFD7262F)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    c.drawLine(const Offset(0, 34), const Offset(0, -176), red);
    c.drawCircle(Offset.zero, 5, Paint()..color = const Color(0xFFD7262F));
    c.drawCircle(
        const Offset(0, -140),
        4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFFD7262F));
    c.restore();
  }

  void _paintHand(Canvas c) {
    final hand = Path()
      // fût effilé
      ..moveTo(-3, 44)
      ..lineTo(-4.5, -98)
      ..lineTo(4.5, -98)
      ..lineTo(3, 44)
      ..close()
      // pointe en losange
      ..moveTo(-5.5, -121)
      ..lineTo(0, -133)
      ..lineTo(5.5, -121)
      ..lineTo(0, -117)
      ..close();
    final rings = Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, 40), radius: 11))
      ..addOval(Rect.fromCircle(center: const Offset(0, -110), radius: 12));
    c.save();
    c.rotate(angle);
    // ombre
    c.save();
    c.translate(3, 5);
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.55)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    c.drawPath(hand, shadow);
    c.drawPath(
        rings,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = Colors.black.withValues(alpha: 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    c.restore();
    final metal = const LinearGradient(
      colors: [_goldDark, Color(0xFFFFE7A1), Color(0xFFB88A22)],
    ).createShader(const Rect.fromLTWH(-12, -133, 24, 190));
    c.drawPath(hand, Paint()..shader = metal);
    c.drawPath(
        rings,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..shader = metal);
    // arête lumineuse de la pointe
    c.drawLine(
        const Offset(0, -119),
        const Offset(0, -131),
        Paint()
          ..color = const Color(0xFFFFF4CC)
          ..strokeWidth = 1.4);
    c.restore();
  }

  void _paintCap(Canvas c) {
    final r = Rect.fromCircle(center: Offset.zero, radius: 12);
    c.drawCircle(
        Offset.zero,
        12,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFF1C2), _gold, _goldDark],
          ).createShader(r));
    c.drawCircle(
        Offset.zero,
        12,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xFF3A2A08));
    c.drawCircle(Offset.zero, 4, Paint()..color = const Color(0xFF3A2A08));
    c.drawLine(
        const Offset(-3, 0),
        const Offset(3, 0),
        Paint()
          ..color = _gold
          ..strokeWidth = 1.2);
  }

  // ─── Côtés : cible et fléchettes ───

  void _paintSide(Canvas c, Size s, Offset o, double outer) {
    final room = (s.width - outer * 2) / 2;
    if (room < 96) return;
    final lx = room / 2, rx = s.width - room / 2;
    final cy = o.dy;
    final big = min(54.0, room * 0.42);
    paintText(c, name, Offset(lx, cy - big * 1.25), 14, color,
        weight: FontWeight.w800, maxWidth: room - 12);
    paintText(c, 'VISE', Offset(lx, cy - big * 0.72), 12, Colors.white60,
        weight: FontWeight.w600);
    paintText(c, done ? 'MIDI' : target.split(' ').first, Offset(lx, cy), big,
        _goldLight,
        maxWidth: room - 8, shadow: true);
    if (!done && step == kClockSteps - 1) {
      paintText(c, 'RETOUR À MIDI', Offset(lx, cy + big * 0.72), 12, _gold,
          weight: FontWeight.w800);
    }
    paintText(c, 'CADRANS', Offset(rx, cy - big * 0.72), 12, Colors.white60,
        weight: FontWeight.w600);
    paintText(c, '${min(step, kClockSteps)}/$kClockSteps', Offset(rx, cy),
        big * 0.8, Colors.white,
        maxWidth: room - 8);
    paintText(c, '$darts FL.', Offset(rx, cy + big * 0.72), 13, _gold,
        weight: FontWeight.w800);
  }

  @override
  bool shouldRepaint(_ClockPainter o) => true;
}
