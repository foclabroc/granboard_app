import 'dart:math';
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio.dart';
import '../game/darts_game.dart';
import '../game/match.dart';
import '../game/practice.dart';
import '../players.dart';
import 'baked.dart';
import 'dartboard.dart';
import 'game_theme.dart';
import 'theme.dart';
import 'widgets.dart';
import 'remote.dart';

/// Intro « retransmission TV » au lancement d'une partie (4 s, maquette
/// `intro_tv.html` choisie par foclabroc) : bandes en biseau, bandeau du jeu
/// (famille, nom, règles + nombre de joueurs), joueurs qui arrivent à droite
/// dans l'ordre de jeu, grande cible discrète qui tourne derrière, « GAME
/// ON ! ». Toucher ou une fléchette = passée. Aussi sur l'écran TV.
class GameIntro {
  GameIntro._();

  /// Faux en test (l'intro couvrirait l'écran de jeu).
  static bool enabled = true;

  /// Réglage « Intro des parties » (pref `game_intro_v1`, envoyé à la TV).
  static final on = ValueNotifier<bool>(true);
  static const _pref = 'game_intro_v1';

  static const duration = Duration(milliseconds: 4000);

  /// L'annonce et le bandeau du 1er joueur attendent la fin de l'intro.
  static const delay = Duration(milliseconds: 3700);

  static OverlayEntry? _entry;
  static bool get showing => _entry != null;

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      on.value = p.getBool(_pref) ?? true;
    } catch (_) {}
  }

  static Future<void> set(bool v) async {
    on.value = v;
    try {
      (await SharedPreferences.getInstance()).setBool(_pref, v);
    } catch (_) {}
  }

  /// Vrai si l'intro sera jouée pour [game] (partie pas commencée).
  static bool wants(DartsGame game, {bool? remoteOn}) =>
      enabled && (remoteOn ?? on.value) && game.actionLog.isEmpty;

  static void show(BuildContext context, DartsGame game) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    hide();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _IntroView(
        data: IntroData.of(game),
        onDone: () {
          if (identical(_entry, entry)) _entry = null;
          if (entry.mounted) entry.remove();
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
    // 2 sons choisis par foclabroc sur Pixabay, tirés au hasard
    AudioService.instance
        .playFile(kIntroSounds[_rnd.nextInt(kIntroSounds.length)], volume: .85);
  }

  static final _rnd = Random();

  /// Fond de l'intro posé dans l'écran de jeu lui-même avant qu'elle
  /// n'arrive (le jeu ne se montre plus une fraction de seconde avant).
  static Widget cover(DartsGame game) => IgnorePointer(
      child: CustomPaint(
          painter: _StaticBgPainter(IntroData.of(game).col),
          size: Size.infinite));

  /// Le cache peut partir : le fond de l'intro est opaque au-dessus.
  static const coverFor = Duration(milliseconds: 450);

  /// « Energy Stomps Logo » (alexzavesa, 3,3 → 7,4 s) et « Intro Podcast »
  /// (dariocoiro, dès 0,3 s) : le temps fort tombe sur GAME ON (2,7 s).
  static const kIntroSounds = ['sounds/intro.ogg', 'sounds/intro2.ogg'];

  static void hide() {
    final e = _entry;
    _entry = null;
    if (e != null && e.mounted) e.remove();
  }
}

/// Intro dessinée figée à plusieurs instants (presque invisible) pendant
/// le chargement : effets préparés, la 1re vraie intro ne saccade pas
/// (surtout sur la TV, en Skia).
class GameIntroWarmup extends StatelessWidget {
  const GameIntroWarmup({super.key});

  static const _data = IntroData(
    family: '01',
    name: '501',
    rules: 'DOUBLE OUT',
    players: [
      (id: 'guest-1', name: 'JOUEUR', color: Color(0xFFE8303A)),
      (id: 'guest-2', name: 'JOUEUR', color: Color(0xFF2F7BFF)),
    ],
    col: Color(0xFFF2B705),
    col2: Color(0xFFFFE08A),
  );

  @override
  Widget build(BuildContext context) => Stack(children: [
        for (final t in const [.15, .4, .7, .92])
          Positioned.fill(
              child: _IntroView(data: _data, onDone: () {}, still: t)),
      ]);
}

/// Ce que montre l'intro.
class IntroData {
  final String family;
  final String name;
  final String rules;
  final List<({String id, String name, Color color})> players;
  final Color col;
  final Color col2;
  const IntroData(
      {required this.family,
      required this.name,
      required this.rules,
      required this.players,
      required this.col,
      required this.col2});

  factory IntroData.of(DartsGame g) {
    final skin = GameSkins.ofGame(g);
    final family = switch (g) {
      MatchGame() => 'MEDLEY',
      PracticeGame() => kPracticeInfo[g.settings.kind]?.party == true
          ? 'PARTY'
          : 'ENTRAÎNEMENT',
      _ => g.kind == 'cricket' ? 'CRICKET' : '01',
    };
    final name = g is MatchGame ? 'MEDLEY' : g.title.toUpperCase();
    final store = PlayerStore.instance;
    return IntroData(
      family: family,
      name: name,
      rules: g.rulesLabel.toUpperCase(),
      players: [
        for (final p in g.players)
          (id: p.id, name: p.name, color: store.colorOf(p.id))
      ],
      col: skin.accent,
      col2: skin.glow,
    );
  }

  String get count =>
      '${players.length} JOUEUR${players.length > 1 ? 'S' : ''}';
}

class _IntroView extends StatefulWidget {
  final IntroData data;
  final VoidCallback onDone;

  /// Image figée à cet instant (0-1), pour préparer les effets au démarrage.
  final double? still;
  const _IntroView({required this.data, required this.onDone, this.still});

  @override
  State<_IntroView> createState() => _IntroViewState();
}

class _IntroViewState extends State<_IntroView>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: GameIntro.duration, value: widget.still ?? 0)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });

  @override
  void initState() {
    super.initState();
    if (widget.still == null) _c.forward();
  }

  /// Textes cuits une seule fois en images (plus à chaque image).
  _IntroText? _textCache;

  _IntroText get _text => _textCache!;

  late final Widget _staticPaint =
      CustomPaint(painter: _StaticBgPainter(widget.data.col));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_textCache != null) return;
    // Pixels réels par unité de la zone 960 × 540 (mise à l'échelle comprise)
    final mq = MediaQuery.of(context);
    final fit = min(mq.size.width / 960, mq.size.height / 540);
    _textCache = _IntroText(widget.data, max(1.0, mq.devicePixelRatio * fit));
  }

  @override
  void dispose() {
    _c.dispose();
    _textCache?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    return Material(
      type: MaterialType.transparency,
      child: SkipKeys(
          onSkip: widget.onDone,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onDone,
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final t = _c.value * GameIntro.duration.inMilliseconds / 1000;
                final out = _eIn(_prog(t, 3.5, 4.0));
                return Stack(children: [
                  // fond fixe (noir teinté + vignette) : dessiné une seule fois
                  // fond fixe en fondu (0,25 s) : plus d'écran noir d'un coup
                  // avant que le bandeau arrive ; disparaît aussi en fondu
                  Positioned.fill(
                      child: Baked(
                          opacity: _eOut(_prog(t, 0, .25)) *
                              (1 - _prog(t, 3.6, 4.0)),
                          child: _staticPaint)),
                  // bandes plein écran : débordent de la zone 16:9
                  Positioned.fill(
                      child: CustomPaint(
                          painter: _BgPainter(t, out, d.col, d.col2))),
                  // contenu dessiné en 960 × 540 puis mis à l'échelle
                  Positioned.fill(
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: SizedBox(
                        width: 960,
                        height: 540,
                        child: Stack(clipBehavior: Clip.none, children: [
                          // grande cible cuite en image : légère, aussi sur la TV
                          _bigBoard(t, out),
                          Positioned.fill(
                              child: CustomPaint(
                                  painter: _TitlePainter(t, out, d, _text))),
                          ..._plates(t, out, d),
                        ]),
                      ),
                    ),
                  ),
                ]);
              },
            ),
          )),
    );
  }

  /// Grande cible discrète qui tourne lentement derrière les joueurs.
  Widget _bigBoard(double t, double out) {
    const r = 440.0;
    return Positioned(
      left: 960 * .66 - r,
      top: 270 - r,
      width: r * 2,
      height: r * 2,
      child: Baked(
        opacity: .11 * _prog(t, 0, .7) * (1 - out),
        angle: -.3 + t * .06,
        scale: 1 + out * .3,
        child: DartboardPreview(skin: BoardSkin.current.value, size: r * 2),
      ),
    );
  }

  /// Joueurs à droite, un par un, dans l'ordre de jeu.
  List<Widget> _plates(double t, double out, IntroData d) {
    final ps = d.players;
    final h = min(56.0, (540 - 90) / ps.length - 8);
    final top = 270 - ps.length * (h + 8) / 2;
    const x0 = 960 * .66, w = 960 * .3;
    return [
      Positioned(
        left: x0,
        top: top - 34,
        child: Opacity(
          opacity: _prog(t, 1.1, 1.3) * (1 - out),
          child: Text('ORDRE DE JEU', style: Tv.title(22, color: d.col)),
        ),
      ),
      for (var i = 0; i < ps.length; i++)
        () {
          final q = _eOut(_prog(t, 1.2 + i * .12, 1.55 + i * .12));
          final p = ps[i];
          return Positioned(
            left: x0 - 26,
            top: top + i * (h + 8),
            width: w + 26,
            height: h,
            // cartouche cuit une fois, seulement glissé / fondu
            child: Baked(
              opacity: q * (1 - out),
              offset: Offset((1 - q) * 360 + out * 400, 0),
              child: Row(children: [
                SizedBox(
                  width: 26,
                  child: Text('${i + 1}',
                      textAlign: TextAlign.center,
                      style: Tv.title(h * .4, color: Colors.white54)),
                ),
                Expanded(child: _Plate(p.id, p.name, p.color, h)),
              ]),
            ),
          );
        }(),
    ];
  }
}

/// Cartouche d'un joueur : biseau, liseré et dégradé à sa couleur, photo,
/// nom et rang.
class _Plate extends StatelessWidget {
  final String id;
  final String name;
  final Color color;
  final double h;
  const _Plate(this.id, this.name, this.color, this.h);

  @override
  Widget build(BuildContext context) {
    return Transform(
      transform: Matrix4.skewX(-.18),
      alignment: Alignment.center,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [
            Color.lerp(const Color(0xE6080A0F), color, .45)!,
            const Color(0xD9080A0F),
          ]),
          border: Border(left: BorderSide(color: color, width: 7)),
        ),
        padding: const EdgeInsets.only(left: 10, right: 10),
        child: Transform(
          transform: Matrix4.skewX(.18),
          alignment: Alignment.center,
          child: Row(children: [
            PlayerAvatar(name: name, color: color, size: h * .72, id: id),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(name.toUpperCase(),
                        maxLines: 1,
                        style: Tv.title(h * .44, color: Colors.white)),
                  ),
                  if (h >= 34) RankChip(id, size: h * .2),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

double _prog(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);
double _eOut(double x) => 1 - pow(1 - x, 3).toDouble();
double _eIn(double x) => x * x * x;
double _eExpo(double x) => x >= 1 ? 1 : 1 - pow(2, -10 * x).toDouble();
double _eBack(double x, [double s = 1.8]) =>
    1 + (s + 1) * pow(x - 1, 3) + s * pow(x - 1, 2);

/// Fond : noir teinté + 5 bandes en biseau qui traversent l'écran.
class _BgPainter extends CustomPainter {
  final double t, out;
  final Color col, col2;
  _BgPainter(this.t, this.out, this.col, this.col2);

  @override
  void paint(Canvas c, Size s) {
    final k = s.height / 540;
    for (var i = 0; i < 5; i++) {
      final p = _eExpo(_prog(t, .05 + i * .05, .55 + i * .05));
      final x = -s.width + p * s.width * 2.2 - out * s.width * 2;
      c.save();
      c.translate(x, 0);
      c.transform(Float64List.fromList(
          [1, 0, 0, 0, -.45, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));
      c.drawRect(
          Rect.fromLTWH(i * 90 * k, 0, (20 + i * 6) * k, s.height),
          Paint()
            ..color = i.isOdd
                ? col.withValues(alpha: .9)
                : col2.withValues(alpha: .5));
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_BgPainter o) => o.t != t;
}

/// Fond fixe de l'intro : noir teinté + vignette (une seule fois).
class _StaticBgPainter extends CustomPainter {
  final Color col;
  _StaticBgPainter(this.col);

  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    c.drawRect(r, Paint()..color = const Color(0xFF05060A));
    c.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(
            colors: [col.withValues(alpha: .22), Colors.transparent],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(r));
    c.drawRect(
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [Colors.transparent, Colors.black.withValues(alpha: .5)],
            stops: const [.45, 1],
          ).createShader(r));
  }

  @override
  bool shouldRepaint(_StaticBgPainter o) => o.col != col;
}

/// Textes de l'intro cuits une fois en images (à la définition de
/// l'écran) : chaque image de l'animation ne fait que les poser, avec leur
/// opacité, sans mise en page ni flou.
class _TextImage {
  final ui.Image image;

  /// Taille en unités de la zone 960 × 540, marge comprise.
  final Size size;
  _TextImage(this.image, this.size);

  /// Dessine centré sur [o], avec une opacité.
  void draw(Canvas c, Offset o, double alpha) {
    if (alpha <= 0) return;
    c.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Rect.fromCenter(center: o, width: size.width, height: size.height),
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0))
          ..filterQuality = FilterQuality.low);
  }
}

class _IntroText {
  final _TextImage family, title, line, go;
  _IntroText._(this.family, this.title, this.line, this.go);

  static TextPainter _tp(String s, TextStyle st) => TextPainter(
      text: TextSpan(text: s, style: st), textDirection: TextDirection.ltr)
    ..layout();

  /// [paint] dessine dans une zone de [size] (unités 960 × 540).
  static _TextImage _bake(
      Size size, double ratio, void Function(Canvas) paint) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(ratio);
    paint(c);
    final pic = rec.endRecording();
    final img = pic.toImageSync((size.width * ratio).ceil().clamp(1, 4096),
        (size.height * ratio).ceil().clamp(1, 4096));
    pic.dispose();
    return _TextImage(img, size);
  }

  static _TextImage _bakeText(TextPainter tp, double ratio, double pad,
          {List<(TextPainter, Offset)> under = const []}) =>
      _bake(Size(tp.width + pad * 2, tp.height + pad * 2), ratio, (c) {
        for (final (p, o) in under) {
          p.paint(c, Offset(pad, pad) + o);
        }
        tp.paint(c, Offset(pad, pad));
      });

  factory _IntroText(IntroData d, double ratio) {
    const bw0 = _TitlePainter.bw0;
    var px = 118.0;
    var title = _tp(d.name, Tv.title(px, color: Colors.white));
    if (title.width > bw0 * .86) {
      px *= bw0 * .86 / title.width;
      title = _tp(d.name, Tv.title(px, color: Colors.white));
    }
    final shadow = _tp(d.name, Tv.title(px, color: Colors.black));
    final rules =
        d.rules.length > 34 ? '${d.rules.substring(0, 33)}…' : d.rules;
    final line = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(children: [
          TextSpan(
              text: rules.isEmpty ? '' : '$rules  ·  ',
              style: Tv.title(24, color: Colors.white)),
          TextSpan(text: d.count, style: Tv.title(24, color: d.col)),
        ]))
      ..layout(maxWidth: bw0 - 20);
    // Lueur de GAME ON : flou calculé une seule fois, dans l'image
    final go = _tp(
        'GAME ON !',
        Tv.title(50, color: d.col)
            .copyWith(shadows: [Shadow(color: d.col, blurRadius: 25)]));
    return _IntroText._(
      _bakeText(_tp(d.family, Tv.title(28, color: d.col2)), ratio, 4),
      _bakeText(title, ratio, 8, under: [(shadow, const Offset(4, 4))]),
      _bakeText(line, ratio, 4),
      _bakeText(go, ratio, 40),
    );
  }

  void dispose() {
    for (final i in [family, title, line, go]) {
      i.image.dispose();
    }
  }
}

/// Bandeau du jeu (gauche), règles + nombre de joueurs, reflet, GAME ON.
class _TitlePainter extends CustomPainter {
  final double t, out;
  final IntroData d;
  final _IntroText text;
  _TitlePainter(this.t, this.out, this.d, this.text);

  static const cx = 960 * .34, cy = 230.0, bw0 = 960 * .56;

  @override
  void paint(Canvas c, Size s) {
    final a = 1 - out;
    // bandeau en biseau qui s'ouvre
    final p = _eExpo(_prog(t, .35, .85)), bw = bw0 * p;
    c.save();
    c.translate(cx, cy);
    c.transform(Float64List.fromList(
        [1, 0, 0, 0, -.18, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));
    final band = Rect.fromLTWH(-bw / 2, -62, max(bw, .1), 124);
    c.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(colors: [
            d.col.withValues(alpha: a),
            d.col2.withValues(alpha: a)
          ]).createShader(band));
    c.drawRect(Rect.fromLTWH(-bw / 2, 62, bw, 44),
        Paint()..color = Colors.black.withValues(alpha: a));
    c.restore();
    // famille
    final f = _prog(t, .55, .8);
    if (f > 0) {
      text.family.draw(c, Offset(cx, cy - 92 - (1 - f) * 20), f * a);
    }
    // nom du jeu qui se dévoile de gauche à droite
    final tp = _eOut(_prog(t, .6, 1.1));
    if (tp > 0 && a > 0) {
      c.save();
      c.clipRect(Rect.fromLTWH(cx - bw0 / 2, cy - 70, bw0 * tp, 140));
      // l'ombre (décalée de 4, 4) est dans l'image, centrée sur le titre
      text.title.draw(c, const Offset(cx, cy - 6), a);
      c.restore();
    }
    // règles · N JOUEURS
    final rp = _prog(t, 1.0, 1.4);
    if (rp > 0) text.line.draw(c, const Offset(cx, cy + 84), rp * a);
    // reflet qui balaie le bandeau
    final sw = _prog(t, 1.6, 2.2);
    if (sw > 0 && sw < 1) {
      final x = cx - bw0 / 2 - 100 + sw * (bw0 + 200);
      const r = Rect.fromLTWH(cx - bw0 / 2 - 60, cy - 62, bw0 + 120, 124);
      c.drawRect(
          r,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = LinearGradient(colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: .35),
              Colors.white.withValues(alpha: 0),
            ], stops: [
              ((x - 70 - r.left) / r.width).clamp(0.0, 1.0),
              ((x - r.left) / r.width).clamp(0.0, 1.0),
              ((x + 70 - r.left) / r.width).clamp(0.0, 1.0),
            ]).createShader(r));
    }
    // GAME ON !
    final gp = _prog(t, 2.7, 3.0);
    if (gp > 0 && a > 0) {
      final sc = _eBack(gp, 3);
      c.save();
      c.translate(cx, cy + 160);
      c.scale(sc, sc);
      text.go.draw(c, Offset.zero, a);
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_TitlePainter o) => o.t != t;
}
