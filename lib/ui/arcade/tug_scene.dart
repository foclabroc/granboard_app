// Tir à la corde : fête foraine de nuit (assets/tug/bg.jpg) et deux équipes
// détourées (prêtes / qui tirent, images Gemini) de part et d'autre de la
// corde ; le nœud lumineux glisse vers le camp qui tire, les équipes suivent,
// la corde vibre à chaque coup. Sans les images (tests) : l'ancienne arène
// dessinée.

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../game/practice.dart';
import '../theme.dart';
import 'common.dart';

/// Images de la scène, chargées une fois.
class TugArt {
  static ui.Image? bg, ready, pull;
  static Future<void>? _loading;
  static bool get loaded => bg != null && ready != null && pull != null;

  /// Hauteur de la corde dans les images des équipes (part de la hauteur).
  static const readyRope = .465, pullRope = .43;

  static Future<void> load() => _loading ??= () async {
        Future<ui.Image> one(String name) async {
          final data = await rootBundle.load('assets/tug/$name');
          final codec =
              await ui.instantiateImageCodec(data.buffer.asUint8List());
          return (await codec.getNextFrame()).image;
        }

        try {
          final r = await one('team_ready.webp');
          final p = await one('team_pull.webp');
          bg = await one('bg.jpg');
          ready = r;
          pull = p;
        } catch (_) {
          _loading = null;
        }
      }();
}

class TugScene extends StatefulWidget {
  final PracticeGame game;
  final Color Function(int) colorOf;
  const TugScene({super.key, required this.game, required this.colorOf});
  @override
  State<TugScene> createState() => _TugSceneState();
}

class _TugSceneState extends State<TugScene>
    with TickerProviderStateMixin, ArcadeEvents, AmbientTicker {
  @override
  PracticeGame get game => widget.game;
  final _pops = GlobalKey<PopLayerState>();
  late final AnimationController _jolt = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController _move = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));
  double _from = 0, _to = 0;
  int _side = 0;

  int get _goal => game.settings.goalOrDefault;
  int get _rope => (game.shared['rope'] as int?) ?? 0;

  @override
  void initState() {
    super.initState();
    _from = _to = _rope.toDouble();
    startAmbient();
    if (!TugArt.loaded) {
      TugArt.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didUpdateWidget(TugScene old) {
    super.didUpdateWidget(old);
    if (_rope.toDouble() != _to) {
      _from = _pos;
      _to = _rope.toDouble();
      _move.forward(from: 0);
    }
  }

  double get _pos =>
      _from +
      (_to - _from) * Curves.elasticOut.transform(_move.value.clamp(0, 1));

  @override
  void onEvent(Map<String, dynamic> e) {
    if (e['type'] != 'pull') return;
    final p = e['p'] as int;
    _side = p.isEven ? -1 : 1;
    _jolt.forward(from: 0);
    final x = 0.5 + _rope / _goal * 0.38;
    _pops.currentState
        ?.add(Pop('+${e['v']}', widget.colorOf(p), Offset(x, 0.36), size: 40));
  }

  @override
  void dispose() {
    _jolt.dispose();
    _move.dispose();
    stopAmbient();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    checkEvent();
    final g = game;
    final left = widget.colorOf(0);
    final right = widget.colorOf(g.players.length > 1 ? 1 : 0);
    String names(bool even) => [
          for (var i = 0; i < g.players.length; i++)
            if (i.isEven == even) g.players[i].name.toUpperCase()
        ].join(' · ');
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([_jolt, _move, ambient]),
            builder: (context, _) => CustomPaint(
              painter: (TugArt.loaded ? _FairPainter.new : _TugPainter.new)(
                pos: _pos / _goal,
                jolt: _jolt.isAnimating ? _jolt.value : 0,
                side: _side,
                left: left,
                right: right,
                t: ambient.value,
                current: g.finished ? 0 : (g.current.isEven ? -1 : 1),
              ),
            ),
          ),
        ),
        Positioned(
          left: 12,
          top: 10,
          right: 0,
          child: _Team(names(true), left, Alignment.centerLeft),
        ),
        Positioned(
          right: 12,
          top: 10,
          left: 0,
          child: _Team(names(false), right, Alignment.centerRight),
        ),
        Positioned(
          bottom: TugArt.loaded ? 4 : 10,
          left: 0,
          right: 0,
          child: Center(
            child: Text(
                'ÉCART ${_rope.abs()} / $_goal  ·  ${_rope == 0 ? 'ÉGALITÉ' : _rope < 0 ? 'AVANTAGE GAUCHE' : 'AVANTAGE DROITE'}',
                style: Tv.title(18, color: Colors.white70)),
          ),
        ),
        Positioned.fill(child: PopLayer(key: _pops)),
      ]),
    );
  }
}

class _Team extends StatelessWidget {
  final String names;
  final Color color;
  final Alignment align;
  const _Team(this.names, this.color, this.align);
  @override
  Widget build(BuildContext context) => Align(
        alignment: align,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color, width: 1.5),
          ),
          child: Text(names, style: Tv.title(16, color: color)),
        ),
      );
}

class _TugPainter extends CustomPainter {
  final double pos, jolt, t;
  final int side, current;
  final Color left, right;
  _TugPainter(
      {required this.pos,
      required this.jolt,
      required this.side,
      required this.left,
      required this.right,
      required this.t,
      required this.current});

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height, mid = h * 0.55;
    // fond : arène sombre, halos des camps
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF07080D));
    for (final (x, col, me) in [
      (0.0, left, current == -1),
      (w, right, current == 1)
    ]) {
      c.drawRect(
          Offset.zero & s,
          Paint()
            ..shader = RadialGradient(
              center: Alignment(x == 0 ? -1 : 1, 0.1),
              radius: 0.9,
              colors: [
                col.withValues(alpha: me ? 0.45 : 0.25),
                Colors.transparent
              ],
            ).createShader(Offset.zero & s));
    }
    // sol : lignes de perspective
    final floor = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    for (var i = -12; i <= 12; i++) {
      c.drawLine(
          Offset(w / 2 + i * 14, mid + 30), Offset(w / 2 + i * 90, h), floor);
    }
    for (var k = 0; k < 6; k++) {
      final y = mid + 30 + pow(k / 6, 1.6) * (h - mid - 30);
      c.drawLine(Offset(0, y), Offset(w, y), floor);
    }
    final x0 = w * 0.12, x1 = w * 0.88, cx = w / 2;
    // buts
    for (final (x, col) in [(x0, left), (x1, right)]) {
      final r =
          Rect.fromCenter(center: Offset(x, mid), width: 16, height: h * 0.5);
      c.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(8)),
          Paint()
            ..color = col.withValues(alpha: 0.9)
            ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 10));
      paintText(c, 'BUT', Offset(x, mid - h * 0.3), 18, col,
          weight: FontWeight.w900);
    }
    // graduations
    for (var i = -10; i <= 10; i++) {
      final x = cx + (x1 - cx) * i / 10;
      c.drawLine(
          Offset(x, mid + 26),
          Offset(x, mid + (i % 5 == 0 ? 40 : 33)),
          Paint()
            ..color = Colors.white.withValues(alpha: i == 0 ? 0.7 : 0.25)
            ..strokeWidth = i == 0 ? 3 : 1.5);
    }
    // corde tressée qui vibre
    final kx = cx + (x1 - cx) * pos.clamp(-1.0, 1.0);
    final amp = jolt > 0 ? (1 - jolt) * 14 : 0.0;
    final path = Path();
    for (var x = x0; x <= x1; x += 4) {
      final u = (x - x0) / (x1 - x0);
      final wave = sin(u * pi * 6 + jolt * 30) * amp * sin(u * pi) +
          sin(u * pi * 2 + t * 2 * pi * 3) * 1.2;
      final y = mid + wave;
      x == x0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..color = const Color(0xFFB98A4E)
          ..strokeCap = StrokeCap.round);
    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..shader =
              LinearGradient(colors: [left, const Color(0xFFFFE3A0), right])
                  .createShader(Rect.fromLTRB(x0, mid - 10, x1, mid + 10))
          ..blendMode = BlendMode.overlay);
    // torsades
    final tw = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..strokeWidth = 2;
    for (var x = x0 + 6; x < x1; x += 11) {
      final u = (x - x0) / (x1 - x0);
      final y = mid + sin(u * pi * 6 + jolt * 30) * amp * sin(u * pi);
      c.drawLine(Offset(x - 4, y + 6), Offset(x + 4, y - 6), tw);
    }
    // marque du milieu
    c.drawLine(
        Offset(cx, mid - 60),
        Offset(cx, mid - 22),
        Paint()
          ..color = Colors.white54
          ..strokeWidth = 2);
    // nœud lumineux
    final ky = mid + sin(0.5 * pi * 6 + jolt * 30) * amp * 0.2;
    final kc = pos < 0
        ? left
        : pos > 0
            ? right
            : Colors.white;
    c.drawCircle(
        Offset(kx, ky),
        30,
        Paint()
          ..color = kc.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    paintBall(c, Offset(kx, ky), 17, Color.lerp(Colors.white, kc, 0.5)!,
        shadow: false);
    // flèche de traction
    if (jolt > 0 && side != 0) {
      final a = (1 - jolt);
      for (var k = 0; k < 3; k++) {
        final x = kx + side * (40 + k * 22 + jolt * 30);
        final p = Path()
          ..moveTo(x, ky - 10)
          ..lineTo(x + side * 12, ky)
          ..lineTo(x, ky + 10);
        c.drawPath(
            p,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4
              ..color = (side < 0 ? left : right)
                  .withValues(alpha: a * (1 - k * 0.25)));
      }
    }
  }

  @override
  bool shouldRepaint(_TugPainter o) => true;
}

/// Version illustrée : fond de fête foraine, équipes détourées.
class _FairPainter extends _TugPainter {
  _FairPainter(
      {required super.pos,
      required super.jolt,
      required super.side,
      required super.left,
      required super.right,
      required super.t,
      required super.current});

  static final _bgLayer = BakedLayer();

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final bg = TugArt.bg!;
    _bgLayer.draw(c, s, bg, (c, s) {
      final bw = bg.width.toDouble(), bh = bg.height.toDouble();
      // fond « cover », sol (y 600 de l'image) calé vers 86 % de la hauteur
      final k = max(w / bw, h / bh);
      final dx = (w - bw * k) / 2;
      final dy = (h * .86 - 600 * k).clamp(h - bh * k, 0.0);
      c.drawImageRect(
          bg,
          Rect.fromLTWH(0, 0, bw, bh),
          Rect.fromLTWH(dx, dy, bw * k, bh * k),
          Paint()..filterQuality = FilterQuality.medium);
      c.drawRect(
          Offset.zero & s,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: .55),
                Colors.black.withValues(alpha: .1),
                Colors.black.withValues(alpha: .35),
              ],
              stops: const [0, .45, 1],
            ).createShader(Offset.zero & s));
    });
    // halos des camps (le camp qui joue plus fort)
    for (final (x, col, me) in [
      (-1.0, left, current == -1),
      (1.0, right, current == 1)
    ]) {
      c.drawRect(
          Offset.zero & s,
          Paint()
            ..shader = RadialGradient(
              center: Alignment(x, .5),
              radius: .8,
              colors: [
                col.withValues(alpha: me ? .38 : .16),
                Colors.transparent
              ],
            ).createShader(Offset.zero & s));
    }

    final feet = h * .92;
    final teamH = min(h * .46, w * .25);
    // buts tout près du milieu (comme au vrai tir à la corde) : les équipes
    // restent à l'écran
    final cx = w / 2, x0 = cx - w * .18, x1 = cx + w * .18;
    final kx = cx + (x1 - cx) * pos.clamp(-1.0, 1.0);
    final amp = jolt > 0 ? (1 - jolt) * 12 : 0.0;
    final gap = w * .06;

    // ligne du milieu
    c.drawLine(
        Offset(cx, feet - teamH * .2),
        Offset(cx, feet + 4),
        Paint()
          ..color = Colors.white.withValues(alpha: .6)
          ..strokeWidth = 3);

    // équipes : gauche = image telle quelle, droite = retournée
    ui.Image img(int s) => jolt > 0 && side == s ? TugArt.pull! : TugArt.ready!;
    double ropeOf(ui.Image i) =>
        i == TugArt.pull ? TugArt.pullRope : TugArt.readyRope;
    final li = img(-1), ri = img(1);
    final lw = teamH * li.width / li.height, rw = teamH * ri.width / ri.height;
    double shake(int s) =>
        jolt > 0 && side == s ? sin(jolt * pi * 14) * (1 - jolt) * 3 : 0;
    // l'équipe qui tire recule un peu
    double lean(int s) =>
        jolt > 0 && side == s ? -s * sin(jolt * pi) * w * .02 : 0;
    final lRight = kx - gap + lean(-1) + shake(-1);
    final rLeft = kx + gap + lean(1) + shake(1);
    final lRope = feet - teamH * (1 - ropeOf(li));
    final rRope = feet - teamH * (1 - ropeOf(ri));

    // ombres au sol + halo à la couleur de l'équipe
    for (final (x0_, ww, col) in [
      (lRight - lw, lw, left),
      (rLeft, rw, right)
    ]) {
      c.drawOval(
          Rect.fromLTWH(x0_, feet - teamH * .06, ww, teamH * .12),
          Paint()
            ..color = col.withValues(alpha: .45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    }

    // corde entre les mains des deux équipes, nœud au milieu
    final a = Offset(lRight - 4, lRope), b = Offset(rLeft + 4, rRope);
    final path = Path()..moveTo(a.dx, a.dy);
    for (var x = a.dx; x <= b.dx; x += 4) {
      final u = (x - a.dx) / max(1, b.dx - a.dx);
      final y = a.dy +
          (b.dy - a.dy) * u +
          sin(u * pi * 4 + jolt * 30) * amp * sin(u * pi) +
          sin(u * pi * 2 + t * 2 * pi * 3) * .8;
      path.lineTo(x, y);
    }
    final rope = max(5.0, teamH * .028);
    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rope + 2
          ..color = const Color(0xFF3A2414));
    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rope
          ..color = const Color(0xFFA9774A));

    void team(ui.Image i, double x, double ww, bool flip, Color col, bool me) {
      final dst = Rect.fromLTWH(x, feet - teamH, ww, teamH);
      c.save();
      if (flip) {
        c.translate(dst.center.dx, 0);
        c.scale(-1, 1);
        c.translate(-dst.center.dx, 0);
      }
      final src = Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble());
      // contour lumineux à la couleur de l'équipe (flou coupé sur la TV)
      if (!Perf.lite) {
        c.drawImageRect(
            i,
            src,
            dst,
            Paint()
              ..colorFilter = ColorFilter.mode(
                  col.withValues(alpha: me ? .9 : .55), BlendMode.srcIn)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      }
      c.drawImageRect(
          i, src, dst, Paint()..filterQuality = FilterQuality.medium);
      c.restore();
    }

    team(li, lRight - lw, lw, false, left, current == -1);
    team(ri, rLeft, rw, true, right, current == 1);

    // buts : traits au sol devant les pieds, à la couleur des camps
    for (final (x, col) in [(x0, left), (x1, right)]) {
      final glow = Paint()
        ..color = col
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 6);
      c.drawLine(Offset(x + 10, feet - teamH * .05),
          Offset(x - 10, feet + teamH * .09), glow);
      paintText(c, 'BUT', Offset(x, feet - teamH * .14), 13, col,
          weight: FontWeight.w900);
    }

    // nœud lumineux
    final ky = (a.dy + b.dy) / 2 + sin(pi * 2 + jolt * 30) * amp * .3;
    final kc = pos < 0
        ? left
        : pos > 0
            ? right
            : Colors.white;
    c.drawCircle(
        Offset(kx, ky),
        teamH * .09,
        Paint()
          ..color = kc.withValues(alpha: .45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    paintBall(
        c, Offset(kx, ky), teamH * .045, Color.lerp(Colors.white, kc, .5)!,
        shadow: false);
    // flèches de traction
    if (jolt > 0 && side != 0) {
      final al = 1 - jolt;
      for (var j = 0; j < 3; j++) {
        final x = kx + side * (teamH * .12 + j * 18 + jolt * 24);
        final p = Path()
          ..moveTo(x, ky - teamH * .14 - 8)
          ..lineTo(x + side * 10, ky - teamH * .14)
          ..lineTo(x, ky - teamH * .14 + 8);
        c.drawPath(
            p,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4
              ..strokeCap = StrokeCap.round
              ..color = (side < 0 ? left : right)
                  .withValues(alpha: al * (1 - j * .25)));
      }
    }
  }
}
