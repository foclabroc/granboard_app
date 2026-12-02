import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../audio.dart';
import '../game/darts_game.dart';
import '../players.dart';
import '../server.dart';
import '../ui/cricket_view.dart' show CricketStyle;
import '../ui/dartboard.dart';
import '../ui/ring_anim.dart';
import '../ui/award.dart';
import '../ui/game_fx.dart';
import '../ui/game_page.dart' show NextMatchChip, gameView, resultsPageFor;
import '../tournament.dart';
import '../ui/theme.dart';
import '../ui/turn_banner.dart';
import '../ui/game_intro.dart';
import '../ui/game_theme.dart';
import '../ui/wallpaper.dart';
import '../ui/tournament_page.dart' show TvTournamentView;
import 'tv_client.dart';
import 'tv_gfx.dart';
import '../ui/boot_page.dart' show warmPlayers;
import 'next_up.dart';
import 'screen_cam.dart';
import 'tv_idle.dart';

/// Écran TV : affiche le code du salon, puis ce que le téléphone envoie
/// (attente, partie, résultats). Tout se pilote depuis le téléphone.
class TvHome extends StatefulWidget {
  final TvClient? client; // injecté en test
  final VoidCallback? onPhoneMode; // « utiliser en mode téléphone »
  final String phoneModeLabel;
  final String deviceName; // « TV » ou « Tablette »
  const TvHome(
      {super.key,
      this.client,
      this.onPhoneMode,
      this.deviceName = 'TV',
      this.phoneModeLabel = 'MODE TÉLÉPHONE'});

  @override
  State<TvHome> createState() => _TvHomeState();
}

class _TvHomeState extends State<TvHome> {
  late final TvClient client =
      widget.client ?? TvClient(deviceName: widget.deviceName);
  late final ScreenCam _cam = ScreenCam(client);
  String? _screen;

  /// Vidéo impossible à lire sur cet écran : message en bas (8 s).
  String? _videoError;
  Timer? _videoErrorTimer;

  final _videoErrorsShown = <String>{};

  void _onVideoError(String e) {
    if (!mounted) return;
    final msg = videoErrorSummary(e, camera: _cam.role != null);
    // Une seule fois par soirée pour la même erreur (le son du coup est
    // joué quand même)
    if (!_videoErrorsShown.add(msg)) return;
    _videoErrorTimer?.cancel();
    setState(() => _videoError = msg);
    _videoErrorTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _videoError = null);
    });
  }

  @override
  void initState() {
    super.initState();
    AwardPlayer.onError = _onVideoError;
    WakelockPlus.enable().catchError((_) {});
    client.addListener(_onState);
    GbServer.mediaAuth = () => client.mediaToken;
    _cam.update(client.state?['cam'] as Map?);
    if (widget.client == null) client.start();
    AudioService.instance.startMusic();
  }

  @override
  void dispose() {
    client.removeListener(_onState);
    if (AwardPlayer.onError == _onVideoError) AwardPlayer.onError = null;
    _videoErrorTimer?.cancel();
    _cam.dispose();
    if (widget.client == null) client.dispose();
    super.dispose();
  }

  void _onState() {
    final s = client.state;
    final colors = s?['colors'];
    if (colors is Map) {
      final sent = {
        for (final e in colors.entries)
          '${e.key}': Color((e.value as num).toInt())
      };
      // Les couleurs de la partie, telles que le téléphone les a choisies
      PlayerStore.instance.remoteColors
        ..clear()
        ..addAll(sent);
      PlayerStore.instance.gameColors
        ..clear()
        ..addAll(sent);
    }
    if (colors is Map) {
      PlayerStore.instance.ensureRatings(colors.keys.map((k) => '$k'));
    }
    // Le téléphone choisit quel appareil joue le son
    AudioService.instance.muted = s != null && s['sound'] == false;
    // … et le style de la cible
    if (s?['skin'] is String) {
      BoardSkin.current.value = BoardSkin.byId(s!['skin']);
    }
    // … l'animation du contour de la cible
    if (s?['ring'] is String) {
      RingAnim.current.value = RingAnim.byId(s!['ring']);
    }
    // … la cible de chaque joueur (et celle de l'écran en attente)
    if (s?['boards'] is Map) {
      PlayerBoards.instance
          .applyRemote(s!['boards'], s['idleBoard'] as String?);
    }
    // … et la mise en page du Cricket
    if (s?['cricket'] is String) {
      CricketStyle.current.value = CricketStyle.fix(s!['cricket']);
    }
    if (s?['wall'] is String) Wallpaper.instance.applyFromPhone(s!['wall']);
    if (s?['calls'] is bool) AudioService.instance.dartCalls = s!['calls'];
    // animations complètes ou allégées (choix du téléphone ; allégées tant
    // qu'aucun téléphone n'a rien dit)
    if (s?['anim'] is bool) Perf.lite = !(s!['anim'] as bool);
    if (s?['tease'] is bool) AudioService.instance.teasing = s!['tease'];
    if (s?['names'] is bool) AudioService.instance.turnNames = s!['names'];
    // moteur de rendu et décodeur vidéo de l'écran (Android TV)
    TvGfx.apply(s?['gfx']);
    if (s?['pron'] is Map) {
      AudioService.instance.pronunciations
        ..clear()
        ..addAll((s!['pron'] as Map).map((k, v) => MapEntry('$k', '$v')));
    }
    // musique des menus : le même morceau que le téléphone
    if (s?['music'] case {'t': final String t, 'n': final num n}) {
      AudioService.instance.followMusic(t, n.toInt());
    }
    // caméra de la tablette sur la TV (cet écran filme ou affiche)
    _cam.update(s?['cam'] as Map?);
    final screen = s?['screen'] as String?;
    if (screen != _screen) {
      // Partie quittée (abandon, retour à l'attente) : l'annonce du tour qui
      // attendait ne part plus (« X, à toi » après l'abandon). Pas vers les
      // résultats : l'annonce de la victoire continue.
      if (_screen == 'game' && screen != 'results') {
        AudioService.instance.hush();
        AwardPlayer.stop();
        TurnBanner.hide();
        GameIntro.hide();
      }
      _screen = screen;
      if (screen == 'game') {
        AudioService.instance.stopMusic();
      } else {
        AudioService.instance.startMusic();
      }
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = client.state;
    final screen = s?['screen'];
    Widget body;
    if (screen == 'game' && s?['game'] is Map) {
      body = _TvGame(state: s!, code: client.code);
    } else if (screen == 'results' && s?['game'] is Map) {
      final g = gameFromJson(Map<String, dynamic>.from(s!['game'] as Map));
      body = KeyedSubtree(
        key: ValueKey(canonicalJson(s['game']).hashCode),
        child: GameThemeScope(
            skin: GameSkins.ofGame(g), child: resultsPageFor(g, tv: true)),
      );
    } else if (screen == 'tournament' && s?['tournament'] is Map) {
      body = TvTournamentView(
          tournament: Tournament.fromJson(
              Map<String, dynamic>.from(s!['tournament'] as Map)));
    } else if (screen == 'lobby') {
      body = _Lobby(
          host: '${s?['host'] ?? ''}',
          ids: [
            for (final i in (s?['ids'] as List?) ?? const [])
              if (i is num) i.toInt()
          ],
          client: client,
          onPhoneMode: widget.onPhoneMode,
          phoneModeLabel: widget.phoneModeLabel);
    } else {
      body = _CodeScreen(
          client: client,
          deviceName: widget.deviceName,
          onPhoneMode: widget.onPhoneMode,
          phoneModeLabel: widget.phoneModeLabel);
    }
    return Scaffold(
      body: TvBackground(
        child: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              body,
              ScreenCamLayer(cam: _cam),
              if (_videoError case final e?)
                Positioned(
                  left: 12,
                  bottom: 12,
                  right: 12,
                  child: IgnorePointer(
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Container(
                        key: const ValueKey('video-error'),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Tv.red),
                        ),
                        child: Text('VIDÉO IMPOSSIBLE SUR CET ÉCRAN : $e',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: Tv.label(13, color: Tv.text)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Code à entrer sur le téléphone ───

class _CodeScreen extends StatelessWidget {
  final TvClient client;
  final VoidCallback? onPhoneMode;
  final String phoneModeLabel;
  final String deviceName;
  const _CodeScreen(
      {required this.client,
      required this.deviceName,
      this.onPhoneMode,
      this.phoneModeLabel = 'MODE TÉLÉPHONE'});

  @override
  Widget build(BuildContext context) {
    final code = client.code;
    return Row(
      children: [
        Expanded(
          flex: 5,
          child: Center(
            child: LayoutBuilder(
              builder: (context, c) => FloatingBoard(
                  size: (c.maxHeight * 0.7).clamp(100.0, c.maxWidth * 0.9)),
            ),
          ),
        ),
        Expanded(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.only(right: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShaderMask(
                  shaderCallback: (r) => Tv.goldGradient.createShader(r),
                  child: Text('FOCLABOARD',
                      style: Tv.title(56, color: Colors.white)
                          .copyWith(letterSpacing: 5)),
                ),
                Text('ÉCRAN ${deviceName.toUpperCase()}',
                    style: Tv.label(18, color: Tv.text)),
                const SizedBox(height: 24),
                if (code == null)
                  Text(client.error ?? 'Connexion au serveur…',
                      style: Tv.title(24, color: Tv.red))
                else ...[
                  if (client.lanOnly)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                          'SANS INTERNET : LE TÉLÉPHONE DOIT ÊTRE SUR LE MÊME WI-FI',
                          maxLines: 2,
                          style: Tv.label(15, color: Tv.goldLight)),
                    ),
                  Text('SUR LE TÉLÉPHONE : ACCUEIL › TV › ENTRE CE CODE',
                      maxLines: 2, style: Tv.label(15, color: Tv.muted)),
                  const SizedBox(height: 12),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      children: [
                        for (final ch in code.split(''))
                          Container(
                            width: 84,
                            height: 104,
                            margin: const EdgeInsets.only(right: 12),
                            decoration: BoxDecoration(
                              color: Colors.black,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Tv.gold, width: 3),
                              boxShadow: [
                                BoxShadow(
                                    color: Tv.gold.withValues(alpha: 0.3),
                                    blurRadius: 24)
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Text(ch,
                                style: Tv.title(72, color: Tv.goldLight)),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      autofocus: true,
                      onPressed: client.newCode,
                      icon: const Icon(Icons.refresh),
                      label: const Text('NOUVEAU CODE'),
                    ),
                    if (onPhoneMode != null) ...[
                      TextButton.icon(
                        onPressed: onPhoneMode,
                        icon: const Icon(Icons.smartphone),
                        label: Text(phoneModeLabel),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Attente d'une partie ───

class _Lobby extends StatelessWidget {
  final String host;
  final List<int> ids;
  final TvClient client;
  final VoidCallback? onPhoneMode; // tablette : revenir en mode téléphone
  final String phoneModeLabel;
  const _Lobby(
      {required this.host,
      required this.ids,
      required this.client,
      this.onPhoneMode,
      this.phoneModeLabel = 'MODE TÉLÉPHONE'});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(flex: 3, child: TvTopPanel()),
              Expanded(
                flex: 4,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // tous les jeux qui défilent (à la place de la cible)
                    const Expanded(child: GameShowcase()),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ShaderMask(
                        shaderCallback: (r) => Tv.goldGradient.createShader(r),
                        child: Text('FOCLABOARD',
                            style: Tv.title(48, color: Colors.white)
                                .copyWith(letterSpacing: 5)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        host.isEmpty
                            ? 'EN ATTENTE D\'UNE PARTIE…'
                            : 'RELIÉ À ${host.toUpperCase()} · EN ATTENTE D\'UNE PARTIE…',
                        style: Tv.label(16, color: Tv.text),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(flex: 3, child: TvRecentPanel(ids: ids)),
            ],
          ),
        ),
        Positioned(right: 16, bottom: 10, child: _Corner(client: client)),
        if (onPhoneMode != null)
          Positioned(
            left: 8,
            bottom: 0,
            child: TextButton.icon(
              key: const ValueKey('lobby-phone-mode'),
              onPressed: onPhoneMode,
              icon: const Icon(Icons.smartphone, size: 16),
              label: Text(phoneModeLabel, style: Tv.label(13)),
            ),
          ),
      ],
    );
  }
}

/// Code et état du relais, en petit dans un coin.
class _Corner extends StatelessWidget {
  final TvClient client;
  const _Corner({required this.client});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 10, color: client.live ? Tv.green : Tv.gold),
        const SizedBox(width: 6),
        Text('CODE ${client.code ?? '—'}', style: Tv.label(13)),
        if (TvGfx.label case final g when g.isNotEmpty) ...[
          const SizedBox(width: 10),
          Text(g, style: Tv.label(11, color: Tv.muted)),
        ],
      ],
    );
  }
}

// ─── Partie : rejoue les actions envoyées par le téléphone ───

class _TvGame extends StatefulWidget {
  final Map<String, dynamic> state;
  final String? code;
  const _TvGame({required this.state, this.code});

  @override
  State<_TvGame> createState() => _TvGameState();
}

class _TvGameState extends State<_TvGame> {
  final _splash = GlobalKey<GameSplashState>();
  late final _fx = GameFx(_splash, haptics: false);
  DartsGame? _game;
  String? _sig;

  // Écran de jeu gardé tel quel tant que rien de visible n'a changé : un
  // état qui ne change que la musique, la caméra ou le son ne le
  // reconstruit pas (le widget identique arrête la reconstruction).
  Widget? _view;
  Object? _viewKey;

  @override
  void initState() {
    super.initState();
    _update(first: true);
  }

  @override
  void didUpdateWidget(_TvGame old) {
    super.didUpdateWidget(old);
    if (!identical(old.state, widget.state)) _update();
  }

  /// Applique les nouvelles actions une à une ; effets seulement pour la
  /// dernière (pas de rafale de sons après une coupure).
  void _update({bool first = false}) {
    final j = Map<String, dynamic>.from(widget.state['game'] as Map);
    // Ordre des champs indifférent (le serveur le change, pas le Wi-Fi)
    final sig = canonicalJson({'s': j['settings'], 'p': j['players']});
    final actions = [for (final a in (j['actions'] as List? ?? const [])) '$a'];
    final g = _game;
    if (g == null || sig != _sig) {
      _sig = sig;
      _game = gameFromJson(j);
      // photos téléchargées puis décodées d'avance
      warmPlayers(context, _game!.players.map((p) => p.id));
      if (actions.isEmpty) {
        // intro de la partie (si le téléphone l'a gardée), puis l'annonce
        final intro = GameIntro.wants(_game!,
            remoteOn: widget.state['intro'] is bool
                ? widget.state['intro'] as bool
                : true);
        _introCover = intro;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (intro && mounted) {
            GameIntro.show(context, _game!);
            Future.delayed(GameIntro.coverFor, () {
              if (mounted) setState(() => _introCover = false);
            });
          }
          _fx.start(_game!, delay: intro ? GameIntro.delay : Duration.zero);
        });
      }
      return;
    }
    final old = g.actionLog;
    final extends_ = actions.length >= old.length &&
        List.generate(old.length, (i) => old[i] == actions[i]).every((x) => x);
    if (!extends_) {
      _game = gameFromJson(j); // annulation côté téléphone : sans effet
      return;
    }
    // Effets pour la dernière vraie action (fléchette ou suivant), pas pour
    // un temps de tour « t:… » ou un changement de cible « c:… »
    var fx = actions.length - 1;
    while (fx >= old.length && parseLogEntry(actions[fx]) == null) {
      fx--;
    }
    for (var i = old.length; i < actions.length; i++) {
      final a = actions[i];
      if (!g.applyLogEntry(a) || i != fx || first) continue;
      // Après l'image en cours : _update tourne pendant la construction de
      // l'écran, où ni la vidéo (Overlay) ni les annonces ne peuvent
      // s'afficher
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(_game, g)) _fx.afterAction(g, a);
      });
    }
  }

  Widget _gameView(DartsGame g) {
    final s = widget.state;
    final key = (
      g,
      g.actionLog.length,
      canonicalJson(
          [s['colors'], s['boards'], s['skin'], s['cricket'], s['anim']]),
      Tv.current,
    );
    if (_view == null || key != _viewKey) {
      _viewKey = key;
      // Couche à part : le bandeau du haut et l'écran de jeu ne se
      // redessinent pas l'un l'autre
      _view = RepaintBoundary(child: gameView(g, _splash));
    }
    return _view!;
  }

  /// Fond de l'intro par-dessus le jeu jusqu'à ce qu'elle soit là.
  bool _introCover = false;

  @override
  Widget build(BuildContext context) {
    final body = GameThemeScope(
        skin: GameSkins.ofGame(_game!), child: _themedBuild(context));
    // toujours une pile : le jeu garde son état quand le cache part
    return Stack(children: [
      Positioned.fill(child: body),
      if (_introCover) Positioned.fill(child: GameIntro.cover(_game!)),
    ]);
  }

  Widget _themedBuild(BuildContext context) {
    final g = _game!;
    final limit = g.roundLimit;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
          child: Row(
            children: [
              // À gauche : jeu, règles, joueur suivant (place restante
              // laissée à droite de ce bloc) ; manche et code collés à droite
              Expanded(
                child: LayoutBuilder(builder: (context, box) {
                  // Parts maximales de la largeur : le joueur suivant passe
                  // avant les règles, qui prennent le reste
                  final w = box.maxWidth;
                  final next = widget.state['next'] is String && !g.finished;
                  return Row(
                    children: [
                      // Nom du jeu : rétréci s'il est long (Cut Throat caché,
                      // Le Chat et la Souris…), jamais coupé
                      ConstrainedBox(
                        constraints: BoxConstraints(
                            maxWidth: min(next ? 150 : 220, w * 0.3)),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(g.title.toUpperCase(),
                              maxLines: 1, style: Tv.title(30, color: Tv.gold)),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Flexible(
                        child: Text(g.rulesLabel.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Tv.label(14)),
                      ),
                      const SizedBox(width: 12),
                      NextUpChip(
                          game: g,
                          scale: 1.2,
                          maxWidth: min(280 * 1.2, w * (next ? 0.35 : 0.45))),
                      if (next) ...[
                        const SizedBox(width: 12),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: w * 0.3),
                          child: NextMatchChip(
                              text: widget.state['next'] as String, scale: 1.3),
                        ),
                      ],
                    ],
                  );
                }),
              ),
              const SizedBox(width: 12),
              Text(
                limit == null
                    ? 'MANCHE ${g.round}'
                    : 'MANCHE ${g.round}/$limit',
                style: Tv.title(22),
              ),
              const SizedBox(width: 16),
              Text(widget.code == null ? 'SPECTATEUR' : 'CODE ${widget.code}',
                  style: Tv.label(12)),
            ],
          ),
        ),
        Expanded(child: _gameView(g)),
      ],
    );
  }
}

/// JSON aux clés triées : même texte quel que soit l'ordre des champs
/// (le serveur, en jsonb, les réordonne ; l'envoi par le Wi-Fi non).
String canonicalJson(Object? v) {
  Object? sort(Object? x) => switch (x) {
        Map m => {
            for (final k in (m.keys.map((k) => '$k').toList()..sort()))
              k: sort(m[k])
          },
        List l => [for (final e in l) sort(e)],
        _ => x,
      };
  return jsonEncode(sort(v));
}

/// Erreur du lecteur vidéo en clair : l'essentiel d'un long message
/// d'ExoPlayer (décodeur, format accepté ou non), et si la caméra d'un autre
/// écran tourne en même temps (elle occupe le décodeur vidéo de la TV).
String videoErrorSummary(String e, {bool camera = false}) {
  final parts = <String>[];
  if (RegExp(r'format_supported=(\w+)').firstMatch(e) case final m?) {
    parts.add(switch (m[1]) {
      'YES' => 'format accepté mais décodeur en échec',
      'NO_EXCEEDS_CAPABILITIES' => 'vidéo trop lourde pour le décodeur',
      'NO_UNSUPPORTED_TYPE' || 'NO' => 'format refusé',
      _ => 'format ${m[1]}',
    });
  }
  if (RegExp(r'(Decoder init failed|decoder failed|Decoder failed)[^,)]*')
          .firstMatch(e)
      case final m?) {
    parts.add(m[0]!);
  }
  if (RegExp(r'(OMX|c2)\.[\w.]+').firstMatch(e) case final m?
      when !parts.any((p) => p.contains(m[0]!))) {
    parts.add(m[0]!);
  }
  // Dernière cause donnée par le lecteur (copie locale de video_player_android)
  final causes = e.split(' | cause: ');
  if (causes.length > 1) {
    var c = causes.last
        .trim()
        .replaceFirst(RegExp(r'^[\w.$]+(Exception|Error): '), '');
    if (c.length > 110) c = '${c.substring(0, 110)}…';
    if (c.isNotEmpty && !parts.any((p) => c.contains(p) || p.contains(c))) {
      parts.add(c);
    }
  }
  if (camera) parts.add('caméra en cours');
  if (parts.isEmpty) {
    // la cause est en général à la fin du message
    return e.length > 160 ? '…${e.substring(e.length - 160)}' : e;
  }
  return parts.join(' · ');
}

/// Une partie affichée comme sur un écran, à partir de son état
/// ({game, next…}) : spectateur d'une partie en ligne.
class TvGameView extends StatelessWidget {
  final Map<String, dynamic> state;
  const TvGameView({super.key, required this.state});

  @override
  Widget build(BuildContext context) => _TvGame(state: state);
}
