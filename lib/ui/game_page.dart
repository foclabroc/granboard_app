import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio.dart';
import '../board_lights.dart';
import '../game/bot.dart';
import '../game_save.dart';
import '../board_service.dart';
import '../game/cricket.dart';
import '../game/darts_game.dart';
import '../game/match.dart';
import '../game/practice.dart';
import 'arcade/common.dart' show arcadeEvent;
import '../game/x01.dart';
import '../granboard.dart';
import '../online/live.dart';
import '../online/online.dart';
import '../online/video.dart';
import '../server.dart';
import 'online_page.dart' show waitForAnswer;
import '../players.dart';
import '../tv_link.dart';
import 'award.dart';
import 'cricket_view.dart';
import 'dartboard.dart';
import 'match_view.dart';
import 'practice_view.dart';
import 'game_fx.dart';
import 'results_page.dart';
import 'rules.dart';
import 'setup_page.dart' show kTeamColors, kTeamNames;
import 'sound_settings.dart';
import 'theme.dart';
import 'turn_banner.dart';
import 'game_intro.dart';
import '../game/personas.dart';
import 'boot_page.dart' show warmPlayers;
import 'widgets.dart';
import '../format.dart';
import '../tournament.dart';
import 'game_theme.dart';
import 'victory.dart';
import 'remote.dart';

/// Partie en cours (01 / Freeze avec [settings] + [players], ou [game] déjà
/// prêt : Cricket…).
/// Option « AUTO » : joueur suivant tout seul 5 s après les 3 fléchettes
/// (réglage du téléphone, bouton AUTO en haut de chaque partie).
class AutoNext {
  static const delay = Duration(seconds: 5);
  static const _pref = 'auto_next_v1';
  static final on = ValueNotifier<bool>(false);

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    on.value = p.getBool(_pref) ?? false;
  }

  static Future<void> set(bool v) async {
    on.value = v;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_pref, v);
  }
}

class GamePage extends StatefulWidget {
  final X01Settings? settings;
  final List<X01Player>? players;
  final DartsGame? game;

  /// Partie en ligne : salle partagée avec l'adversaire ([game] vient d'elle).
  final OnlineRoom? online;

  /// Match d'un tournoi à la maison : appelé une fois la partie finie quand
  /// on revient au tableau (bouton « TABLEAU » ou retour).
  final void Function(DartsGame game)? onTournamentEnd;

  /// Tournoi : le match suivant, affiché pendant la partie (et sur la TV).
  /// En ligne, il est lu au tableau du serveur.
  final String? nextMatch;

  /// Tournoi à la maison : {uid, r, s}, gardé avec la partie pour la reprise.
  final Map<String, dynamic>? tournament;
  const GamePage(
      {super.key,
      this.settings,
      this.players,
      this.game,
      this.online,
      this.onTournamentEnd,
      this.nextMatch,
      this.tournament})
      : assert(game != null || (settings != null && players != null));

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  late DartsGame game =
      widget.game ?? X01Game(widget.settings!, widget.players!);
  OnlineRoom? get _room => widget.online;
  VideoCall? _video;
  int _roomVersion = 0;
  late final StreamSubscription<BoardEvent> _sub;
  final _splash = GlobalKey<GameSplashState>();
  late final _fx = GameFx(_splash);
  final audio = AudioService.instance;

  @override
  void initState() {
    super.initState();
    _sub = BoardService.instance.events.listen(_onEvent);
    AutoNext.on.addListener(_onAutoChanged);
    PlayerStore.instance.setGameColors([for (final p in game.players) p.id]);
    audio.stopMusic();
    // photos téléchargées puis décodées d'avance
    WidgetsBinding.instance.addPostFrameCallback((_) =>
        mounted ? warmPlayers(context, game.players.map((p) => p.id)) : null);
    PlayerStore.instance.ensureRatings(game.players.map((p) => p.id));
    // Intro « retransmission TV » d'une partie pas commencée (pas en
    // reprise) : l'annonce du 1er joueur et le joueur virtuel attendent
    final intro = GameIntro.wants(game);
    _introCover = intro;
    _fx.start(game, delay: intro ? GameIntro.delay : Duration.zero);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (intro && mounted) {
        GameIntro.show(context, game);
        Future.delayed(GameIntro.coverFor, () {
          if (mounted) setState(() => _introCover = false);
        });
      }
      _pushTv();
      if (intro) {
        _botTimer = Timer(GameIntro.delay, _scheduleBot);
      } else {
        _scheduleBot();
      }
    });
    _loadNext();
    OnlineService.instance.inGame++;
    final room = _room;
    if (room != null) {
      _roomVersion = room.gameVersion;
      room.addListener(_onRoom);
      if (OnlineRoom.videoEnabled) _video = VideoCall(room)..start();
    }
  }

  /// Télécommande : la page a le focus tant qu'aucun bouton n'est choisi ;
  /// OK / Entrée = SUIVANT (RÉSULTATS à la fin), les flèches vont aux
  /// boutons.
  final _pageFocus = FocusNode(debugLabel: 'game-page');

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent || FocusManager.instance.primaryFocus != node) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.gameButtonA) {
      game.finished ? _results() : _next();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _pageFocus.dispose();
    _botTimer?.cancel();
    _autoTimer?.cancel();
    _absentTimer?.cancel();
    AutoNext.on.removeListener(_onAutoChanged);
    AwardPlayer.stop();
    TurnBanner.hide();
    GameIntro.hide();
    BoardLights.instance.clear();
    _sub.cancel();
    // Partie abandonnée : la musique des menus revient (les résultats la
    // relancent aussi)
    audio.startMusic();
    // Partie quittée avant la fin (tournoi, appli fermée…) : plus en direct
    if (_room == null && !game.finished) LiveCast.instance.end();
    final online = OnlineService.instance;
    if (online.inGame > 0) online.inGame--;
    final room = _room;
    if (room != null) {
      room.removeListener(_onRoom);
      _video?.close();
      room.leave().whenComplete(online.ping);
    }
    super.dispose();
  }

  // ─── Partie en ligne ───

  /// C'est à ce téléphone de jouer (toujours vrai hors ligne).
  bool get _canAct {
    final room = _room;
    if (room == null) return !_botTurn || _botMove;
    final g = game;
    if (g is MatchGame && g.betweenLegs) return true;
    // Joueur d'une maison partie : son tour passe tout seul, la cible de
    // la maison qui le remplace ne compte pas pour lui
    final id = g.currentPlayer.id;
    return room.mine(id) && !room.absent(id);
  }

  DateTime _lastHint = DateTime(2000);

  void _notMyTurn() {
    final now = DateTime.now();
    if (now.difference(_lastHint) < const Duration(seconds: 3)) return;
    _lastHint = now;
    HapticFeedback.heavyImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 2),
          content: Text('C\'est au tour de ${game.currentPlayer.name}')));
  }

  // ─── Bot ───

  Timer? _botTimer;
  bool _botMove = false;
  final _botRnd = Random();

  bool get _hasHuman => game.players.any((p) => !isBotId(p.id));

  /// Au bot de jouer (jamais en ligne). Entre 2 legs, il n'enchaîne que
  /// s'il n'y a que des bots (sinon c'est « LEG SUIVANT »).
  bool get _botTurn {
    final g = game;
    if (_room != null || g.finished) return false;
    if (g is MatchGame && g.betweenLegs) return !_hasHuman;
    return isBotId(g.currentPlayer.id);
  }

  void _scheduleBot() {
    _botTimer?.cancel();
    if (!_botTurn) return;
    final g = game;
    // 3 s après le tour du joueur virtuel : on a le temps de voir ses
    // fléchettes avant de passer au joueur suivant
    final wait = g.turnOver
        ? 3000
        : g is MatchGame && g.betweenLegs
            ? 1800
            : g.turnHits.isEmpty
                // abattage du Poker : on laisse le temps de le lire
                ? (g is PracticeGame && arcadeEvent(g)?['type'] == 'show'
                    ? 9000
                    : 1500)
                : 1100;
    _botTimer = Timer(Duration(milliseconds: wait), _botPlay);
  }

  void _botPlay() {
    if (!mounted || !_botTurn) return;
    // une vidéo plein écran joue : on attend qu'elle finisse
    if (AwardPlayer.active) {
      _botTimer = Timer(const Duration(milliseconds: 500), _botPlay);
      return;
    }
    final g = game;
    _botMove = true;
    try {
      if (g.turnOver ||
          (g is MatchGame && g.betweenLegs) ||
          g.turnHits.length >= 12) {
        _next();
      } else {
        final sigma = Bot.sigmaNow(g, PlayerStore.instance.ratingOf);
        _dart(Bot.throwAt(Bot.aim(g, _botRnd), sigma, _botRnd));
      }
    } finally {
      _botMove = false;
    }
    _scheduleBot();
  }

  /// Après une action : envoi à l'adversaire et à la TV.
  void _sync() {
    _scheduleBot();
    _scheduleAbsent();
    _room?.push(game.actionLog);
    _pushTv();
    _reportTournament();
    _reportResult();
    _autoResults();
    _scheduleAutoNext();
  }

  // ─── Joueur suivant automatique ───

  Timer? _autoTimer;

  /// Journal au moment où le compte à rebours a démarré (null = aucun).
  int? _autoFor;

  bool get _autoWanted {
    final g = game;
    return AutoNext.on.value &&
        !g.finished &&
        g.turnOver &&
        !(g is MatchGame && g.betweenLegs) &&
        !_botTurn &&
        _canAct;
  }

  void _scheduleAutoNext() {
    final len = game.actionLog.length;
    if (!_autoWanted) {
      _cancelAutoNext();
      return;
    }
    if (_autoFor == len) return;
    _autoTimer?.cancel();
    setState(() => _autoFor = len);
    _autoTimer = Timer(AutoNext.delay, () => _autoFire(len));
  }

  /// Option AUTO changée en cours de manche.
  void _onAutoChanged() {
    if (mounted) _scheduleAutoNext();
  }

  void _cancelAutoNext() {
    _autoTimer?.cancel();
    _autoTimer = null;
    if (_autoFor != null && mounted) setState(() => _autoFor = null);
  }

  void _autoFire(int len) {
    if (!mounted) return;
    if (game.actionLog.length != len || !_autoWanted) {
      _cancelAutoNext();
      return;
    }
    // une vidéo plein écran joue : on attend qu'elle finisse
    if (AwardPlayer.active) {
      _autoTimer =
          Timer(const Duration(milliseconds: 500), () => _autoFire(len));
      return;
    }
    _autoTimer = null;
    _autoFor = null;
    _next();
  }

  bool _resultsSoon = false;

  /// Partie finie : les résultats s'ouvrent tout seuls (le temps de voir la
  /// dernière fléchette). Pas si une fenêtre est ouverte par-dessus, ni si
  /// la fin a été annulée entre-temps.
  void _autoResults() {
    if (!game.finished || _resultsSoon || _closed) return;
    _resultsSoon = true;
    final pause = game is PracticeGame ? (game as PracticeGame).endPauseMs : 0;
    Timer(Duration(milliseconds: 900 + pause), () {
      _resultsSoon = false;
      if (!mounted || !game.finished || _closed) return;
      if (ModalRoute.of(context)?.isCurrent != true) return;
      _results();
    });
  }

  bool _tnSent = false;

  /// Match de tournoi terminé : le vainqueur est envoyé au tableau (par
  /// chacun des 2 téléphones, le serveur garde le premier).
  bool _resultSent = false;

  /// Partie en ligne finie : gagnée ou perdue, pour le bilan entre joueurs.
  void _reportResult() {
    final room = _room;
    if (room == null || room.isSalon || _resultSent || !game.finished) return;
    _resultSent = true;
    final mine = game.winners.any((i) => room.mine(game.players[i].id));
    final theirs = game.winners.any((i) => !room.mine(game.players[i].id));
    GbServer.rpc('gb_on_result', {
      'p_token': room.account.token,
      'p_room': room.id,
      'p_won': mine == theirs ? null : mine,
    }).catchError((Object _) {
      _resultSent = false;
    });
  }

  void _reportTournament() {
    final room = _room;
    if (room == null || _tnSent || !game.finished) return;
    final tn = room.game['tn'];
    if (tn is! Map || game.winners.length != 1) return;
    final winner = int.tryParse(game.players[game.winners.first].id);
    final t = (tn['t'] as num?)?.toInt();
    final r = (tn['r'] as num?)?.toInt();
    final sl = (tn['s'] as num?)?.toInt();
    if (winner == null || t == null || r == null || sl == null) return;
    _tnSent = true;
    TournamentApi.report(room.account.token, t, r, sl, winner)
        .catchError((Object _) => _tnSent = false);
  }

  /// La salle a changé : rejoue les actions de l'adversaire (effets pour la
  /// dernière seulement), ou repart de la partie du serveur.
  void _onRoom() {
    final room = _room!;
    if (!mounted) return;
    if (room.gameVersion == _roomVersion) {
      setState(() {}); // présence, connexion
      _scheduleAbsent(); // une maison a pu quitter
      return;
    }
    _roomVersion = room.gameVersion;
    final actions = room.actions;
    final old = game.actionLog;
    final extends_ = !room.conflict &&
        actions.length >= old.length &&
        List.generate(old.length, (i) => old[i] == actions[i]).every((x) => x);
    room.conflict = false;
    setState(() {
      if (!extends_) {
        game = gameFromJson(room.game); // annulation ou conflit : sans effet
        return;
      }
      for (var i = old.length; i < actions.length; i++) {
        final a = actions[i];
        if (!game.applyLogEntry(a) || i != actions.length - 1) continue;
        _fx.afterAction(game, a);
      }
    });
    _pushTv();
    _reportTournament();
    _reportResult();
    _autoResults();
    _scheduleAutoNext();
    _scheduleAbsent();
  }

  // ─── Salon : maison partie ───

  Timer? _absentTimer;

  /// Le joueur en cours est chez une maison qui a quitté la partie : la 1re
  /// maison encore là passe son tour à sa place (2 s pour qu'on le voie).
  void _scheduleAbsent() {
    final room = _room;
    final g = game;
    if (room == null || !room.isSalon || g.finished) return;
    if (g is MatchGame && g.betweenLegs) return;
    if (!room.absent(g.currentPlayer.id) || !room.mine(g.currentPlayer.id)) {
      return;
    }
    if (_absentTimer?.isActive ?? false) return;
    final at = g.actionLog.length;
    _absentTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted || game.finished || game.actionLog.length != at) return;
      if (!room.absent(game.currentPlayer.id)) return;
      setState(() => game.next());
      _fx.afterAnyNext(game);
      _sync();
    });
  }

  void _onEvent(BoardEvent e) {
    GameIntro.hide(); // une fléchette passe l'intro
    switch (e) {
      case HitEvent(:final hit):
        _dart(hit);
      case ButtonEvent():
        _next();
      case MissEvent():
        _dart(null, outerRing: true);
      case UnknownEvent(:final raw):
        _unknown(raw);
    }
  }

  bool _unknownShown = false;

  /// Zone non reconnue : la cible n'est sans doute pas calibrée.
  void _unknown(String raw) {
    if (_unknownShown) return;
    _unknownShown = true;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      content: Text('Zone inconnue ("$raw"). Si ta cible n\'est pas une '
          'GranBoard Dash, calibre-la : Accueil › ⋮ › Calibrer cette cible.'),
    ));
  }

  void _dart(DartHit? hit, {bool outerRing = false}) {
    if (game.finished) return;
    if (!_canAct) return _notMyTurn();
    if (game.turnOver) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            duration: Duration(seconds: 2),
            content: Text('Manche terminée : retire tes fléchettes '
                'puis « Suivant »')));
      return;
    }
    final color = _colorOf(game.currentPlayer);
    setState(() => game.throwDart(hit));
    _fx.afterAnyDart(game, hit, outerRing: outerRing);
    BoardLights.instance.dart(game, hit, color);
    _sync();
  }

  void _next() {
    if (game.finished) return;
    if (!_canAct) return _notMyTurn();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => game.next());
    _fx.afterAnyNext(game);
    _sync();
  }

  void _undo() {
    AwardPlayer.stop();
    TurnBanner.hide();
    final room = _room;
    final log = game.actionLog;
    if (log.isEmpty) return;
    _botTimer?.cancel();
    setState(() {
      game.undo();
      // On revient jusqu'à la dernière action d'un humain
      while (_room == null &&
          _hasHuman &&
          isBotId(game.currentPlayer.id) &&
          game.actionLog.isNotEmpty) {
        game.undo();
      }
    });
    // En ligne, on n'annule que ses propres actions : après l'annulation,
    // ce doit être à moi de jouer
    if (room != null && !room.mine(game.currentPlayer.id)) {
      setState(() => game.applyLogEntry(log.last));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            duration: Duration(seconds: 2),
            content: Text('Tu ne peux annuler que tes propres actions')));
      return;
    }
    _sync();
  }

  void _pushTv() {
    TvLink.instance.pushGame(game, next: _nextMatch);
    BoardLights.instance.state(game, _colorOf(game.currentPlayer));
    // Gardée après chaque action : reprise si l'appli est fermée
    if (_room == null && !_closed) {
      GameSave.save(game, tournament: widget.tournament);
      // Regardée en direct par les autres joueurs du serveur
      LiveCast.instance.push(game);
    }
  }

  /// Partie quittée (résultats ou abandon) : plus de sauvegarde.
  bool _closed = false;
  void _close() {
    _closed = true;
    GameSave.clear();
  }

  late String? _nextMatch = widget.nextMatch;

  /// Match de tournoi en ligne : le prochain match vient du tableau.
  Future<void> _loadNext() async {
    final tn = _room?.game['tn'];
    if (tn is! Map) return;
    final t = (tn['t'] as num?)?.toInt();
    final r = (tn['r'] as num?)?.toInt();
    final s = (tn['s'] as num?)?.toInt();
    if (t == null || r == null || s == null) return;
    try {
      final next = (await TournamentApi.get(t)).nextLine(r, s);
      if (!mounted || next == null) return;
      setState(() => _nextMatch = next);
      if (!game.finished) _pushTv();
    } catch (_) {}
  }

  /// Choix de cible (entraînement).
  void _changeTarget(int n) {
    final g = game;
    if (g is! PracticeGame) return;
    if (!_canAct) return _notMyTurn();
    setState(() => g.changeTarget(n));
    audio.say('Nouvelle cible : ${n == 25 ? 'bull' : '$n'}');
    _sync();
  }

  Future<bool>? _saving;

  /// Envoi des stats au serveur (une seule fois), en arrière-plan.
  Future<bool> _saveStats() {
    final g = game;
    // En ligne : « <salle>:<leg> » relie notre partie à celle de l'adversaire
    final room = _room?.id;
    final link = room == null ? null : '$room:0';
    if (_saving == null) PersonaRecords.instance.record(g);
    return _saving ??= switch (g) {
      X01Game g => PlayerStore.instance.recordX01(g, link: link),
      CricketGame g => PlayerStore.instance.recordCricket(g, link: link),
      MatchGame m => PlayerStore.instance.recordMatch(m, room: room),
      PracticeGame p => PlayerStore.instance.recordPractice(p, link: link),
      _ => Future.value(true),
    };
  }

  bool _tnEnded = false;

  /// Tournoi à la maison : le vainqueur passe au tour suivant (une fois).
  void _endLocalTournament() {
    final f = widget.onTournamentEnd;
    if (f == null || _tnEnded || !game.finished) return;
    _tnEnded = true;
    f(game);
  }

  void _results() {
    // Tournoi à la maison : stats envoyées, retour au tableau
    _close();
    if (widget.onTournamentEnd != null) {
      LiveCast.instance.end(after: const Duration(seconds: 20));
      _saveStats();
      _endLocalTournament();
      Navigator.pop(context);
      return;
    }
    // Envoi au serveur en arrière-plan : les résultats s'affichent tout de suite
    final g = game;
    _saveStats();
    TvLink.instance.pushGame(game, screen: 'results');
    if (_room == null) {
      // État final visible quelques secondes par ceux qui regardent
      LiveCast.instance
        ..push(game)
        ..end(after: const Duration(seconds: 20));
    }
    Navigator.pushReplacement(
        context,
        MaterialPageRoute(
            builder: (_) => _room == null
                ? resultsPageFor(g, saving: _saving)
                : VictoryIntro(
                    game: g,
                    child: OnlineResultsPage(
                        game: g,
                        saving: _saving,
                        peer: _room!.peer,
                        roomGame: _room!.game))));
  }

  Future<bool> _confirmQuit() async {
    // Partie finie quittée sans ouvrir les résultats : stats envoyées quand même
    if (game.finished) {
      _close();
      _saveStats();
      _endLocalTournament();
      return true;
    }
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Abandonner la partie ?', style: Tv.title(22)),
        content: Text(_room == null
            ? 'Les statistiques ne seront pas enregistrées.'
            : _room!.isSalon
                ? 'Les autres seront prévenus et la partie continuera sans '
                    'toi. Tes statistiques ne seront pas enregistrées.'
                : 'Ton adversaire sera prévenu. Les statistiques ne seront '
                    'pas enregistrées.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Continuer')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Abandonner')),
        ],
      ),
    );
    if (r == true) {
      _close();
      audio.hush();
      // L'écran TV quitte la partie tout de suite (la page d'en dessous,
      // tableau d'un tournoi par exemple, renvoie ensuite son état)
      TvLink.instance.pushLobby();
      if (_room == null) LiveCast.instance.end();
    }
    return r ?? false;
  }

  /// Fond de l'intro par-dessus le jeu jusqu'à ce qu'elle soit là.
  bool _introCover = false;

  @override
  Widget build(BuildContext context) {
    final body = GameThemeScope(
        skin: GameSkins.ofGame(game), child: _themedBuild(context));
    // toujours une pile : le jeu garde son état quand le cache part
    return Stack(children: [
      Positioned.fill(child: body),
      if (_introCover) Positioned.fill(child: GameIntro.cover(game)),
    ]);
  }

  Widget _themedBuild(BuildContext context) {
    final limit = game.roundLimit;
    final actionBar = _ActionBar(
      game: game,
      onUndo: _undo,
      onMiss: () => _dart(null),
      onNext: _next,
      onResults: _results,
      resultsLabel: widget.onTournamentEnd != null ? 'TABLEAU' : 'RÉSULTATS',
      compact: game is CricketGame ||
          (game is MatchGame && (game as MatchGame).leg is CricketGame),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmQuit() && context.mounted) Navigator.pop(context);
      },
      child: Focus(
        focusNode: _pageFocus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          appBar: AppBar(
            toolbarHeight: 46,
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(game.title.toUpperCase(),
                    style: Tv.title(24, color: Tv.gold)),
                Text(game.rulesLabel.toUpperCase(), style: Tv.label(11)),
              ],
            ),
            actions: [
              if (_nextMatch != null && !game.finished)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: NextMatchChip(text: _nextMatch!),
                ),
              if (_room != null && !game.finished)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child:
                      _TurnChip(mine: _canAct, name: game.currentPlayer.name),
                ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: Glass.deco(r: 8, shadow: false),
                foregroundDecoration: Glass.sheen(8),
                child: Column(
                  children: [
                    Text('MANCHE', style: Tv.label(9)),
                    Text(
                      limit == null ? '${game.round}' : '${game.round}/$limit',
                      style: Tv.title(18),
                    ),
                  ],
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: AutoNext.on,
                builder: (context, on, _) => Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: FilterChip(
                    key: const ValueKey('auto-next'),
                    visualDensity: VisualDensity.compact,
                    selected: on,
                    showCheckmark: false,
                    avatar: Icon(on ? Icons.timer : Icons.timer_off, size: 16),
                    label: const Text('AUTO'),
                    tooltip:
                        'Joueur suivant tout seul 5 s après les 3 fléchettes',
                    onSelected: AutoNext.set,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Règles',
                icon: const Icon(Icons.help_outline),
                onPressed: () {
                  final (title, text) = rulesOf(game);
                  showRules(context, title, text);
                },
              ),
              IconButton(
                tooltip: 'Sons',
                icon: const Icon(Icons.volume_up),
                onPressed: () => showSoundSettings(context),
              ),
              HomeButton(confirm: _confirmQuit),
            ],
          ),
          body: Column(
            children: [
              const BoardBanner(),
              if (_room != null)
                _OnlineBanner(
                    room: _room!,
                    finished: game.finished,
                    onQuit: () => Navigator.pop(context)),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: gameView(game, _splash,
                          actionBar: actionBar, onChangeTarget: _changeTarget),
                    ),
                    if (_autoFor != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 2,
                        child: Center(
                            child: _AutoNextPill(
                                key: ValueKey('auto-pill-$_autoFor'),
                                onCancel: () => AutoNext.set(false))),
                      ),
                    if (_video != null)
                      Positioned.fill(
                        child: VideoBubble(
                            call: _video!,
                            names: _room!.isSalon
                                ? {
                                    for (final h in _room!.others)
                                      h.home: h.player.name
                                  }
                                : {
                                    'peer': _room!.peer?.name ?? 'l\'adversaire'
                                  }),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compte à rebours du joueur suivant automatique (toucher = option AUTO
/// coupée).
class _AutoNextPill extends StatelessWidget {
  final VoidCallback onCancel;
  const _AutoNextPill({super.key, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final secs = AutoNext.delay.inSeconds.toDouble();
    return Tappable(
      onTap: onCancel,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Tv.gold),
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: secs, end: 0),
          duration: AutoNext.delay,
          builder: (context, v, _) => Text(
            'JOUEUR SUIVANT DANS ${v.ceil()} S · TOUCHER POUR COUPER AUTO',
            style: Tv.label(12, color: Tv.gold),
          ),
        ),
      ),
    );
  }
}

/// Tournoi : « PROCHAIN MATCH » + les 2 joueurs (téléphone et TV).
class NextMatchChip extends StatelessWidget {
  final String text;
  final double scale;
  const NextMatchChip({super.key, required this.text, this.scale = 1});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('next-match'),
      constraints: BoxConstraints(maxWidth: 230 * scale),
      padding:
          EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 3 * scale),
      decoration: BoxDecoration(
        color: Tv.panel2,
        borderRadius: BorderRadius.circular(8 * scale),
        border: Border.all(color: Tv.gold.withValues(alpha: 0.6)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('PROCHAIN MATCH',
              maxLines: 1, style: Tv.label(9 * scale, color: Tv.gold)),
          Text(text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Tv.title(14 * scale)),
        ],
      ),
    );
  }
}

/// En ligne : à qui de jouer.
class _TurnChip extends StatelessWidget {
  final bool mine;
  final String name;
  const _TurnChip({required this.mine, required this.name});

  @override
  Widget build(BuildContext context) {
    final c = mine ? Tv.green : Tv.muted;
    return Container(
      constraints: const BoxConstraints(maxWidth: 170),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c),
      ),
      child: Text(mine ? 'À TOI' : 'AU TOUR DE ${name.toUpperCase()}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Tv.title(15, color: mine ? Tv.green : Tv.text)),
    );
  }
}

/// En ligne : bandeau fin si l'adversaire est parti, ne répond plus, ou si
/// le serveur est injoignable.
class _OnlineBanner extends StatelessWidget {
  final OnlineRoom room;
  final bool finished;
  final VoidCallback onQuit;
  const _OnlineBanner(
      {required this.room, required this.finished, required this.onQuit});

  @override
  Widget build(BuildContext context) {
    final peer = room.peer?.name ?? 'Ton adversaire';
    String? text;
    var quit = false;
    if (room.isSalon && !room.left) {
      final gone = [
        for (final h in room.homes)
          if (h.left) h.player.name
      ];
      final slow = [
        for (final h in room.others)
          if (h.age >= 20) h.player.name
      ];
      if (room.error != null) {
        text = 'Connexion au serveur perdue, nouvel essai…';
      } else if (slow.isNotEmpty) {
        text = '${slow.join(', ')} ne répond plus';
      } else if (gone.isNotEmpty && !finished) {
        text = '${gone.join(', ')} a quitté la partie : '
            'ses joueurs passent leur tour';
      }
      if (text == null) return const SizedBox.shrink();
    } else if (room.left) {
      if (finished) return const SizedBox.shrink();
      text = room.isSalon
          ? 'Tout le monde a quitté la partie'
          : '$peer a quitté la partie';
      quit = true;
    } else if (room.error != null) {
      text = 'Connexion au serveur perdue, nouvel essai…';
    } else if (room.peerAge >= 20) {
      text = '$peer ne répond plus (${room.peerAge} s)';
      quit = room.peerAge >= 60;
    }
    if (text == null) return const SizedBox.shrink();
    return Container(
      height: 34,
      color: Tv.red.withValues(alpha: 0.28),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          const Icon(Icons.wifi_off, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Tv.title(15)),
          ),
          if (quit) TextButton(onPressed: onQuit, child: const Text('QUITTER')),
        ],
      ),
    );
  }
}

/// Résultats d'une partie en ligne : ceux du jeu, avec REVANCHE (même
/// partie reproposée à l'adversaire ; pas en double ni en tournoi).
class OnlineResultsPage extends StatefulWidget {
  final DartsGame game;
  final Future<bool>? saving;
  final OnlinePlayer? peer;
  final Map<String, dynamic>? roomGame;
  const OnlineResultsPage(
      {super.key, required this.game, this.saving, this.peer, this.roomGame});

  /// La même partie, journal vidé, celui qui commençait joue en second.
  static Map<String, dynamic>? rematchOf(Map<String, dynamic>? game) {
    if (game == null ||
        game['double'] == true ||
        game['tn'] != null ||
        game['salon'] != null) {
      return null;
    }
    final players = game['players'];
    if (players is! List || players.length != 2) return null;
    return {
      ...game,
      'players': players.reversed.toList(),
      'actions': <String>[],
    };
  }

  @override
  State<OnlineResultsPage> createState() => _OnlineResultsPageState();
}

class _OnlineResultsPageState extends State<OnlineResultsPage> {
  bool _asking = false;

  Future<void> _rematch(OnlinePlayer peer, Map<String, dynamic> game) async {
    setState(() => _asking = true);
    int id;
    try {
      id = await OnlineService.instance.challenge(peer, game);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() => _asking = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (!mounted) return;
    await waitForAnswer(context, id, peer, game);
    if (!mounted) return;
    // Revanche jouée (ou refusée) : ces résultats-ci sont derrière nous
    if (OnlineService.instance.sent?.status == 'accepted') {
      Navigator.pop(context);
    } else {
      setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final peer = widget.peer;
    final again = OnlineResultsPage.rematchOf(widget.roomGame);
    return Stack(
      children: [
        Positioned.fill(
            child:
                resultsPageFor(widget.game, saving: widget.saving, tv: true)),
        Positioned(
          right: 12,
          bottom: 10,
          child: SafeArea(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (peer != null && again != null) ...[
                  OutlinedButton.icon(
                    key: const ValueKey('rematch'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(150, 46),
                        backgroundColor: Colors.black54),
                    onPressed: _asking ? null : () => _rematch(peer, again),
                    icon: const Icon(Icons.replay),
                    label: Text('REVANCHE', style: Tv.title(20)),
                  ),
                  const SizedBox(width: 10),
                ],
                FilledButton.icon(
                  style:
                      FilledButton.styleFrom(minimumSize: const Size(150, 46)),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.public),
                  label: Text(
                      widget.roomGame?['salon'] != null
                          ? 'RETOUR AU SALON'
                          : 'TERMINER',
                      style: Tv.title(20, color: Colors.black)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Écran de partie selon le jeu (téléphone et TV).
Widget gameView(DartsGame game, GlobalKey<GameSplashState> splash,
        {Widget? actionBar, void Function(int)? onChangeTarget}) =>
    switch (game) {
      MatchGame m => gameView(m.leg, splash, actionBar: actionBar),
      PracticeGame g => PracticeLayout(
          game: g,
          splashKey: splash,
          actionBar: actionBar,
          onChangeTarget: onChangeTarget),
      CricketGame g =>
        CricketLayout(game: g, splashKey: splash, actionBar: actionBar),
      _ => GameLayout(
          game: game as X01Game, splashKey: splash, actionBar: actionBar),
    };

/// Résultats selon le jeu.
Widget resultsPageFor(DartsGame game,
        {Future<bool>? saving, bool tv = false}) =>
    VictoryIntro(
      game: game,
      tv: tv,
      child: switch (game) {
        MatchGame m => MatchResultsPage(game: m, saving: saving, tv: tv),
        PracticeGame g => PracticeResultsPage(game: g, saving: saving, tv: tv),
        CricketGame g => CricketResultsPage(game: g, saving: saving, tv: tv),
        _ => ResultsPage(game: game as X01Game, saving: saving, tv: tv),
      },
    );

/// Affichage d'une partie : cible animée | joueur en cours (+ boutons) |
/// tableau des scores, avec les annonces animées par-dessus.
/// Utilisé par le téléphone et par l'écran TV.
class GameLayout extends StatelessWidget {
  final X01Game game;
  final GlobalKey<GameSplashState> splashKey;
  final Widget? actionBar;
  const GameLayout(
      {super.key, required this.game, required this.splashKey, this.actionBar});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, c) {
                final turn = game.currentTurn;
                return Padding(
                  padding: const EdgeInsets.all(6),
                  child: AnimatedDartboard(
                    size: c.maxHeight - 12,
                    hits: [
                      for (final d in turn.darts)
                        if (d.hit != null) d.hit!
                    ],
                    bust: turn.isBust,
                    win: game.finished && game.endReason == EndReason.checkout,
                    dartColor: _colorOf(game.currentPlayer),
                    skin: PlayerBoards.instance.of(game.currentPlayer.id),
                    ring: PlayerBoards.instance.ringOf(game.currentPlayer.id),
                    targets: game.checkoutOptions.isEmpty
                        ? const []
                        : targetHits(game.checkoutOptions.first.first),
                  ),
                );
              },
            ),
            Expanded(
              flex: 5,
              child: Column(
                children: [
                  // Écran TV (sans boutons) : chemin de finish en grand
                  Expanded(
                      child: _CurrentPanel(game: game, big: actionBar == null)),
                  if (actionBar != null) actionBar!,
                ],
              ),
            ),
            Expanded(flex: 4, child: _Scoreboard(game: game)),
          ],
        ),
        Positioned.fill(
            child: IgnorePointer(child: GameSplash(key: splashKey))),
      ],
    );
  }
}

Color _colorOf(X01Player p) => PlayerStore.instance.colorOf(p.id);

// ─── Joueur en cours (bandeau TV) ───

class _CurrentPanel extends StatelessWidget {
  final X01Game game;

  /// Écran TV : chemin de finish en grand, bien visible de loin.
  final bool big;
  const _CurrentPanel({required this.game, this.big = false});

  @override
  Widget build(BuildContext context) {
    final p = game.currentPlayer;
    final st = game.currentState;
    final turn = game.currentTurn;
    final frozen = game.isFrozen(game.current);
    final freeze = game.settings.teamPlay;
    final color = _colorOf(p);

    String status;
    Color statusColor = Tv.text;
    Color accent = Tv.gold;
    var routes = const <List<String>>[];

    if (game.finished) {
      final names = game.winners.map((i) => game.players[i].name).join(', ');
      status = game.endReason == EndReason.checkout
          ? '🏆 $names ${game.winners.length > 1 ? 'gagnent' : 'gagne'} !'
          : '🏁 Limite atteinte : $names';
      statusColor = Tv.goldLight;
    } else if (turn.isBust) {
      status = 'BUST — ${turn.bust!.label}';
      statusColor = Tv.red;
      accent = Tv.red;
    } else if (game.turnOver) {
      status = 'Retire tes fléchettes · « Suivant »';
      statusColor = Tv.muted;
    } else if (!st.opened) {
      status = game.settings.inRule == InRule.double
          ? 'Un double pour commencer'
          : 'Double, triple ou bull pour commencer';
      statusColor = Tv.goldLight;
    } else if (frozen) {
      status = '❄ Équipe gelée : pas de fin';
      statusColor = Tv.ice;
      accent = Tv.ice;
    } else {
      routes = game.checkoutOptions;
      status = '';
      statusColor = Tv.green;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.fromLTRB(4, 6, 4, 4),
      // verre, liseré à la couleur du joueur
      decoration: BoxDecoration(
        gradient: Tv.panelGradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: .75), width: 1.5),
        boxShadow: [
          BoxShadow(color: accent.withValues(alpha: 0.25), blurRadius: 18),
        ],
      ),
      foregroundDecoration: Glass.sheen(16),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PlayerAvatar(id: p.id, name: p.name, color: color, size: 30),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(p.name.toUpperCase(),
                      maxLines: 1, style: Tv.title(24)),
                ),
              ),
              const SizedBox(width: 8),
              RankChip(p.id, size: 14),
              if (freeze) ...[
                const SizedBox(width: 6),
                Text(kTeamNames[p.team].split(' ').last,
                    style: Tv.title(18, color: kTeamColors[p.team])),
              ],
            ],
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.contain,
                    alignment: Alignment.centerLeft,
                    child: Text('${st.remaining}',
                        style: Tv.title(110, color: Colors.white)),
                  ),
                ),
                // restes des tours précédents barrés + points de chaque tour
                _VisitHistory(game: game, player: game.current),
              ],
            ),
          ),
          if (routes.isNotEmpty)
            _CheckoutRow(routes: routes, big: big)
          else
            Text(status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Tv.title(17, color: statusColor)),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: _DartSlot(
                      dart: i < turn.darts.length ? turn.darts[i] : null,
                      bust: turn.isBust),
                ),
              Container(
                width: 64,
                height: 48,
                margin: const EdgeInsets.only(left: 4),
                decoration: BoxDecoration(
                  gradient: Tv.goldGradient,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('TOTAL', style: Tv.label(10, color: Colors.black87)),
                      Text(
                          turn.isBust
                              ? '0'
                              : '${turn.darts.fold<int>(0, (s, d) => s + d.points)}',
                          style: Tv.title(22, color: Colors.black)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tours précédents du joueur (façon feuille de score) : reste avant le
/// tour barré, points du tour à droite (100+ en or, 140+ en orange, 180
/// entouré, BUST en rouge). Les plus récents en bas, autant qu'il en tient.
class _VisitHistory extends StatelessWidget {
  final X01Game game;
  final int player;
  const _VisitHistory({required this.game, required this.player});

  @override
  Widget build(BuildContext context) {
    final cur = game.currentTurn;
    final past = [
      for (final t in game.turns)
        if (t.player == player && !identical(t, cur)) t
    ];
    if (past.isEmpty) return const SizedBox.shrink();
    // + le tour en cours (reste de départ non barré) : la chaîne se lit
    // jusqu'au grand nombre (285 − 17 → 268 − 2 → 266)
    if (cur.player == player) past.add(cur);
    return LayoutBuilder(builder: (context, c) {
      const rowH = 22.0;
      final fit = max(1, (c.maxHeight / rowH).floor());
      final shown = past.length > fit ? past.sublist(past.length - fit) : past;
      return Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Column(
          key: const ValueKey('visit-history'),
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final t in shown)
              SizedBox(height: rowH, child: _visit(t, t == shown.last)),
          ],
        ),
      );
    });
  }

  Widget _visit(Turn t, bool last) {
    final live = identical(t, game.currentTurn);
    final v = t.total;
    final c = t.isBust
        ? Tv.red
        : v >= 140
            ? const Color(0xFFFF9F1C)
            : v >= 100
                ? Tv.gold
                : Tv.muted;
    final score = t.isBust
        ? 'BUST'
        : live && t.darts.isEmpty
            ? '…'
            : '$v';
    final opacity = last ? 1.0 : .75;
    return Opacity(
      opacity: opacity,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 42,
          child: Text('${t.scoreBefore}',
              textAlign: TextAlign.right,
              style: live
                  ? Tv.title(17, color: Colors.white)
                  : Tv.title(17, color: Tv.text.withValues(alpha: .55))
                      .copyWith(
                          decoration: TextDecoration.lineThrough,
                          decorationColor: Tv.text.withValues(alpha: .8),
                          decorationThickness: 2)),
        ),
        const SizedBox(width: 6),
        Container(
          width: 38,
          alignment: Alignment.center,
          decoration: v == 180 && !t.isBust
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Tv.gold, width: 1.6))
              : null,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(score, style: Tv.title(16, color: c)),
          ),
        ),
      ]),
    );
  }
}

/// Fin possible : la combinaison conseillée en cases vertes, puis les autres.
class _CheckoutRow extends StatelessWidget {
  final List<List<String>> routes;

  /// Écran TV : 2 fois plus haut, cases plus marquées.
  final bool big;
  const _CheckoutRow({required this.routes, this.big = false});

  @override
  Widget build(BuildContext context) {
    final main = routes.first;
    final others = routes.skip(1).map((r) => r.join(' ')).join('  ·  ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: big ? 58 : 30,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Tv.green,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text('FIN', style: Tv.title(14, color: Colors.black)),
                ),
                const SizedBox(width: 6),
                for (final d in main)
                  Container(
                    height: 28,
                    margin: const EdgeInsets.only(right: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Tv.green.withValues(alpha: big ? 0.32 : 0.18),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Tv.green, width: big ? 2 : 1.5),
                    ),
                    child: Text(d, style: Tv.title(19, color: Colors.white)),
                  ),
              ],
            ),
          ),
        ),
        if (others.isNotEmpty)
          Text('ou $others',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Tv.title(big ? 20 : 14, color: Tv.muted)),
      ],
    );
  }
}

/// Zone visée par une fléchette de fin (« T20 », « D16 », « 5 », « BULL »).
List<DartHit> targetHits(String label) {
  if (label == 'BULL') return const [DartHit(25, 2, Ring.innerBull)];
  if (label == '25') return const [DartHit(25, 1, Ring.outerBull)];
  final n = int.tryParse(label.replaceFirst(RegExp('^[DT]'), ''));
  if (n == null) return const [];
  if (label.startsWith('T')) return [DartHit(n, 3, Ring.triple)];
  if (label.startsWith('D')) return [DartHit(n, 2, Ring.double)];
  return [DartHit(n, 1, Ring.singleInner), DartHit(n, 1, Ring.singleOuter)];
}

class _DartSlot extends StatelessWidget {
  final ThrownDart? dart;
  final bool bust;
  const _DartSlot({required this.dart, required this.bust});

  @override
  Widget build(BuildContext context) {
    final d = dart;
    final h = d?.hit;
    Color c = Tv.panel2;
    if (h != null) {
      if (h.multiplier == 3) c = Tv.red;
      if (h.multiplier == 2) c = Tv.green;
      if (h.isBull) c = h.ring == Ring.innerBull ? Tv.red : Tv.green;
    }
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: d == null ? Colors.black26 : c,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: d == null ? Tv.line : Colors.white24),
      ),
      alignment: Alignment.center,
      child: d == null
          ? Text('—', style: Tv.title(20, color: Tv.line))
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(d.label.toUpperCase(),
                      style: Tv.title(24).copyWith(
                          decoration:
                              bust ? TextDecoration.lineThrough : null)),
                  if (h != null && d.points != h.score)
                    Text('${d.points} PT', style: Tv.label(10, color: Tv.text)),
                ],
              ),
            ),
    );
  }
}

// ─── Tableau des scores ───

class _Scoreboard extends StatelessWidget {
  final X01Game game;
  const _Scoreboard({required this.game});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final freeze = game.settings.teamPlay;
      const headH = 30.0;
      final rowH = scoreRowHeight(c.maxHeight, game.players.length,
          extra: freeze ? game.teams.length * headH : 0);
      final rows = <Widget>[];
      if (freeze) {
        for (final t in game.teams) {
          final frozen = game.membersOf(t).any(game.isFrozen);
          rows.add(Container(
            height: headH - 6,
            margin: const EdgeInsets.fromLTRB(10, 4, 10, 2),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: kTeamColors[t].withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(kTeamNames[t].toUpperCase(),
                        maxLines: 1,
                        style: Tv.title(16, color: kTeamColors[t])),
                  ),
                ),
                if (frozen) const Text(' ❄', style: TextStyle(color: Tv.ice)),
                const Spacer(),
                Text(
                    '${game.settings.doubles ? game.stateOf(game.membersOf(t).first).remaining : game.teamRemaining(t)}',
                    style: Tv.title(20)),
              ],
            ),
          ));
          for (final i in game.membersOf(t)) {
            rows.add(_PlayerBar(game: game, index: i, height: rowH));
          }
        }
      } else {
        for (var i = 0; i < game.players.length; i++) {
          rows.add(_PlayerBar(game: game, index: i, height: rowH));
        }
      }
      return ListView(padding: const EdgeInsets.only(top: 4), children: rows);
    });
  }
}

class _PlayerBar extends StatelessWidget {
  final X01Game game;
  final int index;
  final double height;
  const _PlayerBar({required this.game, required this.index, this.height = 52});

  @override
  Widget build(BuildContext context) {
    final p = game.players[index];
    final st = game.stateOf(index);
    final current = index == game.current && !game.finished;
    final winner = game.winners.contains(index);
    final last = game.lastTurnOf(index);

    final info = [
      'MOY ${st.average.fr(1)}',
      if (last != null) last.isBust ? 'BUST' : 'DERN. ${last.total}',
      if (!st.opened) 'PAS OUVERT',
    ].join('  ·  ');

    return ScoreRow(
      id: p.id,
      color: _colorOf(p),
      current: current,
      name: '${winner ? '🏆 ' : ''}${p.name.toUpperCase()}',
      info: info,
      score: '${st.remaining}',
      height: height,
    );
  }
}

// ─── Boutons ───

class _ActionBar extends StatelessWidget {
  final DartsGame game;
  final VoidCallback onUndo;
  final VoidCallback onMiss;
  final VoidCallback onNext;
  final VoidCallback onResults;
  final String resultsLabel;

  /// Version serrée (colonne de droite du Cricket) : 2 petits boutons puis
  /// le bouton principal en dessous.
  final bool compact;
  const _ActionBar(
      {required this.game,
      required this.onUndo,
      required this.onMiss,
      required this.onNext,
      required this.onResults,
      this.resultsLabel = 'RÉSULTATS',
      this.compact = false});

  String get _nextLabel => game is MatchGame && (game as MatchGame).betweenLegs
      ? 'LEG SUIVANT'
      : 'SUIVANT';

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(
              child: _BarButton(
                  icon: Icons.undo,
                  label: 'ANNULER',
                  compact: true,
                  onTap: game.canUndo ? onUndo : null),
            ),
            const SizedBox(width: 3),
            if (!game.finished) ...[
              Expanded(
                child: _BarButton(
                    icon: Icons.block,
                    label: 'RATÉ',
                    compact: true,
                    onTap: game.turnOver ? null : onMiss),
              ),
              const SizedBox(width: 3),
              Expanded(
                flex: 2,
                child: _BarButton(
                    icon: Icons.skip_next,
                    label: _nextLabel,
                    primary: true,
                    compact: true,
                    onTap: onNext),
              ),
            ] else
              Expanded(
                flex: 3,
                child: _BarButton(
                    icon: Icons.emoji_events,
                    label: resultsLabel,
                    primary: true,
                    compact: true,
                    onTap: onResults),
              ),
          ],
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: Tv.panel,
        border: Border(top: BorderSide(color: Tv.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Row(
            children: [
              Expanded(
                child: _BarButton(
                    icon: Icons.undo,
                    label: 'ANNULER',
                    onTap: game.canUndo ? onUndo : null),
              ),
              const SizedBox(width: 8),
              if (!game.finished) ...[
                Expanded(
                  child: _BarButton(
                      icon: Icons.block,
                      label: 'RATÉ',
                      onTap: game.turnOver ? null : onMiss),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _BarButton(
                      icon: Icons.skip_next,
                      label: _nextLabel,
                      primary: true,
                      onTap: onNext),
                ),
              ] else
                Expanded(
                  flex: 3,
                  child: _BarButton(
                      icon: Icons.emoji_events,
                      label: resultsLabel,
                      primary: true,
                      onTap: onResults),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bouton du bas : icône au-dessus du texte (ne se coupe jamais).
class _BarButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool compact;
  const _BarButton(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.primary = false,
      this.compact = false});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = primary
        ? Colors.black
        : enabled
            ? Tv.text
            : Tv.line;
    return Material(
      color: Colors.transparent,
      child: Ink(
        height: compact ? 48 : 60,
        decoration: primary
            ? Glass.deco(
                r: 14, tint: enabled ? Tv.gold : Tv.goldDark, shadow: false)
            : Glass.deco(r: 14, shadow: false),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: fg, size: compact ? 18 : (primary ? 26 : 22)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label,
                    style: Tv.title(
                        compact ? (primary ? 15 : 10) : (primary ? 20 : 15),
                        color: fg)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
