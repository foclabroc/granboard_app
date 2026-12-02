// Tir aux canards (v0.6.42, maquette `tir_canards.html`) : stand de fête
// foraine dessiné (auvent rayé, ampoules, enseigne), 3 rangées de canards
// sur l'eau qui glissent d'une place après chaque fléchette. Touché = le
// canard bascule en arrière dans une pluie de plumes ; raté = éclaboussure.
// Visuels illustrés (Gemini) à venir : tout est dessiné pour l'instant.

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import '../../game/practice.dart';
import '../theme.dart';
import 'common.dart';

/// Hauteur des rangées (fraction de la scène) et taille des canards.
const _rowY = [.43, .61, .79];
const _rowScale = [.62, .8, 1.0];

double _slotX(double x) => .1 + x * .16;

/// Images Gemini (v0.6.42) : stand `assets/arcade/duckShoot.jpg` (posé par
/// `ArcadeBackdrop`, 1280 × 714), devant des rangées `duck_lanes.webp`
/// (vagues + planches détourées du fond, y 290 → 606, posées par-dessus les
/// canards de leur rangée), canards détourés `duck.webp` / `duck_gold.webp`
/// (tournés vers la droite, pastille blanche à (.49, .543), rayon .13 de la
/// hauteur). Sans elles (tests), tout est dessiné.
class DuckArt {
  static ui.Image? duck, gold, lanes;
  static Future<void>? _loading;
  static bool get loaded => duck != null && gold != null && lanes != null;

  static Future<void> load() => _loading ??= () async {
        Future<ui.Image> one(String name) async {
          final data = await rootBundle.load('assets/arcade/$name.webp');
          final codec =
              await ui.instantiateImageCodec(data.buffer.asUint8List());
          return (await codec.getNextFrame()).image;
        }

        try {
          final d = await one('duck'), g = await one('duck_gold');
          lanes = await one('duck_lanes');
          gold = g;
          duck = d;
        } catch (_) {
          _loading = null;
        }
      }();
}

/// Rangées dans l'image du stand : eau (y du canard), places de x0 à x1,
/// bande à poser devant (haut, bas), hauteur d'un canard.
const _lanes = [
  (y: 322.0, x0: 285.0, x1: 995.0, top: 296.0, bot: 394.0, h: 104.0),
  (y: 404.0, x0: 212.0, x1: 1066.0, top: 386.0, bot: 494.0, h: 132.0),
  (y: 510.0, x0: 135.0, x1: 1150.0, top: 486.0, bot: 606.0, h: 172.0),
];
const _laneImgTop = 290.0;

/// Image 1280 × 714 posée en « cover » : échelle et décalage.
({double k, double ox, double oy}) _cover(Size s) {
  final k = max(s.width / 1280, s.height / 714);
  return (k: k, ox: (s.width - 1280 * k) / 2, oy: (s.height - 714 * k) / 2);
}

/// Pied d'un canard (place [vx] de sa rangée) en pixels de la scène.
Offset _duckFoot(Size s, int row, double vx) {
  if (!DuckArt.loaded) {
    return Offset(s.width * _slotX(vx), s.height * _rowY[row]);
  }
  final m = _cover(s), l = _lanes[row];
  final x = l.x0 + (vx + .5) * (l.x1 - l.x0) / kDuckSlots;
  return Offset(m.ox + x * m.k, m.oy + l.y * m.k);
}

/// Un canard affiché : place animée [vx] vers [x], chute quand il est
/// touché, sortie au bord.
class _D {
  final Duck duck;
  int x;
  double vx;
  double fall = 0; // > 0 : touché (secondes)
  bool leaving = false;
  final double ph;
  _D(this.duck, this.vx)
      : x = duck.x,
        ph = (duck.id * 2.39) % 6;
}

class _Part {
  double x, y, vx, vy, life, rot;
  final bool feather;
  final Color color;
  _Part(this.x, this.y, this.vx, this.vy, this.life, this.color, this.feather)
      : rot = 0;
}

class DuckScene extends StatefulWidget {
  final PracticeGame game;
  final Color Function(int) colorOf;
  const DuckScene({super.key, required this.game, required this.colorOf});
  @override
  State<DuckScene> createState() => _DuckSceneState();
}

class _DuckSceneState extends State<DuckScene>
    with SingleTickerProviderStateMixin, ArcadeEvents {
  @override
  PracticeGame get game => widget.game;
  final _pops = GlobalKey<PopLayerState>();
  final _rnd = Random();
  final _ds = <int, _D>{};
  final _parts = <_Part>[];
  final _repaint = ValueNotifier<int>(0);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _t = 0, _flash = 0;
  Size _size = const Size(840, 530);
  int? _syncedAt;

  @override
  void initState() {
    super.initState();
    for (final d in duckState(game)) {
      _ds[d.id] = _D(d, d.x.toDouble());
    }
    _syncedAt = game.actionLog.length;
    Perf.liteNotifier.addListener(_wake);
    _wake();
    if (!DuckArt.loaded) {
      DuckArt.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    Perf.liteNotifier.removeListener(_wake);
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  bool get _busy =>
      _parts.isNotEmpty ||
      _flash > .01 ||
      _ds.values.any((d) => d.fall > 0 || (d.vx - d.x).abs() > .002);

  void _wake() {
    if (!mounted) return;
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    _repaint.value++;
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero
        ? .016
        : min(.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    _t += dt;
    for (final d in _ds.values.toList()) {
      d.vx += (d.x - d.vx) * min(1, dt * 7);
      if ((d.vx - d.x).abs() < .002) d.vx = d.x.toDouble();
      if (d.fall > 0) {
        d.fall += dt;
        if (d.fall > .7) _ds.remove(d.duck.id);
      } else if (d.leaving && d.vx == d.x) {
        _ds.remove(d.duck.id);
      }
    }
    final g = _size.height * 1.4;
    for (final p in _parts) {
      p.life -= dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.vy += g * dt * (p.feather ? .35 : 1);
      p.vx *= p.feather ? .97 : 1;
      p.rot += dt * 6;
    }
    _parts.removeWhere((p) => p.life <= 0);
    _flash *= pow(.88, dt * 60);
    _repaint.value++;
    if (Perf.lite && !_busy) _ticker.stop();
  }

  /// Fait correspondre les canards affichés à la partie.
  void _sync() {
    final n = game.actionLog.length;
    if (n == _syncedAt) return;
    final undo = _syncedAt != null && n < _syncedAt!;
    _syncedAt = n;
    final ev = arcadeEvent(game);
    // évènement de la dernière fléchette (`n` = journal avant elle)
    final shot = {...((ev?['ids'] as List?) ?? const []).cast<int>()};
    final now = {for (final d in duckState(game)) d.id: d};
    for (final d in now.values) {
      final s = _ds[d.id];
      if (s == null) {
        // nouveau : il arrive du bord (ou réapparaît après une annulation)
        _ds[d.id] =
            _D(d, undo ? d.x.toDouble() : (d.x - kDuckDir[d.row]).toDouble());
      } else {
        s.x = d.x;
        s.leaving = false;
        if (undo) s.fall = 0;
      }
    }
    for (final s in _ds.values.toList()) {
      if (now.containsKey(s.duck.id) || s.fall > 0) continue;
      if (shot.contains(s.duck.id)) {
        s.fall = .001;
      } else if (undo) {
        _ds.remove(s.duck.id);
      } else {
        // sorti du stand
        s.leaving = true;
        s.x = s.x + kDuckDir[s.duck.row];
      }
    }
    _wake();
  }

  Offset _at(_D d) {
    final p = _duckFoot(_size, d.duck.row, d.vx);
    return Offset(p.dx / _size.width, p.dy / _size.height);
  }

  @override
  void onEvent(Map<String, dynamic> e) {
    final p = e['p'] as int? ?? game.current;
    final pts = e['pts'] as int? ?? 0;
    final pops = _pops.currentState;
    final w = _size.width, h = _size.height;
    switch (e['type']) {
      case 'shot':
        _flash = 1;
        var gold = false;
        for (final id in ((e['ids'] as List?) ?? const []).cast<int>()) {
          final d = _ds[id];
          if (d == null) continue;
          gold |= d.duck.gold;
          final o = _at(d);
          final k = _rowScale[d.duck.row];
          for (var i = 0; i < (Perf.lite ? 8 : 16); i++) {
            final a = _rnd.nextDouble() * 2 * pi;
            final v = (80 + _rnd.nextDouble() * 220) * k;
            _parts.add(_Part(
                o.dx * w,
                o.dy * h - h * .07 * k,
                cos(a) * v,
                sin(a) * v - 160 * k,
                .9 + _rnd.nextDouble() * .5,
                d.duck.gold ? const Color(0xFFFFE27A) : const Color(0xFFFFF6C8),
                true));
          }
          pops?.add(Pop(
              '+${kDuckPts[d.duck.row] * (d.duck.gold ? 2 : 1)}',
              d.duck.gold ? const Color(0xFFFFD54A) : widget.colorOf(p),
              o - Offset(0, .16 * k),
              size: 30));
        }
        if (gold) {
          pops?.add(Pop(
              "CANARD D'OR !", const Color(0xFFFFD54A), const Offset(.5, .22),
              size: 40));
        }
      case 'splash':
        final row = e['row'] as int?;
        if (e['bull'] == true) {
          pops?.add(Pop(
              'BULL +$pts', const Color(0xFFFFD54A), const Offset(.5, .24),
              size: 38));
        } else {
          final o = Offset(.15 + _rnd.nextDouble() * .7, _rowY[row ?? 2] + .05);
          for (var i = 0; i < 12; i++) {
            _parts.add(_Part(
                o.dx * w,
                o.dy * h,
                (_rnd.nextDouble() - .5) * 220,
                -150 - _rnd.nextDouble() * 260,
                .7 + _rnd.nextDouble() * .3,
                const Color(0xFFA9E2FF),
                false));
          }
          pops?.add(Pop(
              'PLOUF !', const Color(0xFF8FD3FF), o - const Offset(0, .1),
              size: 32));
        }
      case 'miss':
        pops?.add(Pop('RATÉ', Colors.white70, const Offset(.5, .26), size: 30));
    }
    if (e['full'] == true) {
      pops?.add(Pop(
          'CARTON PLEIN !', const Color(0xFFFF7AE0), const Offset(.5, .16),
          size: 46));
    }
    _wake();
  }

  @override
  Widget build(BuildContext context) {
    checkEvent();
    _sync();
    final g = game;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(children: [
        if (DuckArt.loaded) const ArcadeBackdrop('duckShoot', veil: .06),
        Positioned.fill(
          child: LayoutBuilder(builder: (context, c) {
            _size = c.biggest;
            return CustomPaint(
              painter: _DuckPainter(
                repaint: _repaint,
                state: this,
                round: g.round,
                rounds: g.roundLimit ?? 10,
                darts: g.finished ? 3 : g.currentTurn.darts.length,
                color: widget.colorOf(g.current),
              ),
            );
          }),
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

class _DuckPainter extends CustomPainter {
  final _DuckSceneState state;
  final int round, rounds, darts;
  final Color color;
  _DuckPainter(
      {required Listenable repaint,
      required this.state,
      required this.round,
      required this.rounds,
      required this.darts,
      required this.color})
      : super(repaint: repaint);

  static final _bg = BakedLayer();

  static const _red = Color(0xFFD32B2B), _cream = Color(0xFFF4EFE6);

  @override
  void paint(Canvas c, Size s) {
    final lite = Perf.lite;
    final t = lite ? 0.0 : state._t;
    if (DuckArt.loaded) {
      _paintArt(c, s, t);
    } else {
      _paintDrawn(c, s, t);
    }
    _paintOver(c, s);
  }

  /// Stand illustré : canards de chaque rangée puis le devant de la rangée.
  void _paintArt(Canvas c, Size s, double t) {
    final m = _cover(s), h = s.height;
    Offset p(double x, double y) => Offset(m.ox + x * m.k, m.oy + y * m.k);
    final lanes = DuckArt.lanes!;
    for (var row = 0; row < 3; row++) {
      final l = _lanes[row];
      c.save();
      c.clipRect(Rect.fromPoints(p(l.x0, 0), Offset(p(l.x1, 0).dx, h)));
      final ds = [
        for (final d in state._ds.values)
          if (d.duck.row == row) d
      ]..sort((a, b) => a.vx.compareTo(b.vx));
      for (final d in ds) {
        _duckArt(c, s, d, t, l.h * m.k);
      }
      c.restore();
      c.drawImageRect(
          lanes,
          Rect.fromLTRB(0, l.top - _laneImgTop, 1280, l.bot - _laneImgTop),
          Rect.fromPoints(p(0, l.top), p(1280, l.bot)),
          Paint()..filterQuality = FilterQuality.medium);
    }
    // rappel des anneaux, en haut sur le rideau
    final o = p(640, 172);
    final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: o, width: 560 * m.k, height: 34 * m.k),
        Radius.circular(17 * m.k));
    c.drawRRect(r, Paint()..color = Colors.black.withValues(alpha: .55));
    paintText(
        c,
        'FOND = TRIPLE 30  ·  MILIEU = DOUBLE 20  ·  DEVANT = SIMPLE 10',
        r.center,
        21 * m.k,
        Colors.white);
  }

  void _duckArt(Canvas c, Size s, _D d, double t, double dh) {
    final dir = kDuckDir[d.duck.row].toDouble();
    final img = d.duck.gold ? DuckArt.gold! : DuckArt.duck!;
    final dw = dh * img.width / img.height;
    final foot = _duckFoot(s, d.duck.row, d.vx) +
        Offset(0, sin(t * 3.3 + d.ph) * dh * .015);
    c.save();
    c.translate(foot.dx, foot.dy);
    if (d.fall > 0) {
      c.rotate(-dir * (d.fall / .7).clamp(0.0, 1.0) * 1.5);
    }
    final alpha = d.fall > 0 ? (1 - d.fall / .7).clamp(0.0, 1.0) : 1.0;
    final top = -dh * .74;
    c.save();
    if (dir < 0) c.scale(-1, 1);
    c.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(-dw / 2, top, dw, dh),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.white.withValues(alpha: alpha));
    c.restore();
    // numéro sur la pastille
    final bx = (.49 - .5) * dw * dir, by = top + dh * .543;
    paintText(c, '${d.duck.n}', Offset(bx, by + dh * .008), dh * .2,
        const Color(0xFF1A1A1A).withValues(alpha: alpha),
        weight: FontWeight.w900);
    if (d.duck.gold && d.fall == 0 && !Perf.lite) {
      for (var i = 0; i < 3; i++) {
        final a = t * 2.5 + i * 2.1;
        _star(c, Offset(cos(a) * dw * .55, top + dh * .4 + sin(a) * dh * .3),
            dh * .035, const Color(0xFFFFF6C0));
      }
    }
    c.restore();
  }

  /// Ancien stand dessiné (avant le chargement des images, tests).
  void _paintDrawn(Canvas c, Size s, double t) {
    final lite = Perf.lite;
    _bg.draw(c, s, 'duck', _paintBackground);
    final w = s.width, h = s.height;

    // ampoules qui clignotent
    const bulbs = 24;
    for (var i = 0; i < bulbs; i++) {
      final o = Offset(w * (i + .5) / bulbs, h * .215);
      final on = lite || (((t * 3.3).floor() + i) % 3 != 0);
      if (on && !lite) {
        c.drawCircle(o, h * .024,
            Paint()..color = const Color(0xFFFFDC78).withValues(alpha: .18));
      }
      c.drawCircle(
          o,
          h * .01,
          Paint()
            ..color = on ? const Color(0xFFFFE9A0) : const Color(0xFF6B4B1E));
    }

    // rangées : eau du fond, canards, vague de devant
    for (var row = 0; row < 3; row++) {
      _wave(c, s, row, t, false);
      final ds = [
        for (final d in state._ds.values)
          if (d.duck.row == row) d
      ]..sort((a, b) => a.vx.compareTo(b.vx));
      for (final d in ds) {
        _duck(c, s, d, t);
      }
      _wave(c, s, row, t, true);
      // étiquette de la rangée
      final y = h * (_rowY[row] + .055 * _rowScale[row]);
      final r = RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset(w * .935, y), width: w * .1, height: h * .045),
          const Radius.circular(8));
      c.drawRRect(r, Paint()..color = Colors.black.withValues(alpha: .45));
      paintText(
          c,
          '${const ['TRIPLE', 'DOUBLE', 'SIMPLE'][row]} ${kDuckPts[row]}',
          r.center,
          h * .03,
          Colors.white);
    }
  }

  /// Plumes, éclair, manche et cartouches (les 2 rendus).
  void _paintOver(Canvas c, Size s) {
    final w = s.width, h = s.height;
    // plumes et gouttes
    for (final p in state._parts) {
      final a = (p.life / .8).clamp(0.0, 1.0);
      if (p.feather) {
        c.save();
        c.translate(p.x, p.y);
        c.rotate(p.rot);
        c.drawOval(
            Rect.fromCenter(
                center: Offset.zero, width: h * .026, height: h * .011),
            Paint()..color = p.color.withValues(alpha: a));
        c.restore();
      } else {
        c.drawCircle(Offset(p.x, p.y), h * .007,
            Paint()..color = p.color.withValues(alpha: a));
      }
    }
    if (state._flash > .01) {
      c.drawRect(
          Offset.zero & s,
          Paint()
            ..color =
                const Color(0xFFFFFFE6).withValues(alpha: state._flash * .18));
    }

    // manche et cartouches
    final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .015, h * .25, w * .15, h * .07),
        const Radius.circular(10));
    c.drawRRect(box, Paint()..color = const Color(0xA00E1018));
    paintText(c, 'MANCHE $round / $rounds', box.center, h * .034, Colors.white);
    for (var i = 0; i < 3; i++) {
      final used = i < darts;
      final o = Offset(w * (.89 + i * .03), h * .285);
      final p = Paint()
        ..color = used ? const Color(0x55FFFFFF) : const Color(0xFFE8C46A);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: o, width: h * .02, height: h * .045),
              Radius.circular(h * .01)),
          p);
      c.drawRect(
          Rect.fromCenter(
              center: o + Offset(0, h * .02), width: h * .022, height: h * .01),
          Paint()
            ..color = used ? const Color(0x33FFFFFF) : const Color(0xFFB0812E));
    }
  }

  /// Décor fixe (cuit une fois) : mur du stand, étoiles, auvent, enseigne.
  static void _paintBackground(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF3A0D18), Color(0xFF5B1524), Color(0xFF22070D)],
              stops: [0, .55, 1]).createShader(Offset.zero & s));
    for (var i = 0; i < 9; i++) {
      _star(c, Offset(w * (.06 + i * .11), h * (.27 + (i % 2) * .04)), h * .018,
          const Color(0x33FFCF4A));
    }
    // auvent rayé festonné
    const n = 16;
    final sw = w / n, ah = h * .13;
    for (var i = 0; i < n; i++) {
      final p = Paint()..color = i.isOdd ? _cream : _red;
      c.drawRect(Rect.fromLTWH(i * sw, 0, sw + .5, ah), p);
      c.drawArc(
          Rect.fromCenter(
              center: Offset(i * sw + sw / 2, ah), width: sw, height: sw),
          0,
          pi,
          true,
          p);
    }
    c.drawRect(
        Rect.fromLTWH(0, ah, w, h * .08),
        Paint()
          ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: .35),
                Colors.transparent
              ]).createShader(Rect.fromLTWH(0, ah, w, h * .08)));
    // enseigne
    final sign = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(w / 2, h * .066), width: w * .32, height: h * .085),
        Radius.circular(h * .042));
    c.drawRRect(sign, Paint()..color = const Color(0xFF1B0A10));
    c.drawRRect(
        sign,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFFFFD54A));
    paintText(
        c, 'TIR AUX CANARDS', sign.center, h * .055, const Color(0xFFFFD54A));
  }

  static void _star(Canvas c, Offset o, double r, Color color) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5, rr = i.isOdd ? r * .45 : r;
      final q = o + Offset(cos(a) * rr, sin(a) * rr);
      i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
    }
    c.drawPath(p..close(), Paint()..color = color);
  }

  void _wave(Canvas c, Size s, int row, double t, bool front) {
    final w = s.width, h = s.height, k = _rowScale[row];
    final y = h * _rowY[row] + (front ? 8 : -2) * k * h / 540;
    final amp = 6 * k * h / 540, len = 70 * k * w / 960;
    final ph = t * 2 * pi / 3 * kDuckDir[row] + (front ? 1.6 : 0);
    final path = Path()..moveTo(0, h);
    final crest = Path();
    for (var x = 0.0; x <= w + 8; x += 8) {
      final yy = y + sin(x / len * 2 * pi + ph) * amp;
      path.lineTo(x, yy);
      x == 0 ? crest.moveTo(x, yy) : crest.lineTo(x, yy);
    }
    path
      ..lineTo(w, h)
      ..close();
    c.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: front
                      ? const [Color(0xFF3AA0E0), Color(0xFF0F3A66)]
                      : const [Color(0xFF2D7FC0), Color(0xFF123E6A)])
              .createShader(Rect.fromLTWH(0, y - amp, w, h * .12)));
    c.drawPath(
        crest,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * k
          ..color = Colors.white.withValues(alpha: .55));
  }

  void _duck(Canvas c, Size s, _D d, double t) {
    final row = d.duck.row, dir = kDuckDir[row].toDouble();
    final k = _rowScale[row] * 1.15 * s.height / 540;
    final x = s.width * _slotX(d.vx);
    final bob = sin(t * 3.3 + d.ph) * 3 * k;
    final y = s.height * _rowY[row] - 18 * k + bob;
    final gold = d.duck.gold;
    c.save();
    c.translate(x, y + 30 * k);
    if (d.fall > 0) {
      c.rotate(-dir * (d.fall / .7).clamp(0.0, 1.0) * 1.6);
    }
    c.translate(0, -30 * k);
    final alpha = d.fall > 0 ? (1 - d.fall / .7).clamp(0.0, 1.0) : 1.0;
    if (alpha < 1) {
      c.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: alpha));
    }

    // bâton
    c.drawRect(Rect.fromLTWH(-3 * k, 10 * k, 6 * k, 40 * k),
        Paint()..color = const Color(0xFF6B4A2A));
    final bodyRect = Rect.fromCenter(
        center: Offset(-4 * dir * k, 8 * k), width: 80 * k, height: 48 * k);
    final fill = Paint()
      ..shader = gold
          ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                  Color(0xFFFFF0A0),
                  Color(0xFFF2B51E),
                  Color(0xFFA8700A)
                ])
              .createShader(Rect.fromLTWH(-56 * k, -40 * k, 112 * k, 80 * k))
          : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFE066), Color(0xFFFFC21E)])
              .createShader(Rect.fromLTWH(-56 * k, -40 * k, 112 * k, 80 * k));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5 * k
      ..color = const Color(0xFF7A4D00);
    // queue
    final tail = Path()
      ..moveTo(-40 * dir * k, 2 * k)
      ..lineTo(-56 * dir * k, -10 * k)
      ..lineTo(-38 * dir * k, 14 * k)
      ..close();
    c.drawPath(tail, fill);
    c.drawPath(tail, line);
    c.drawOval(bodyRect, fill);
    c.drawOval(bodyRect, line);
    // tête, bec, œil
    final head = Offset(24 * dir * k, -20 * k);
    c.drawCircle(head, 19 * k, fill);
    c.drawCircle(head, 19 * k, line);
    final beak = Path()
      ..moveTo(38 * dir * k, -24 * k)
      ..lineTo(58 * dir * k, -18 * k)
      ..lineTo(38 * dir * k, -11 * k)
      ..close();
    c.drawPath(beak, Paint()..color = const Color(0xFFFF7A1A));
    c.drawPath(beak, line);
    c.drawCircle(Offset(28 * dir * k, -25 * k), 4 * k,
        Paint()..color = const Color(0xFF111111));
    c.drawCircle(Offset(29.5 * dir * k, -26.5 * k), 1.4 * k,
        Paint()..color = Colors.white);
    // cible et numéro
    final o = Offset(-6 * dir * k, 8 * k);
    c.drawCircle(o, 17 * k, Paint()..color = Colors.white);
    c.drawCircle(
        o,
        17 * k,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5 * k
          ..color = _red);
    paintText(
        c, '${d.duck.n}', o + Offset(0, 1 * k), 22 * k, const Color(0xFF1A1A1A),
        weight: FontWeight.w900);
    if (gold && d.fall == 0) {
      for (var i = 0; i < 3; i++) {
        final a = t * 2.5 + i * 2.1;
        _star(c, Offset(cos(a) * 46 * k, sin(a) * 30 * k - 6 * k), 5 * k,
            const Color(0xFFFFF6C0));
      }
    }
    if (alpha < 1) c.restore();
    c.restore();
  }

  @override
  bool shouldRepaint(_DuckPainter o) =>
      o.round != round || o.darts != darts || o.color != color;
}
