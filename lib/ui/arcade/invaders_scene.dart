// Envahisseurs (v0.6.42, maquette `envahisseurs.html`) : ciel étoilé,
// planète et ville dessinés ; créatures en pixels (dessins maison, 2 images
// d'animation) qui descendent en 8 colonnes numérotées ; le canon (couleur
// du joueur) tire un rayon ou un laser, explosions en pixels, soucoupe qui
// passe un tour sur trois. Visuels illustrés (Gemini) à venir.

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import '../../game/practice.dart';
import '../theme.dart';
import 'common.dart';

/// Créatures 10 × 8 (X corps, o blanc, p pupille), 2 images chacune :
/// 0 cyclope (30), 1 méduse (20), 2 robot (10).
const _sprites = [
  [
    [
      '...XXXX...', '.XXXXXXXX.', 'XXXooooXXX', 'XXXoppoXXX', //
      'XXXooooXXX', '.XXXXXXXX.', '.X.X..X.X.', 'X.X....X.X'
    ],
    [
      '...XXXX...', '.XXXXXXXX.', 'XXXooooXXX', 'XXXoppoXXX', //
      'XXXooooXXX', '.XXXXXXXX.', '.X.X..X.X.', '.X......X.'
    ],
  ],
  [
    [
      '..XXXXXX..', '.XXXXXXXX.', 'XXoXXXXoXX', 'XXXXXXXXXX', //
      'XXXXXXXXXX', 'X.X.XX.X.X', 'X.X.X..X.X', '.X..X...X.'
    ],
    [
      '..XXXXXX..', '.XXXXXXXX.', 'XXoXXXXoXX', 'XXXXXXXXXX', //
      'XXXXXXXXXX', 'X.X.XX.X.X', '.X.X..X.X.', '.X..X...X.'
    ],
  ],
  [
    [
      'X........X', '.X.XXXX.X.', '..XXXXXX..', '.XXoXXoXX.', //
      'XXXXXXXXXX', '..X.XX.X..', '.X......X.', 'X........X'
    ],
    [
      '..........', 'X..XXXX..X', 'X.XXXXXX.X', '.XXoXXoXX.', //
      '.XXXXXXXX.', '..X.XX.X..', '..X....X..', '.XX....XX.'
    ],
  ],
];
const _colors = [Color(0xFFFF5AD1), Color(0xFF58F0FF), Color(0xFF7DFF6A)];
const _ufoColor = Color(0xFFFF5AD1);

/// Position d'une colonne / d'une rangée (fraction de la scène).
double _colX(double c) => .17 + c * .095;
double _rowY(double k) => .13 + k * .058;
const _groundY = .7, _labelY = .8, _cannonY = .672, _ufoY = .075;

/// Images Gemini (v0.6.42) : fond `assets/arcade/invaders.jpg` (posé par
/// `ArcadeBackdrop`) et créatures détourées `inv_<eye|jelly|crab|ufo>.webp`.
/// Tant qu'elles ne sont pas chargées (et dans les tests), tout est dessiné.
class InvArt {
  static List<ui.Image>? kinds;
  static ui.Image? ufo;
  static Future<void>? _loading;
  static bool get loaded => kinds != null && ufo != null;

  static Future<void> load() => _loading ??= () async {
        Future<ui.Image> one(String name) async {
          final data = await rootBundle.load('assets/arcade/inv_$name.webp');
          final codec =
              await ui.instantiateImageCodec(data.buffer.asUint8List());
          return (await codec.getNextFrame()).image;
        }

        try {
          final k = [await one('eye'), await one('jelly'), await one('crab')];
          ufo = await one('ufo');
          kinds = k;
        } catch (_) {
          _loading = null;
        }
      }();
}

class _I {
  final Invader inv;
  double vk;
  double boom = 0; // > 0 : abattu (secondes)
  bool landed = false;
  double born;
  _I(this.inv, this.vk, {this.born = 1});
}

class _Beam {
  final double x, y;
  final bool fat;
  final Color color;
  double t = 0;
  _Beam(this.x, this.y, this.fat, this.color);
}

class _Px {
  double x, y, vx, vy, life;
  final Color color;
  _Px(this.x, this.y, this.vx, this.vy, this.life, this.color);
}

class InvadersScene extends StatefulWidget {
  final PracticeGame game;
  final Color Function(int) colorOf;
  const InvadersScene({super.key, required this.game, required this.colorOf});
  @override
  State<InvadersScene> createState() => _InvadersSceneState();
}

class _InvadersSceneState extends State<InvadersScene>
    with SingleTickerProviderStateMixin, ArcadeEvents {
  @override
  PracticeGame get game => widget.game;
  final _pops = GlobalKey<PopLayerState>();
  final _rnd = Random();
  final _is = <int, _I>{};
  final _beams = <_Beam>[];
  final _px = <_Px>[];
  final _repaint = ValueNotifier<int>(0);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _t = 0, _shake = 0, _red = 0, _cannon = .5, _cannonTo = .5;
  Size _size = const Size(840, 530);
  int? _syncedAt;
  int _wave = 1;

  @override
  void initState() {
    super.initState();
    for (final v in invadersState(game).army) {
      _is[v.id] = _I(v, v.k.toDouble());
    }
    _wave = invadersState(game).wave;
    _syncedAt = game.actionLog.length;
    Perf.liteNotifier.addListener(_wake);
    _wake();
    if (!InvArt.loaded) {
      InvArt.load().then((_) {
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
      _px.isNotEmpty ||
      _beams.isNotEmpty ||
      _shake > .3 ||
      _red > .01 ||
      (_cannon - _cannonTo).abs() > .001 ||
      _is.values.any(
          (v) => v.boom > 0 || v.born < 1 || (v.vk - v.inv.k).abs() > .002);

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
    for (final v in _is.values.toList()) {
      v.vk += (v.inv.k - v.vk) * min(1, dt * 5);
      if ((v.vk - v.inv.k).abs() < .002) v.vk = v.inv.k.toDouble();
      v.born = min(1, v.born + dt * 2);
      if (v.boom > 0) {
        v.boom += dt;
        if (v.boom > .35) _is.remove(v.inv.id);
      }
    }
    _cannon += (_cannonTo - _cannon) * min(1, dt * 14);
    for (final b in _beams) {
      b.t += dt / .3;
    }
    _beams.removeWhere((b) => b.t >= 1);
    for (final p in _px) {
      p.life -= dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.vx *= pow(.9, dt * 60).toDouble();
      p.vy *= pow(.9, dt * 60).toDouble();
    }
    _px.removeWhere((p) => p.life <= 0);
    _shake *= pow(.86, dt * 60);
    _red *= pow(.92, dt * 60);
    _repaint.value++;
    if (Perf.lite && !_busy) _ticker.stop();
  }

  void _explode(Offset at, Color color, int n) {
    final w = _size.width, h = _size.height;
    for (var i = 0; i < n; i++) {
      final a = _rnd.nextDouble() * 2 * pi, v = 60 + _rnd.nextDouble() * 260;
      _px.add(_Px(at.dx * w, at.dy * h, cos(a) * v, sin(a) * v,
          .4 + _rnd.nextDouble() * .4, color));
    }
  }

  void _sync() {
    final n = game.actionLog.length;
    if (n == _syncedAt) return;
    final undo = _syncedAt != null && n < _syncedAt!;
    _syncedAt = n;
    final st = invadersState(game);
    final newWave = st.wave != _wave;
    _wave = st.wave;
    final ev = arcadeEvent(game);
    final gone = {...((ev?['ids'] as List?) ?? const []).cast<int>()};
    final landing = ev?['type'] == 'land';
    final now = {for (final v in st.army) v.id: v};
    for (final v in st.army) {
      final s = _is[v.id];
      if (s == null) {
        _is[v.id] =
            _I(v, undo ? v.k.toDouble() : v.k - 1.5, born: undo ? 1 : 0);
      } else {
        _is[v.id] = _I(v, s.vk, born: s.born);
      }
    }
    for (final s in _is.values.toList()) {
      if (now.containsKey(s.inv.id) || s.boom > 0) continue;
      if (!undo && (gone.contains(s.inv.id) || newWave)) {
        s.boom = .001;
        s.landed = landing;
      } else {
        _is.remove(s.inv.id);
      }
    }
    _wake();
  }

  @override
  void onEvent(Map<String, dynamic> e) {
    final p = e['p'] as int? ?? game.current;
    final col = widget.colorOf(p);
    final pops = _pops.currentState;
    final c = e['c'] as int? ?? -1;
    final ids = ((e['ids'] as List?) ?? const []).cast<int>();
    final pts = e['pts'] as int? ?? 0;
    final type = e['type'];
    if (c >= 0) _cannonTo = _colX(c.toDouble());
    // le plus haut abattu : jusqu'où monte le rayon
    double top = _groundY;
    for (final id in ids) {
      final v = _is[id];
      if (v != null) top = min(top, _rowY(v.vk));
    }
    switch (type) {
      case 'shot' || 'laser' || 'bomb':
        if (c >= 0) {
          _beams.add(_Beam(_colX(c.toDouble()), type == 'laser' ? 0 : top,
              type != 'shot', col));
        }
        for (final id in ids) {
          final v = _is[id];
          if (v == null) continue;
          _explode(Offset(_colX(v.inv.c.toDouble()), _rowY(v.vk)),
              _colors[v.inv.type], Perf.lite ? 6 : 14);
        }
        if (type == 'laser' && ids.isNotEmpty) {
          _shake = 8;
          pops?.add(Pop('LASER !', const Color(0xFF6FF3FF),
              Offset(_colX(c.toDouble()), top - .05),
              size: 40));
        } else if (type == 'bomb') {
          _shake = 10;
          pops?.add(Pop('BOMBE !', const Color(0xFFFFB020),
              Offset(_colX(c.toDouble()), top - .05),
              size: 40));
        }
        if (pts > 0 && type == 'shot' && c >= 0) {
          pops?.add(Pop('+$pts', col, Offset(_colX(c.toDouble()), top - .04),
              size: 28));
        }
      case 'ufo':
        final x = _ufoX();
        _cannonTo = x;
        _beams.add(_Beam(x, _ufoY, false, col));
        _explode(Offset(x, _ufoY), _ufoColor, Perf.lite ? 12 : 30);
        _shake = 8;
        pops?.add(Pop('SOUCOUPE +${pts.clamp(0, 100)}', _ufoColor,
            Offset(x.clamp(.15, .85), _ufoY + .08),
            size: 36));
      case 'nocol':
        pops?.add(Pop(
            '${e['n']} : PAS DE COLONNE', Colors.white60, const Offset(.5, .45),
            size: 28));
      case 'miss':
        pops?.add(
            Pop('TIR PERDU', Colors.white60, const Offset(.5, .45), size: 28));
      case 'land':
        _red = 1;
        _shake = 16;
        pops?.add(Pop('LA BASE EST TOUCHÉE !', Tv.red, const Offset(.5, .5),
            size: 40));
    }
    if (e['clear'] == true) {
      pops?.add(Pop(
          'VAGUE NETTOYÉE !', const Color(0xFF7DFF6A), const Offset(.5, .38),
          size: 46));
    }
    _wake();
  }

  /// Soucoupe : traverse l'écran en boucle (fixe au milieu en mode allégé).
  double _ufoX() => Perf.lite ? .5 : -.08 + ((_t * .07) % 1.16);

  @override
  Widget build(BuildContext context) {
    checkEvent();
    _sync();
    final g = game;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(children: [
        if (InvArt.loaded) const ArcadeBackdrop('invaders', veil: .12),
        Positioned.fill(
          child: LayoutBuilder(builder: (context, c) {
            _size = c.biggest;
            return CustomPaint(
              painter: _InvPainter(
                  repaint: _repaint,
                  state: this,
                  color: widget.colorOf(g.current),
                  darts: g.finished ? 3 : g.currentTurn.darts.length),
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

class _InvPainter extends CustomPainter {
  final _InvadersSceneState state;
  final Color color;
  final int darts;
  _InvPainter(
      {required Listenable repaint,
      required this.state,
      required this.color,
      required this.darts})
      : super(repaint: repaint);

  static final _bg = BakedLayer();
  static final _cache = <String, ui.Image>{};

  /// Créature cuite en image (une par type, image et taille de pixel).
  static ui.Image _sprite(int type, int frame, double px) {
    final key = '$type/$frame/${px.toStringAsFixed(1)}';
    final hit = _cache[key];
    if (hit != null) return hit;
    if (_cache.length > 40) _cache.clear();
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final rows = _sprites[type][frame];
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < rows[y].length; x++) {
        final ch = rows[y][x];
        if (ch == '.') continue;
        c.drawRect(
            Rect.fromLTWH(x * px, y * px, px + .3, px + .3),
            Paint()
              ..color = switch (ch) {
                'o' => Colors.white,
                'p' => const Color(0xFF111111),
                _ => _colors[type],
              });
      }
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync((10 * px).ceil(), (8 * px).ceil());
    pic.dispose();
    return _cache[key] = img;
  }

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height, lite = Perf.lite;
    final st = invadersState(state.game);
    final t = lite ? 0.0 : state._t;
    c.save();
    if (state._shake > .3) {
      c.translate(
          (sin(t * 90) * state._shake), cos(t * 70) * state._shake * .5);
    }
    final art = InvArt.loaded;
    if (!art) _bg.draw(c, s, 'inv', _paintBackground);
    // étoiles qui scintillent (pas en mode allégé)
    if (!lite && !art) {
      final r = Random(7);
      for (var i = 0; i < 40; i++) {
        final o = Offset(r.nextDouble() * w, r.nextDouble() * h * .7);
        final a = (sin(t * 1.3 + i) + 1) / 2;
        c.drawCircle(
            o, 1.2, Paint()..color = Colors.white.withValues(alpha: a * .9));
      }
    }

    // sol (rouge qui pulse quand ils sont proches)
    final lowest = st.army.fold<int>(0, (m, v) => max(m, v.k));
    final danger = st.army.isNotEmpty && lowest >= kInvGround - 2;
    c.drawRect(
        Rect.fromLTWH(0, h * _groundY, w, max(2.0, h * .006)),
        Paint()
          ..color = danger
              ? Color.lerp(const Color(0xFFFF3B3B), const Color(0xFF7A0000),
                  (sin(state._t * 8) + 1) / 2)!
              : const Color(0xFF3DFF7A));

    // soucoupe
    if (st.ufo && art) {
      final x = state._ufoX() * w, y = h * _ufoY, k = h / 540;
      final img = InvArt.ufo!;
      final uh = h * .085, uw = uh * img.width / img.height;
      c.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromCenter(
              center: Offset(x, y + (lite ? 0 : sin(t * 4) * 2 * k)),
              width: uw,
              height: uh),
          Paint()..filterQuality = FilterQuality.medium);
      paintText(c, '25 = +100', Offset(x, y + uh * .7), 15 * k, _ufoColor);
    } else if (st.ufo) {
      final x = state._ufoX() * w, y = h * _ufoY, k = h / 540;
      c.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 68 * k, height: 20 * k),
          Paint()..color = _ufoColor);
      c.drawArc(
          Rect.fromCenter(
              center: Offset(x, y - 4 * k), width: 28 * k, height: 22 * k),
          pi,
          pi,
          true,
          Paint()..color = const Color(0xFFFFD1F3));
      for (var i = -2; i <= 2; i++) {
        final on = lite || (((t * 8).floor() + i) % 2 == 0);
        c.drawRect(
            Rect.fromCenter(
                center: Offset(x + i * 12 * k, y + 1 * k),
                width: 4 * k,
                height: 4 * k),
            Paint()..color = on ? Colors.white : _ufoColor);
      }
      paintText(c, '25 = +100', Offset(x, y + 20 * k), 15 * k, _ufoColor);
    }

    // envahisseurs
    final px = max(1.5, h * .0075);
    final frame = lite ? 0 : (t * 2.2).floor() % 2;
    final sway = lite ? 0.0 : sin(t * 1.1) * w * .008;
    for (final v in state._is.values) {
      final o = Offset(w * _colX(v.inv.c.toDouble()) + sway, h * _rowY(v.vk));
      if (v.boom > 0) {
        // éclat en pixels
        final k = v.boom / .35;
        final p = Paint()
          ..color = (v.landed ? const Color(0xFFFF3B3B) : Colors.white)
              .withValues(alpha: 1 - k);
        for (var i = 0; i < 8; i++) {
          final a = i * pi / 4;
          c.drawRect(
              Rect.fromCenter(
                  center: o + Offset(cos(a), sin(a)) * px * (3 + k * 8),
                  width: px * 1.6,
                  height: px * 1.6),
              p);
        }
        continue;
      }
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: v.born.clamp(0.0, 1.0))
        ..filterQuality = FilterQuality.medium;
      if (art) {
        // créature illustrée qui se dandine (2 temps comme les pixels)
        final img = InvArt.kinds![v.inv.type];
        final ih = h * .055 * (frame == 0 ? 1 : 1.06);
        final iw = min(w * .085, ih * img.width / img.height);
        c.drawImageRect(
            img,
            Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
            Rect.fromCenter(
                center: o, width: iw, height: iw * img.height / img.width),
            paint);
        continue;
      }
      final img = _sprite(v.inv.type, frame, px);
      c.drawImage(img, o - Offset(img.width / 2, img.height / 2), paint);
    }

    // rayons
    for (final b in state._beams) {
      final a = (1 - b.t).clamp(0.0, 1.0);
      final bw = (b.fat ? .018 : .006) * w;
      final x = b.x * w, top = b.y * h, bottom = h * _cannonY;
      c.drawRect(Rect.fromLTRB(x - bw, top, x + bw, bottom),
          Paint()..color = b.color.withValues(alpha: a * .85));
      c.drawRect(Rect.fromLTRB(x - bw * .35, top, x + bw * .35, bottom),
          Paint()..color = Colors.white.withValues(alpha: a));
    }
    // éclats
    for (final p in state._px) {
      c.drawRect(
          Rect.fromCenter(
              center: Offset(p.x, p.y), width: px * 1.4, height: px * 1.4),
          Paint()
            ..color = p.color.withValues(alpha: (p.life / .5).clamp(0.0, 1.0)));
    }

    // canon
    final cx = state._cannon * w, cy = h * _cannonY, k = h / 540;
    final cp = Paint()..color = color;
    c.drawRect(
        Rect.fromCenter(
            center: Offset(cx, cy + 2 * k), width: 44 * k, height: 12 * k),
        cp);
    c.drawRect(
        Rect.fromCenter(
            center: Offset(cx, cy - 6 * k), width: 28 * k, height: 7 * k),
        cp);
    c.drawRect(
        Rect.fromCenter(
            center: Offset(cx, cy - 14 * k), width: 8 * k, height: 11 * k),
        cp);

    // numéros des colonnes
    for (var col = 0; col < st.cols.length; col++) {
      final has = st.army.any((v) => v.c == col);
      final r = RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset(w * _colX(col.toDouble()), h * _labelY),
              width: w * .062,
              height: h * .06),
          const Radius.circular(9));
      c.drawRRect(
          r,
          Paint()
            ..color =
                has ? color.withValues(alpha: .75) : const Color(0x99141822));
      c.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = has ? Colors.white : Colors.white24);
      paintText(c, '${st.cols[col]}', r.center, h * .042,
          has ? Colors.white : Colors.white38);
    }
    c.restore();

    // voile rouge quand la base est touchée
    if (state._red > .01) {
      c.drawRect(
          Offset.zero & s,
          Paint()
            ..color =
                const Color(0xFFFF0000).withValues(alpha: state._red * .25));
    }

    // vague, boucliers, fléchettes
    final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .015, h * .025, w * .2, h * .1),
        const Radius.circular(10));
    c.drawRRect(box, Paint()..color = const Color(0xA00E1018));
    final waves = state.game.settings.goalOrDefault;
    paintText(
        c,
        'VAGUE ${st.wave} / $waves',
        Offset(box.left + w * .012, box.top + h * .028),
        h * .032,
        const Color(0xFF6FF3FF),
        align: TextAlign.left);
    paintText(c, 'BOUCLIERS', Offset(box.left + w * .012, box.top + h * .07),
        h * .028, Colors.white,
        align: TextAlign.left);
    for (var i = 0; i < kInvShields; i++) {
      final o = Offset(box.left + w * (.12 + i * .025), box.top + h * .07);
      final sh = Path()
        ..moveTo(o.dx - 6 * k, o.dy - 8 * k)
        ..lineTo(o.dx + 6 * k, o.dy - 8 * k)
        ..lineTo(o.dx + 5 * k, o.dy + 3 * k)
        ..lineTo(o.dx, o.dy + 9 * k)
        ..lineTo(o.dx - 5 * k, o.dy + 3 * k)
        ..close();
      c.drawPath(
          sh,
          Paint()
            ..color = i < st.shields
                ? const Color(0xFF3DFF7A)
                : const Color(0xFF333333));
    }
    for (var i = 0; i < 3; i++) {
      final o = Offset(w * (.9 + i * .03), h * .06);
      c.drawRect(Rect.fromCenter(center: o, width: 6 * k, height: 16 * k),
          Paint()..color = i < darts ? Colors.white24 : color);
    }
    if (st.won || st.shields <= 0) {
      c.drawRect(
          Offset.zero & s, Paint()..color = Colors.black.withValues(alpha: .5));
      paintText(
          c,
          st.won ? 'LA TERRE EST SAUVÉE !' : 'INVASION RÉUSSIE…',
          Offset(w / 2, h * .42),
          h * .1,
          st.won ? const Color(0xFF7DFF6A) : const Color(0xFFFF4B4B));
    }
  }

  /// Décor fixe : ciel, étoiles, planète, ville.
  static void _paintBackground(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF05030F), Color(0xFF120A2E), Color(0xFF2A0F3A)],
              stops: [0, .6, 1]).createShader(Offset.zero & s));
    final r = Random(3);
    for (var i = 0; i < 140; i++) {
      final sz = .5 + r.nextDouble() * 1.6;
      c.drawRect(
          Rect.fromLTWH(r.nextDouble() * w, r.nextDouble() * h * .85, sz, sz),
          Paint()
            ..color = Colors.white.withValues(alpha: .3 + r.nextDouble() * .6));
    }
    final pc = Offset(w * .91, h * .2), pr = h * .1;
    c.drawCircle(
        pc,
        pr,
        Paint()
          ..shader = const RadialGradient(
                  center: Alignment(-.3, -.3),
                  colors: [Color(0xFF7B5CFF), Color(0xFF1D0F4A)])
              .createShader(Rect.fromCircle(center: pc, radius: pr)));
    c.save();
    c.translate(pc.dx, pc.dy);
    c.rotate(-.3);
    c.drawOval(
        Rect.fromCenter(center: Offset.zero, width: pr * 3.1, height: pr * .62),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0x80C8B4FF));
    c.restore();
    // ville au sol
    final city = Random(11);
    for (var x = 0.0; x < w; x += w * .032) {
      final bw = w * (.024 + city.nextDouble() * .012);
      final bh = h * (.03 + city.nextDouble() * .07);
      final top = h * _groundY + h * .085 - bh;
      c.drawRect(Rect.fromLTWH(x, top, bw, bh),
          Paint()..color = const Color(0xFF140A24));
      for (var y = top + 4; y < h * _groundY + h * .08; y += 8) {
        for (var xx = x + 4; xx < x + bw - 4; xx += 7) {
          if (city.nextDouble() < .2) {
            c.drawRect(Rect.fromLTWH(xx, y, 3, 3),
                Paint()..color = const Color(0x55FFD86B));
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_InvPainter o) => o.color != color || o.darts != darts;
}
