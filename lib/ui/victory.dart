// Écran de victoire : podium illustré (`assets/themes/podium.jpg`, Gemini),
// les 3 premiers montent sur leur marche avec photo, nom et score, pluie
// de confettis aux couleurs des joueurs. Posé par-dessus les résultats de
// tous les jeux (téléphone et TV) ; un toucher ou quelques secondes le
// ferment et laissent les statistiques.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../audio.dart';
import '../game/cricket.dart';
import '../game/darts_game.dart';
import '../game/match.dart';
import '../game/practice.dart';
import '../game/x01.dart';
import '../players.dart';
import '../format.dart';
import 'theme.dart';
import 'widgets.dart';
import 'remote.dart';

/// Une place du podium : un joueur, ou une équipe.
class PodiumEntry {
  final List<X01Player> players;
  final String score;
  const PodiumEntry(this.players, this.score);
  String get name => players.map((p) => p.name).join(' & ');
}

/// Les places du podium (meilleur d'abord, 3 au plus).
List<PodiumEntry> podiumOf(DartsGame game) {
  final out = <PodiumEntry>[];
  switch (game) {
    case X01Game g:
      if (g.settings.teamPlay) {
        final teams = [...g.teams]..sort((a, b) {
            final wa = g.winners.any((i) => g.players[i].team == a) ? 0 : 1;
            final wb = g.winners.any((i) => g.players[i].team == b) ? 0 : 1;
            if (wa != wb) return wa - wb;
            return g.teamRemaining(a).compareTo(g.teamRemaining(b));
          });
        for (final t in teams) {
          final r = g.teamRemaining(t);
          out.add(PodiumEntry([
            for (final p in g.players)
              if (p.team == t) p
          ], r == 0 ? 'GAGNÉ' : 'RESTE $r'));
        }
      } else {
        final idx = List.generate(g.players.length, (i) => i)
          ..sort((a, b) {
            final wa = g.winners.contains(a) ? 0 : 1;
            final wb = g.winners.contains(b) ? 0 : 1;
            if (wa != wb) return wa - wb;
            final k = g.stateOf(a).remaining.compareTo(g.stateOf(b).remaining);
            if (k != 0) return k;
            return g.stateOf(b).average.compareTo(g.stateOf(a).average);
          });
        for (final i in idx) {
          final st = g.stateOf(i);
          out.add(PodiumEntry([
            g.players[i]
          ], 'MOY. ${st.average.fr(1)}${st.remaining == 0 ? '' : ' · RESTE ${st.remaining}'}'));
        }
      }
    case CricketGame g:
      for (final side in g.sideRanking) {
        out.add(PodiumEntry(
            [
              for (final (i, p) in g.players.indexed)
                if (g.sideOf(i) == side) p
            ],
            g.variant.scoring
                ? plural(g.scoreOf(side), 'POINT')
                : plural(g.closedMarks(side), 'MARQUE')));
      }
    case MatchGame m:
      final idx = List.generate(m.players.length, (i) => i)
        ..sort((a, b) {
          final w =
              (m.winners.contains(a) ? 0 : 1) - (m.winners.contains(b) ? 0 : 1);
          if (w != 0) return w;
          return m.legWinsOf(b).compareTo(m.legWinsOf(a));
        });
      for (final i in idx) {
        out.add(PodiumEntry([m.players[i]], plural(m.legWinsOf(i), 'LEG')));
      }
    case PracticeGame g:
      for (final i in g.ranking) {
        out.add(PodiumEntry([g.players[i]], g.scoreText(i).toUpperCase()));
      }
  }
  return out.take(3).toList();
}

/// Écran de victoire posé au-dessus de [child] (la page des résultats).
class VictoryIntro extends StatefulWidget {
  final DartsGame game;
  final bool tv;
  final Widget child;
  const VictoryIntro(
      {super.key, required this.game, required this.child, this.tv = false});

  /// Coupé dans les tests (sauf ceux de l'écran de victoire).
  static bool enabled = true;

  /// Durée avant de laisser les statistiques.
  static const stay = Duration(seconds: 9);

  @override
  State<VictoryIntro> createState() => _VictoryIntroState();
}

class _VictoryIntroState extends State<VictoryIntro>
    with TickerProviderStateMixin {
  late final List<PodiumEntry> _entries = podiumOf(widget.game);
  late bool _show =
      VictoryIntro.enabled && widget.game.finished && _entries.isNotEmpty;
  late final AnimationController _in = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2600));
  late final AnimationController _out = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450));
  late final AnimationController _fall =
      AnimationController(vsync: this, duration: const Duration(seconds: 6));
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!_show) return;
    _in.forward();
    if (!Perf.lite) _fall.repeat();
    _timer = Timer(VictoryIntro.stay, _close);
    AudioService.instance.playFile('sounds/arcade/ar_crowd.ogg', volume: .55);
  }

  void _close() {
    if (!mounted || !_show || _out.isAnimating) return;
    _timer?.cancel();
    _out.forward().then((_) {
      if (mounted) setState(() => _show = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _in.dispose();
    _out.dispose();
    _fall.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return widget.child;
    return Stack(children: [
      widget.child,
      Positioned.fill(
        child: FadeTransition(
          opacity: ReverseAnimation(_out),
          child: SkipKeys(
              onSkip: _close,
              child: GestureDetector(
                key: const Key('victory'),
                behavior: HitTestBehavior.opaque,
                onTap: _close,
                child: Material(
                  color: Colors.black,
                  child: ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: _sw,
                        height: _sh,
                        child: AnimatedBuilder(
                          animation: Listenable.merge([_in, _fall]),
                          builder: (context, _) => _stage(),
                        ),
                      ),
                    ),
                  ),
                ),
              )),
        ),
      ),
    ]);
  }

  static const _sw = 1280.0, _sh = 714.0;

  /// Haut des marches dans l'image (centre x, haut y) : 1er, 2e, 3e.
  static const _steps = [Offset(640, 428), Offset(395, 478), Offset(885, 513)];

  /// Apparition : le 3e, puis le 2e, puis le 1er.
  double _appear(int place) {
    final start = [.42, .22, .04][place];
    return ((_in.value - start) / .3).clamp(0.0, 1.0);
  }

  Widget _stage() {
    final store = PlayerStore.instance;
    final winner = _entries.first;
    final colors = [
      for (final e in _entries)
        for (final p in e.players) store.colorOf(p.id)
    ];
    final title = (_in.value / .25).clamp(0.0, 1.0);
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
          child: Image.asset('assets/themes/podium.jpg',
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) =>
                  const ColoredBox(color: Color(0xFF0B1020)))),
      // voile en haut pour le titre
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.center,
              colors: [Colors.black.withValues(alpha: .6), Colors.transparent],
            ),
          ),
        ),
      ),
      for (var place = _entries.length - 1; place >= 0; place--)
        _place(place, _entries[place]),
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            painter: _ConfettiPainter(
                t: _fall.value, colors: colors, count: Perf.lite ? 0 : 90),
          ),
        ),
      ),
      // titre
      Positioned(
        left: 0,
        right: 0,
        top: 44,
        child: Opacity(
          opacity: title,
          child: Transform.translate(
            offset: Offset(0, -30 * (1 - title)),
            child: Column(children: [
              Text('VICTOIRE !',
                  style: Tv.title(30, color: Tv.gold).copyWith(
                      letterSpacing: 8,
                      shadows: const [
                        Shadow(blurRadius: 18, color: Colors.black)
                      ])),
              const SizedBox(height: 2),
              FittedBox(
                child: Text(winner.name.toUpperCase(),
                    key: const Key('victory-name'),
                    style: Tv.title(66, color: Colors.white)
                        .copyWith(height: 1, shadows: [
                      Shadow(
                          blurRadius: 30,
                          color: store
                              .colorOf(winner.players.first.id)
                              .withValues(alpha: .9)),
                      const Shadow(blurRadius: 8, color: Colors.black),
                    ])),
              ),
              const SizedBox(height: 4),
              Text(widget.game.title.toUpperCase(),
                  style: Tv.label(20).copyWith(
                      color: Colors.white70,
                      letterSpacing: 4,
                      shadows: const [
                        Shadow(blurRadius: 8, color: Colors.black)
                      ])),
            ]),
          ),
        ),
      ),
      if (!widget.tv)
        Positioned(
          right: 28,
          bottom: 24,
          child: Opacity(
            opacity: ((_in.value - .8) / .2).clamp(0.0, 1.0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Tv.gold, width: 2),
              ),
              child:
                  Text('VOIR LES STATS', style: Tv.title(20, color: Tv.gold)),
            ),
          ),
        ),
    ]);
  }

  Widget _place(int place, PodiumEntry e) {
    final a = _appear(place);
    if (a <= 0) return const SizedBox();
    final step = _steps[place];
    final store = PlayerStore.instance;
    final size =
        (place == 0 ? 132.0 : 108.0) * (e.players.length > 1 ? .72 : 1);
    final color = store.colorOf(e.players.first.id);
    final pop = Curves.elasticOut.transform(a);
    return Positioned(
      left: step.dx - 170,
      width: 340,
      bottom: _sh - step.dy + 4,
      child: Opacity(
        opacity: a.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: .4 + .6 * pop,
          alignment: Alignment.bottomCenter,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final p in e.players)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: store.colorOf(p.id), width: size * .05),
                      boxShadow: [
                        BoxShadow(
                            color: store.colorOf(p.id).withValues(alpha: .7),
                            blurRadius: 26),
                      ],
                    ),
                    child: PlayerAvatar(
                        name: p.name,
                        color: store.colorOf(p.id),
                        size: size,
                        id: p.id),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(maxWidth: 330),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  Color.lerp(color, Colors.black, .2)!,
                  Color.lerp(color, Colors.black, .5)!,
                ]),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white24),
              ),
              child: FittedBox(
                child: Text(e.name.toUpperCase(),
                    style: Tv.title(place == 0 ? 34 : 28, color: Colors.white)),
              ),
            ),
            const SizedBox(height: 4),
            Text(e.score,
                style: Tv.title(place == 0 ? 26 : 22, color: Tv.gold).copyWith(
                    color: Tv.gold,
                    shadows: const [
                      Shadow(blurRadius: 8, color: Colors.black)
                    ])),
          ]),
        ),
      ),
    );
  }
}

/// Confettis qui tombent en boucle (positions calculées, pas d'état).
class _ConfettiPainter extends CustomPainter {
  final double t;
  final List<Color> colors;
  final int count;
  _ConfettiPainter(
      {required this.t, required this.colors, required this.count});

  @override
  void paint(Canvas c, Size s) {
    if (count == 0) return;
    final pal = [...colors, Tv.gold, const Color(0xFFFFF1B8)];
    for (var i = 0; i < count; i++) {
      final r = Random(i * 7919);
      final speed = .6 + r.nextDouble() * .8;
      final y = ((t * speed + r.nextDouble()) % 1) * (s.height + 60) - 30;
      final sway = sin((t * 6 + r.nextDouble()) * pi * 2) * 18;
      final x = r.nextDouble() * s.width + sway;
      final spin = (t * 12 * (r.nextBool() ? 1 : -1) + r.nextDouble()) * pi;
      c.save();
      c.translate(x, y);
      c.rotate(spin);
      c.scale(1, cos(spin * 1.3).abs() * .8 + .2);
      c.drawRect(const Rect.fromLTWH(-6, -3.5, 12, 7),
          Paint()..color = pal[i % pal.length]);
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter o) => o.t != t;
}
