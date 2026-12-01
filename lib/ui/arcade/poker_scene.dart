// Poker Darts : vraie table de casino (image Gemini), croupier détouré qui
// attend puis distribue (2 poses), cartes qui partent de sa main et se
// retournent au centre du tapis, bulle du croupier, abattage de toutes les
// mains à la fin de la donne. Ambiance de salle de poker en boucle.

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../audio.dart';
import '../../game/practice.dart';
import '../theme.dart';
import 'common.dart';

/// Images de la table (`assets/poker/`).
class PokerArt {
  static ui.Image? table, wait, deal, back, jack, queen, king;
  static Future<void>? _loading;
  static bool get ready => table != null && wait != null && deal != null;

  static Future<void> load() => _loading ??= () async {
        Future<ui.Image> one(String name) async {
          final data = await rootBundle.load('assets/poker/$name');
          final codec =
              await ui.instantiateImageCodec(data.buffer.asUint8List());
          return (await codec.getNextFrame()).image;
        }

        try {
          back = await one('back.jpg');
          jack = await one('jack.jpg');
          queen = await one('queen.jpg');
          king = await one('king.jpg');
          wait = await one('dealer_wait.webp');
          deal = await one('dealer_deal.webp');
          table = await one('table.jpg');
        } catch (_) {
          _loading = null;
        }
      }();
}

/// Symbole d'une couleur (0 ♣, 1 ♦, 2 ♥, 3 ♠) dessiné en vectoriel,
/// centré sur [o], de hauteur [h].
void paintSuit(Canvas c, int suit, Offset o, double h, Color color,
    {Color? outline}) {
  final p = Path();
  switch (suit) {
    case 1:
      p
        ..moveTo(0, -.5)
        ..lineTo(.38, 0)
        ..lineTo(0, .5)
        ..lineTo(-.38, 0)
        ..close();
    case 2:
      p
        ..moveTo(0, .46)
        ..cubicTo(-.62, .02, -.5, -.52, 0, -.2)
        ..cubicTo(.5, -.52, .62, .02, 0, .46)
        ..close();
    case 3:
      p
        ..moveTo(0, -.5)
        ..cubicTo(.6, -.05, .5, .42, 0, .16)
        ..cubicTo(-.5, .42, -.6, -.05, 0, -.5)
        ..close()
        ..moveTo(0, .05)
        ..lineTo(.15, .5)
        ..lineTo(-.15, .5)
        ..close();
    default:
      p
        ..addOval(Rect.fromCircle(center: const Offset(0, -.22), radius: .21))
        ..addOval(Rect.fromCircle(center: const Offset(-.23, .07), radius: .21))
        ..addOval(Rect.fromCircle(center: const Offset(.23, .07), radius: .21))
        ..moveTo(0, -.05)
        ..lineTo(.14, .5)
        ..lineTo(-.14, .5)
        ..close();
  }
  final m = Matrix4.identity()
    ..translate(o.dx, o.dy)
    ..scale(h, h);
  final path = p.transform(m.storage);
  if (outline != null) {
    c.drawPath(
        path,
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * .14
          ..strokeJoin = StrokeJoin.round);
  }
  c.drawPath(path, Paint()..color = color);
}

/// Étoile à 5 branches (joker).
void paintStar(Canvas c, Offset o, double r, Color color) {
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final a = -pi / 2 + i * pi / 5;
    final pt = o + Offset(cos(a), sin(a)) * (i.isEven ? r : r * .45);
    if (i == 0) {
      p.moveTo(pt.dx, pt.dy);
    } else {
      p.lineTo(pt.dx, pt.dy);
    }
  }
  c.drawPath(p..close(), Paint()..color = color);
}

/// Décor de la petite cible : symbole de la couleur dans chaque case encore
/// jouable, cases éteintes (14-20 et cartes déjà tirées, avec une croix).
void Function(Canvas, Offset, double) pokerBoardDecor(PracticeGame g) {
  final taken = {
    for (final code in pokerCards(g, g.current))
      if (PokerCard(code).real) code
  };
  return (c, center, r) {
    final img = _decorImage(taken, r);
    final half = r * _kDecorSpan;
    c.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: center, width: half * 2, height: half * 2),
        Paint()..filterQuality = FilterQuality.low);
  };
}

/// Le décor couvre la cible et l'anneau des numéros (r / 0,85).
const _kDecorSpan = 1.18;
ui.Image? _decorImg;
String? _decorKey;

/// Décor dessiné une fois en image (et redessiné seulement quand une carte
/// est tirée) : 80 symboles par image, c'était trop lourd pour la TV.
ui.Image _decorImage(Set<int> taken, double r) {
  final key = '${r.toStringAsFixed(1)}|${(taken.toList()..sort()).join(',')}';
  if (_decorImg != null && key == _decorKey) return _decorImg!;
  const scale = 2.0;
  final half = r * _kDecorSpan;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec)..scale(scale);
  paintPokerDecor(c, Offset(half, half), r, taken);
  final pic = rec.endRecording();
  final side = (half * 2 * scale).ceil();
  _decorImg?.dispose();
  _decorImg = pic.toImageSync(side, side);
  pic.dispose();
  _decorKey = key;
  return _decorImg!;
}

/// Valeur de carte d'un numéro (1 → A, 11 → V, 12 → D, 13 → R).
String? pokerRankLabel(int n) => switch (n) {
      1 => 'A',
      11 => 'V',
      12 => 'D',
      13 => 'R',
      _ => null,
    };

/// Symboles dans les cases jouables, cases éteintes, et valeur des têtes
/// et de l'as posée sur leur numéro.
void paintPokerDecor(Canvas c, Offset center, double r, Set<int> taken) {
  const seg = 2 * pi / 20;
  const rings = [
    (.49, .12, .32), // ♣ simple intérieur
    (.63, .49, .56), // ♦ triple
    (.86, .63, .745), // ♥ simple extérieur
    (1.0, .86, .93), // ♠ double
  ];
  for (var i = 0; i < 20; i++) {
    final n = kArcadeBoardOrder[i];
    final a0 = -pi / 2 - seg / 2 + i * seg, am = a0 + seg / 2;
    for (var s = 0; s < 4; s++) {
      final (ro, ri, rm) = rings[s];
      final off = n > 13 || taken.contains(PokerCard.codeOf(n, s));
      final o = center + Offset(cos(am), sin(am)) * r * rm;
      if (off) {
        final p = Path()
          ..arcTo(
              Rect.fromCircle(center: center, radius: r * ro), a0, seg, true)
          ..arcTo(Rect.fromCircle(center: center, radius: r * ri), a0 + seg,
              -seg, false)
          ..close();
        c.drawPath(p, Paint()..color = Colors.black.withValues(alpha: .78));
        if (n <= 13) {
          final k = r * .035;
          final x = Paint()
            ..color = Colors.white38
            ..strokeWidth = r * .012
            ..strokeCap = StrokeCap.round;
          c.drawLine(o - Offset(k, k), o + Offset(k, k), x);
          c.drawLine(o - Offset(k, -k), o + Offset(k, -k), x);
        }
        continue;
      }
      final h = r * (s == 0 || s == 2 ? .085 : .065);
      paintSuit(
          c,
          s,
          o,
          h,
          s == 1 || s == 2 ? const Color(0xFFD4102A) : const Color(0xFF111111),
          outline: Colors.white.withValues(alpha: .85));
    }
    // as et têtes : petite carte posée sur le numéro
    final label = pokerRankLabel(n);
    if (label != null) {
      final o = center + Offset(cos(am), sin(am)) * r * 1.088;
      final card = RRect.fromRectAndRadius(
          Rect.fromCenter(center: o, width: r * .15, height: r * .175),
          Radius.circular(r * .022));
      c.drawRRect(card.shift(Offset(0, r * .008)),
          Paint()..color = Colors.black.withValues(alpha: .5));
      c.drawRRect(card, Paint()..color = const Color(0xFFFFF6E0));
      c.drawRRect(
          card,
          Paint()
            ..color = const Color(0xFFE8C15A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * .012);
      paintText(c, label, o - Offset(0, r * .018), r * .1,
          const Color(0xFF16161D));
      paintText(c, '$n', o + Offset(0, r * .056), r * .05,
          const Color(0xFF7A1020));
    }
  }
}

class PokerScene extends StatefulWidget {
  final PracticeGame game;
  final Color Function(int) colorOf;
  const PokerScene({super.key, required this.game, required this.colorOf});
  @override
  State<PokerScene> createState() => _PokerSceneState();
}

class _PokerSceneState extends State<PokerScene>
    with SingleTickerProviderStateMixin, ArcadeEvents {
  @override
  PracticeGame get game => widget.game;
  late final Ticker _ticker = createTicker(_tick);
  final _repaint = ValueNotifier(0);
  int _busyUntil = 0;

  /// Début du vol de chaque carte (indice → ms) pour le joueur en cours.
  final _dealt = <int, int>{};
  int _dealPose = 0, _shuffleUntil = 0;
  String? _say;
  int _sayAt = 0;
  Map<String, dynamic>? _show;
  String _showSay = '';
  int _showAt = 0;

  /// Fin de l'abattage : il reste affiché jusqu'à la 1re fléchette de la
  /// donne suivante (au moins [_showMin]), au plus [_showMax].
  int _showUntil = 0;
  static const _showMin = 4500, _showMax = 30000;
  bool get _showing =>
      _show != null && (game.finished || _now <= _showUntil);

  // décor fixe (table + croupier + rebord) cuit en image par pose
  final _bg = <bool, ui.Image>{};
  Object? _bgKey;
  double _dpr = 1;
  (int, int)? _turn;

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    if (!PokerArt.ready) {
      PokerArt.load().then((_) {
        if (mounted) _kick(100);
      });
    }
    AudioService.instance
        .startLoop('sounds/arcade/ar_pk_room.ogg', volume: 1.2);
    if (game.actionLog.isEmpty) _shuffle(first: true);
    _turn = (game.current, game.round);
    Perf.liteNotifier.addListener(_wake);
    _wake();
  }

  @override
  void dispose() {
    Perf.liteNotifier.removeListener(_wake);
    AudioService.instance.stopLoop();
    _ticker.dispose();
    _repaint.dispose();
    for (final i in _bg.values) {
      i.dispose();
    }
    super.dispose();
  }

  /// Anime pendant [ms] (en écran allégé, rien ne tourne au repos).
  void _kick(int ms) {
    _busyUntil = max(_busyUntil, _now + ms);
    _wake();
  }

  void _wake() {
    if (!_ticker.isActive) _ticker.start();
  }

  void _tick(Duration _) {
    _repaint.value++;
    if (_now > _busyUntil) _ticker.stop();
  }

  void _talk(String text) {
    _say = text;
    _sayAt = _now;
    _kick(2800);
  }

  void _shuffle({bool first = false}) {
    _shuffleUntil = _now + 1700;
    arcadeSfx('pk_shuffle', volume: .9);
    final (d, _) = pokerDeal(game);
    _talk(first ? 'Bienvenue à ma table !' : 'Donne $d, faites vos jeux !');
    _kick(1800);
  }

  @override
  void onEvent(Map<String, dynamic> e) {
    switch (e['type']) {
      case 'card':
        if (_show != null && _now <= _showUntil) {
          _showUntil = max(_now + 700, _showAt + _showMin);
          _kick(_showUntil - _now + 100);
        }
        final code = e['code'] as int? ?? 0;
        if (e['p'] == game.current) _dealt[e['i'] as int? ?? 0] = _now;
        _dealPose = _now + 450;
        if (code != 0) {
          arcadeSfx('pk_deal');
          arcadeSfx('pk_flip', volume: .8, delayMs: 380);
        }
        final c = PokerCard(code);
        if (c.joker) {
          _talk('Un joker, belle main !');
        } else if (c.dup) {
          _talk('Celle-là, vous l\'avez déjà…');
        } else if (c.burnt) {
          _talk('Brûlée !');
        }
        _kick(900);
      case 'show':
        _show = e;
        _showAt = _now;
        _showUntil = _now + _showMax;
        final wins = (e['wins'] as List).cast<bool>();
        final names = [
          for (var i = 0; i < wins.length; i++)
            if (wins[i]) game.players[i].name
        ];
        _showSay = names.isEmpty
            ? 'Personne ne touche le pot…'
            : names.length > 1
                ? '${names.join(' et ')} se partagent le pot !'
                : '${names.first} remporte le pot !';
        arcadeSfx('pk_allin', delayMs: 300);
        arcadeSfx('pk_chips', delayMs: 900);
        if (names.isNotEmpty) arcadeSfx('pk_win', volume: .7, delayMs: 1300);
        // lignes qui arrivent puis image fixe (relancée à la fin)
        _kick(wins.length * 250 + 600);
        Future.delayed(const Duration(milliseconds: _showMax + 100), () {
          if (mounted) _kick(200);
        });
        if (!game.finished) {
          Future.delayed(const Duration(milliseconds: _showMs), () {
            if (mounted) _shuffle();
          });
        }
    }
  }

  static const _showMs = 5500;

  /// Table, croupier et rebord en une image (une seule par pose et par
  /// taille) : la TV ne redessine plus 2 fois la grande image à chaque image.
  ui.Image? background(Size s, bool dealing) {
    final key = (s, _dpr, PokerArt.ready);
    if (key != _bgKey) {
      for (final i in _bg.values) {
        i.dispose();
      }
      _bg.clear();
      _bgKey = key;
    }
    if (_bg[dealing] case final img?) return img;
    if (s.isEmpty) return null;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(_dpr);
    _PokerPainter.paintBackground(c, s, dealing);
    final pic = rec.endRecording();
    final img = pic.toImageSync(
        (s.width * _dpr).ceil(), (s.height * _dpr).ceil());
    pic.dispose();
    return _bg[dealing] = img;
  }

  @override
  Widget build(BuildContext context) {
    _dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    checkEvent();
    // nouveau joueur : ses cartes déjà posées ne revolent pas
    final turn = (game.current, game.round);
    if (turn != _turn) {
      _turn = turn;
      _dealt.clear();
      // après onEvent (même image) : on sait si un abattage vient d'arriver
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || game.finished) return;
        final wait = _show == null ? 0 : _showMs + 1900 - (_now - _showAt);
        Future.delayed(Duration(milliseconds: max(0, wait)), () {
          if (mounted && !game.finished) {
            _talk('À vous, ${game.players[game.current].name} !');
          }
        });
      });
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _PokerPainter(this),
            ),
          ),
        ),
        Positioned(
            left: 6,
            right: 6,
            bottom: 6,
            child: ScoreStrip(
                game: game,
                colorOf: widget.colorOf,
                sub: (p) {
                  final h = pokerHand(pokerCards(game, p));
                  return h.cat == 0 ? '' : h.name.toLowerCase();
                })),
      ]),
    );
  }
}

class _PokerPainter extends CustomPainter {
  final _PokerSceneState st;
  _PokerPainter(this.st) : super(repaint: st._repaint);

  PracticeGame get g => st.game;

  /// Décor fixe : table, croupier (pose), rebord / sabot / rack devant lui.
  static void paintBackground(Canvas c, Size s, bool dealing) {
    final k = max(s.width / 1280, s.height / 714);
    final ox = (s.width - 1280 * k) / 2, oy = (s.height - 714 * k) / 2;
    Offset p(double x, double y) => Offset(ox + x * k, oy + y * k);
    final table = PokerArt.table;
    final dst = Rect.fromLTWH(ox, oy, 1280 * k, 714 * k);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (table != null) {
      c.drawImageRect(
          table,
          Rect.fromLTWH(0, 0, table.width.toDouble(), table.height.toDouble()),
          dst,
          paint);
    } else {
      c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF0C4A2D));
    }
    final dealerFoot = p(700, 342), h = 262 * k;
    final sprite = dealing ? PokerArt.deal : PokerArt.wait;
    if (sprite != null) {
      final w = h * sprite.width / sprite.height;
      c.drawImageRect(
          sprite,
          Rect.fromLTWH(
              0, 0, sprite.width.toDouble(), sprite.height.toDouble()),
          Rect.fromLTWH(dealerFoot.dx - w / 2 - (dealing ? 6 : 0),
              dealerFoot.dy - h, w, h),
          paint);
    }
    if (table != null) {
      c.save();
      final clip = Path()
        ..addRect(Rect.fromLTRB(0, p(0, 338).dy, s.width, s.height))
        ..addRect(
            Rect.fromLTWH(p(586, 316).dx, p(586, 316).dy, 222 * k, 60 * k))
        ..addRect(
            Rect.fromLTWH(p(504, 300).dx, p(504, 300).dy, 74 * k, 60 * k));
      c.clipPath(clip);
      c.drawImageRect(
          table,
          Rect.fromLTWH(0, 0, table.width.toDouble(), table.height.toDouble()),
          dst,
          paint);
      c.restore();
    }
  }

  @override
  void paint(Canvas c, Size s) {
    final now = _PokerSceneState._now;
    final k = max(s.width / 1280, s.height / 714);
    final ox = (s.width - 1280 * k) / 2, oy = (s.height - 714 * k) / 2;
    Offset p(double x, double y) => Offset(ox + x * k, oy + y * k);
    final dealerFoot = p(700, 342), dealerH = 262 * k;
    final dealing = now < st._dealPose ||
        (now < st._shuffleUntil && ((st._shuffleUntil - now) ~/ 280).isEven);
    final bg = st.background(s, dealing);
    if (bg != null) {
      c.drawImageRect(
          bg,
          Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble()),
          Offset.zero & s,
          Paint()..filterQuality = FilterQuality.low);
    }

    // main du joueur en cours, au centre du tapis
    final felt = p(640, 426);
    final cw = 108 * k, ch = 151 * k, gap = 12 * k;
    final player = g.current;
    final cards = pokerCards(g, player);
    final hand = pokerHand(cards);
    final color = st.widget.colorOf(player);
    final hand0 =
        Offset(dealerFoot.dx - dealerH * .3, dealerFoot.dy - dealerH * .45);
    for (var i = 0; i < 6; i++) {
      final slot = Rect.fromLTWH(
          felt.dx - (6 * cw + 5 * gap) / 2 + i * (cw + gap),
          felt.dy - ch / 2 - 8 * k,
          cw,
          ch);
      if (i >= cards.length) {
        final open = i < (pokerDeal(g).$2) * 3;
        _dashed(c, slot, open ? Colors.white38 : Colors.white12, k);
        continue;
      }
      final start = st._dealt[i];
      final t = start == null ? 1.0 : ((now - start) / 520).clamp(0.0, 1.0);
      final used = hand.used.contains(i);
      _flyingCard(c, PokerCard(cards[i]), hand0, slot, t,
          glow: used && hand.cat > 0 ? color : null,
          dim: hand.cat > 0 && !used && t >= 1);
    }
    // joueur + main
    final y = felt.dy + ch / 2 + 24 * k;
    final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(felt.dx, y), width: 520 * k, height: 44 * k),
        Radius.circular(22 * k));
    c.drawRRect(pill, Paint()..color = Colors.black.withValues(alpha: .6));
    c.drawCircle(Offset(pill.left + 22 * k, y), 9 * k, Paint()..color = color);
    paintText(c, g.players[player].name.toUpperCase(),
        Offset(pill.left + 40 * k, y), 26 * k, Colors.white,
        align: TextAlign.left, maxWidth: 220 * k);
    paintText(
        c,
        hand.cat == 0 ? 'RIEN' : '${hand.name}  +${PokerHand.points[hand.cat]}',
        Offset(pill.right - 18 * k, y),
        (hand.cat >= 6 ? 21 : 26) * k,
        hand.cat == 0 ? Colors.white38 : const Color(0xFFFFD34F),
        align: TextAlign.right,
        maxWidth: 300 * k);
    // donne / tour
    final (d, tr) = pokerDeal(g);
    if (!st._showing) {
      paintText(c, 'DONNE $d / ${g.roundLimit! ~/ 2} · TOUR $tr / 2',
          Offset(s.width / 2, 18), 16, const Color(0xFFE8C15A),
          shadow: true);
    }

    _bubble(c, s, now,
        Offset(dealerFoot.dx + dealerH * .22, dealerFoot.dy - dealerH * .98));
    _showdown(c, s, now);
  }

  void _dashed(Canvas c, Rect r, Color color, double k) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(8 * k)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        c.drawPath(m.extractPath(d, d + 5), paint);
      }
    }
  }

  void _flyingCard(Canvas c, PokerCard card, Offset from, Rect slot, double t,
      {Color? glow, bool dim = false}) {
    final e = 1 - pow(1 - t, 3).toDouble();
    final x = from.dx + (slot.left - from.dx) * e;
    final y = from.dy + (slot.top - from.dy) * e - sin(e * pi) * 30;
    final sc = .5 + .5 * e;
    final w = slot.width * sc, h = slot.height * sc;
    final flip = t < .72 ? -1.0 : cos((1 - (t - .72) / .28) * pi);
    c.save();
    c.translate(x + w / 2, y + h / 2);
    c.rotate((1 - e) * -.9);
    c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(-w / 2 + 3, -h / 2 + 5, w, h),
            Radius.circular(w * .08)),
        Paint()..color = Colors.black.withValues(alpha: .35));
    c.scale(max(.03, flip.abs()), 1);
    c.translate(-w / 2, -h / 2);
    if (glow != null && flip > 0) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(0, 0, w, h), Radius.circular(w * .08)),
          Paint()
            ..color = glow
            ..maskFilter =
                MaskFilter.blur(BlurStyle.outer, Perf.lite ? 4 : 12));
    }
    if (flip < 0) {
      cardBack(c, Size(w, h));
    } else {
      cardFace(c, card, Size(w, h));
      if (dim) {
        c.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(0, 0, w, h), Radius.circular(w * .08)),
            Paint()..color = Colors.black.withValues(alpha: .5));
      }
    }
    c.restore();
  }

  void _bubble(Canvas c, Size s, int now, Offset at) {
    final say = st._say;
    if (say == null ||
        now - st._sayAt > 2600 ||
        st._showing) {
      return;
    }
    final a = (min(1, (now - st._sayAt) / 150) *
            min(1, (2600 - (now - st._sayAt)) / 300))
        .toDouble();
    final tp = TextPainter(
        text: TextSpan(
            text: say,
            style: const TextStyle(
                fontFamily: Tv.font,
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: Color(0xFF16161D))),
        textDirection: TextDirection.ltr,
        maxLines: 1)
      ..layout(maxWidth: s.width * .5);
    final x = min(at.dx, s.width - tp.width - 30);
    final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, max(4, at.dy), tp.width + 22, tp.height + 12),
        const Radius.circular(12));
    c.saveLayer(
        null, Paint()..color = Colors.white.withValues(alpha: a.clamp(0, 1)));
    c.drawRRect(r, Paint()..color = Colors.white.withValues(alpha: .95));
    c.drawPath(
        Path()
          ..moveTo(r.left + 10, r.bottom)
          ..lineTo(r.left + 2, r.bottom + 10)
          ..lineTo(r.left + 24, r.bottom)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: .95));
    tp.paint(c, Offset(r.left + 11, r.top + 6));
    c.restore();
  }

  /// Abattage : toutes les mains de la donne, gains, meilleure main.
  void _showdown(Canvas c, Size s, int now) {
    final e = st._show;
    if (e == null) return;
    final age = now - st._showAt;
    if (!st._showing) return;
    c.drawRect(
        Offset.zero & s, Paint()..color = Colors.black.withValues(alpha: .62));
    paintText(
        c, 'ABATTAGE !', Offset(s.width / 2, 22), 24, const Color(0xFFE8C15A),
        shadow: true);
    paintText(c, st._showSay, Offset(s.width / 2, 44), 14, Colors.white,
        shadow: true);
    if (!g.finished && age > _PokerSceneState._showMin) {
      paintText(c, 'LANCE POUR LA DONNE SUIVANTE', Offset(s.width - 16, 22),
          11, Colors.white60,
          align: TextAlign.right);
    }
    final hands =
        (e['hands'] as List).map((h) => (h as List).cast<int>()).toList();
    final gains = (e['gains'] as List).cast<int>();
    final wins = (e['wins'] as List).cast<bool>();
    final n = hands.length;
    final top = 58.0, bottom = s.height - 56;
    final rowH = min(100.0, (bottom - top) / n);
    for (var i = 0; i < n; i++) {
      final a = ((age - i * 250) / 300).clamp(0.0, 1.0);
      if (a <= 0) continue;
      final y = top + i * rowH;
      final row = RRect.fromRectAndRadius(
          Rect.fromLTWH(14, y + 2, s.width - 28, rowH - 6),
          const Radius.circular(10));
      c.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: a));
      c.drawRRect(
          row,
          Paint()
            ..color = wins[i]
                ? const Color(0xFFFFD34F).withValues(alpha: .16)
                : Colors.black.withValues(alpha: .45));
      if (wins[i]) {
        c.drawRRect(
            row,
            Paint()
              ..color = const Color(0xFFFFD34F)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      }
      final h = pokerHand(hands[i]);
      final fs = min(22.0, rowH * .26);
      paintText(c, g.players[i].name.toUpperCase(), Offset(28, y + rowH * .32),
          fs, st.widget.colorOf(i),
          align: TextAlign.left, shadow: true, maxWidth: s.width * .3);
      paintText(c, h.name, Offset(28, y + rowH * .66), fs * .85,
          h.cat > 0 ? const Color(0xFFFFD34F) : Colors.white38,
          align: TextAlign.left, shadow: true, maxWidth: s.width * .34);
      final ids = h.used.isNotEmpty
          ? h.used
          : [
              for (var j = 0; j < hands[i].length; j++)
                if (PokerCard(hands[i][j]).real) j
            ].take(5).toList();
      // cartes entre les noms et les gains (jamais sous « MEILLEURE MAIN »)
      final left = s.width * .36, right = s.width - 150;
      final cww = min((rowH - 18) * .7, (right - left) / 5 - 6),
          chh = cww / .7;
      for (var j = 0; j < ids.length; j++) {
        c.save();
        c.translate(left + j * (cww + 6), y + (rowH - 4 - chh) / 2);
        cardFace(c, PokerCard(hands[i][ids[j]]), Size(cww, chh));
        c.restore();
      }
      paintText(c, '+${gains[i]}', Offset(s.width - 30, y + rowH * .4),
          fs * 1.3, wins[i] ? const Color(0xFFFFD34F) : Colors.white,
          align: TextAlign.right, shadow: true);
      if (wins[i]) {
        paintText(c, 'MEILLEURE MAIN +50', Offset(s.width - 30, y + rowH * .75),
            fs * .6, const Color(0xFFFFD34F),
            align: TextAlign.right, maxWidth: 120);
      }
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_PokerPainter old) => true;
}

/// Dos de carte illustré.
void cardBack(Canvas c, Size s) {
  final r =
      RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width * .08));
  c.drawRRect(r, Paint()..color = const Color(0xFF7A1020));
  final img = PokerArt.back;
  if (img != null) {
    c.save();
    c.clipRRect(r);
    c.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(
            -s.width * .03, -s.height * .03, s.width * 1.06, s.height * 1.06),
        Paint()..filterQuality = FilterQuality.medium);
    c.restore();
  }
}

const _pips = {
  2: [(.5, .18), (.5, .82)],
  3: [(.5, .18), (.5, .5), (.5, .82)],
  4: [(.3, .18), (.7, .18), (.3, .82), (.7, .82)],
  5: [(.3, .18), (.7, .18), (.5, .5), (.3, .82), (.7, .82)],
  6: [(.3, .18), (.7, .18), (.3, .5), (.7, .5), (.3, .82), (.7, .82)],
  7: [
    (.3, .18),
    (.7, .18),
    (.5, .34),
    (.3, .5),
    (.7, .5),
    (.3, .82),
    (.7, .82)
  ],
  8: [
    (.3, .18),
    (.7, .18),
    (.5, .34),
    (.3, .5),
    (.7, .5),
    (.5, .66),
    (.3, .82),
    (.7, .82)
  ],
  9: [
    (.3, .18),
    (.7, .18),
    (.3, .39),
    (.7, .39),
    (.5, .5),
    (.3, .61),
    (.7, .61),
    (.3, .82),
    (.7, .82)
  ],
  10: [
    (.3, .18),
    (.7, .18),
    (.5, .29),
    (.3, .39),
    (.7, .39),
    (.3, .61),
    (.7, .61),
    (.5, .71),
    (.3, .82),
    (.7, .82)
  ],
};

/// Face d'une carte (vraie carte : index dans les coins, motifs, portraits
/// des figures) ; joker, carte brûlée, déjà tirée ou ratée.
void cardFace(Canvas c, PokerCard card, Size s) {
  final w = s.width, h = s.height;
  final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(w * .08));
  if (card.miss || card.burnt || card.dup) {
    c.drawRRect(r, Paint()..color = const Color(0xD9140A08));
    c.drawRRect(
        r.deflate(1),
        Paint()
          ..color = card.miss ? Colors.white24 : const Color(0xFFFF7A2A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    paintText(
        c,
        card.miss
            ? 'RATÉ'
            : card.dup
                ? 'DÉJÀ'
                : 'BRÛLÉE',
        Offset(w / 2, h * .45),
        w * .22,
        card.miss ? Colors.white54 : const Color(0xFFFFAE6A));
    if (!card.miss) {
      paintText(c, card.burnt ? '${card.code - 200}' : card.label,
          Offset(w / 2, h * .66), w * .18, const Color(0xFFFFAE6A));
    }
    return;
  }
  c.drawRRect(r, Paint()..color = const Color(0xFFFDFBF4));
  c.drawRRect(
      r.deflate(.5),
      Paint()
        ..color = Colors.black26
        ..style = PaintingStyle.stroke);
  if (card.joker) {
    final inner = r.deflate(3);
    c.drawRRect(
        inner,
        Paint()
          ..shader = const LinearGradient(
                  colors: [Color(0xFF3A2A05), Color(0xFF120C02)])
              .createShader(Offset.zero & s));
    c.drawRRect(
        inner.deflate(3),
        Paint()
          ..color = const Color(0xFFFFD34F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    paintStar(c, Offset(w / 2, h * .44), w * .3, const Color(0xFFFFD34F));
    paintText(
        c, 'JOKER', Offset(w / 2, h * .8), w * .2, const Color(0xFFFFD34F));
    return;
  }
  final col = card.red ? const Color(0xFFC8182A) : const Color(0xFF15151C);
  for (final rot in [0.0, pi]) {
    c.save();
    c.translate(w / 2, h / 2);
    c.rotate(rot);
    c.translate(-w / 2, -h / 2);
    paintText(c, card.label, Offset(w * .16, h * .13), w * .34, col);
    paintSuit(c, card.suit, Offset(w * .16, h * .32), w * .2, col);
    c.restore();
  }
  final n = card.number;
  if (n > 10) {
    final f = Rect.fromLTWH(w * .27, h * .1, w * .46, h * .8);
    final img = switch (n) {
      11 => PokerArt.jack,
      12 => PokerArt.queen,
      _ => PokerArt.king
    };
    if (img != null) {
      c.save();
      c.clipRRect(RRect.fromRectAndRadius(f, const Radius.circular(3)));
      c.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          f,
          Paint()..filterQuality = FilterQuality.medium);
      c.restore();
    }
    c.drawRRect(
        RRect.fromRectAndRadius(f, const Radius.circular(3)),
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke);
    paintSuit(
        c, card.suit, Offset(f.right - w * .1, f.top + w * .12), w * .14, col);
  } else if (n == 1) {
    paintSuit(c, card.suit, Offset(w / 2, h * .52), w * .55, col);
  } else {
    final size = n <= 3
        ? .26
        : n <= 6
            ? .22
            : .17;
    for (final (px, py) in _pips[n]!) {
      final o = Offset(w * (.5 + (px - .5) * .68), h * (.5 + (py - .5) * .86));
      c.save();
      c.translate(o.dx, o.dy);
      if (py > .5) c.rotate(pi);
      paintSuit(c, card.suit, Offset.zero, w * size, col);
      c.restore();
    }
  }
}
