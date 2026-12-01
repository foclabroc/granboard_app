import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio.dart';
import 'game/darts_game.dart';
import 'lan.dart';
import 'players.dart';
import 'server.dart';
import 'tv/screen_cam.dart';
import 'ui/theme.dart';
import 'ui/wallpaper.dart';
import 'ui/cricket_view.dart' show CricketStyle;
import 'ui/dartboard.dart' show BoardSkin, PlayerBoards;
import 'ui/ring_anim.dart';
import 'ui/game_intro.dart';

/// Un écran relié (TV, tablette…), un salon par écran sur le serveur.
class TvScreen {
  final String code;
  final String hostKey; // vide : relié seulement par le Wi-Fi local
  final String name;

  /// Adresse sur le Wi-Fi local (ip:port), si l'écran a répondu.
  String? lan;
  TvScreen(this.code, this.hostKey, this.name, {this.lan});

  String get label => '$name $code';

  /// Relié sans le serveur (pas d'internet à la liaison).
  bool get wifiOnly => hostKey.isEmpty;

  Map<String, dynamic> toJson() => {
        'code': code,
        'key': hostKey,
        'name': name,
        if (lan != null) 'lan': lan,
      };
  factory TvScreen.fromJson(Map<String, dynamic> j) =>
      TvScreen('${j['code']}', '${j['key'] ?? ''}', '${j['name'] ?? 'Écran'}',
          lan: j['lan'] as String?);
}

/// Côté téléphone : liaison avec un ou plusieurs écrans. Le téléphone pilote
/// tout et envoie l'état à chaque écran ; le son sort sur un ou plusieurs
/// appareils (téléphone et/ou écrans).
class TvLink extends ChangeNotifier {
  TvLink._() {
    // Nouveau morceau des menus ici : les écrans le lancent aussi
    AudioService.instance.musicStarts.addListener(() {
      if (screens.isNotEmpty) _resend();
    });
    // Vue du Cricket changée (bouton VUE) : les écrans changent tout de
    // suite, sans attendre la fléchette suivante
    CricketStyle.current.addListener(() {
      if (screens.isNotEmpty) _resend();
    });
  }
  static final instance = TvLink._();

  /// Faux quand l'appli sert d'écran (tablette en mode écran, TV) : elle
  /// ne pilote plus rien, même si des écrans restent dans ses réglages.
  static bool enabled = true;

  static const _prefKey = 'tv_link_v2';
  static const _prefOld = 'tv_link_v1';
  static const phone = 'phone';

  final List<TvScreen> screens = [];

  /// Appareils qui jouent le son : [phone] et/ou des codes d'écran
  /// (jamais vide).
  final Set<String> soundOn = {phone};

  /// Animations complètes sur les écrans (fond animé, cible qui pulse) ;
  /// faux = allégées, plus fluide sur une TV peu puissante.
  bool fullAnim = false;

  Future<void> setFullAnim(bool v) async {
    fullAnim = v;
    _resend();
    await _save();
  }

  /// Écran Android TV : moteur de rendu (impeller | skia) ; un changement
  /// fait redémarrer l'écran.
  String engine = 'skia';

  /// Décodeur des vidéos de l'écran : auto (matériel, logiciel si une vidéo
  /// échoue) | sw (toujours logiciel).
  String video = 'auto';

  /// Définition du dessin de l'écran Android TV : 720 (défaut : dessiné en
  /// 1280 × 720 puis agrandi, bien plus fluide) | full ; un changement fait
  /// redémarrer l'écran.
  String res = '720';

  Future<void> setGfx({String? engine, String? video, String? res}) async {
    if (engine != null) this.engine = engine;
    if (video != null) this.video = video;
    if (res != null) this.res = res;
    _resend();
    await _save();
  }

  bool soundsOn(String target) => soundOn.contains(target);

  void _setSound(Iterable<String> targets) {
    final t = targets.toList();
    soundOn
      ..clear()
      ..addAll(t);
  }

  String? error;

  bool get linked => screens.isNotEmpty;

  Map<String, dynamic>? _last; // dernier état envoyé (renvoyé si le son change)
  final _pending = <String, Map<String, dynamic>>{};
  final _sending = <String>{};

  Future<void> load() async {
    screens.clear();
    _setSound([phone]);
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        for (final s in (j['screens'] as List? ?? const [])) {
          screens.add(TvScreen.fromJson(Map<String, dynamic>.from(s as Map)));
        }
        // Avant la 0.6.3 : un seul appareil (texte)
        fullAnim = j['anim'] as bool? ?? false;
        // « render » depuis la 0.6.23 (Skia par défaut) ; l'ancien « engine »
        // valait impeller sans choix de l'utilisateur
        engine = j['render'] == 'impeller' ? 'impeller' : 'skia';
        video = j['video'] == 'sw' ? 'sw' : 'auto';
        res = j['res'] == 'full' ? 'full' : '720';
        final snd = j['sound'];
        _setSound(
            snd is List ? snd.map((e) => '$e') : [snd is String ? snd : phone]);
      } else {
        // Ancienne liaison (un seul écran)
        final old = prefs.getString(_prefOld);
        if (old != null) {
          final j = jsonDecode(old) as Map<String, dynamic>;
          screens.add(TvScreen('${j['code']}', '${j['key']}', 'TV'));
          _setSound(['${j['code']}']);
          await prefs.remove(_prefOld);
        }
      }
    } catch (_) {}
    _fixSound();
    _applyMute();
    notifyListeners();
    for (final s in screens) {
      _rediscover(s);
    }
  }

  Future<void> _save() async {
    _fixSound();
    _applyMute();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _prefKey,
        jsonEncode({
          'screens': [for (final s in screens) s.toJson()],
          'sound': soundOn.toList(),
          'anim': fullAnim,
          'render': engine,
          'video': video,
          'res': res,
        }));
  }

  /// Les écrans retirés ne jouent plus le son ; s'il ne reste personne, le
  /// son revient au téléphone.
  void _fixSound() {
    soundOn.removeWhere((t) => t != phone && !screens.any((s) => s.code == t));
    if (soundOn.isEmpty) soundOn.add(phone);
  }

  void _applyMute() => AudioService.instance.muted = !soundOn.contains(phone);

  String get _hostName {
    final ps = PlayerStore.instance.players;
    return ps.isEmpty ? 'Téléphone' : ps.first.name;
  }

  /// Noms des appareils qui jouent le son.
  String get soundLabel => [
        if (soundOn.contains(phone)) 'Téléphone',
        for (final s in screens)
          if (soundOn.contains(s.code)) s.name,
      ].join(' + ');

  /// Relie l'écran qui affiche [tvCode] (lève ApiError). Une TV reliée
  /// prend le son si le son était sur le téléphone.
  Future<TvScreen> link(String tvCode) async {
    final want = tvCode.trim().toUpperCase();
    // Recherche sur le Wi-Fi local en même temps (marche sans internet)
    final near = Lan.discover(want);
    TvScreen s;
    try {
      final r = await GbServer.rpc(
          'gb_tv_link', {'p_code': want, 'p_name': _hostName});
      final m = Map<String, dynamic>.from(r as Map);
      s = TvScreen(
          '${m['code']}', '${m['host_key']}', '${m['name'] ?? 'Écran'}');
      near.then((f) {
        if (f == null || !screens.contains(s)) return;
        s.lan = f.address;
        _save();
        _resend();
      });
    } on ApiError {
      final f = await near;
      if (f == null) rethrow;
      s = TvScreen(f.code, '', f.name, lan: f.address);
    }
    screens.removeWhere((x) => x.code == s.code);
    screens.add(s);
    if (soundOn.length == 1 && soundOn.contains(phone) && s.name == 'TV') {
      _setSound([s.code]);
    }
    error = null;
    await _save();
    _resend();
    return s;
  }

  Future<void> unlink(String code) async {
    screens.removeWhere((s) => s.code == code);
    if (cam?['from'] == code || cam?['to'] == code) {
      cam = null;
      _syncHostCam();
    }
    _pending.remove(code);
    await _save();
    _resend(); // le son a pu changer d'écran
  }

  Future<void> unlinkAll() async {
    screens.clear();
    cam = null;
    _syncHostCam();
    _pending.clear();
    await _save();
  }

  /// Un seul appareil joue le son ([phone] ou code d'écran).
  Future<void> setSoundOn(String target) async {
    _setSound([target]);
    await _save();
    _resend();
  }

  /// Ajoute ou retire un appareil ; le dernier coché ne se retire pas.
  Future<void> toggleSound(String target) async {
    if (soundOn.contains(target)) {
      if (soundOn.length == 1) return;
      soundOn.remove(target);
    } else {
      soundOn.add(target);
    }
    await _save();
    _resend();
  }

  // ─── Caméra d'un écran affichée sur un autre (tablette → TV) ───

  /// {from, to, sid, front, pos, size, name} ou null (arrêtée).
  Map<String, dynamic>? cam;

  /// Écrans qui peuvent envoyer ou recevoir la caméra (reliés par le
  /// serveur : les 2 écrans s'y échangent la mise en relation).
  List<TvScreen> get camScreens => [
        for (final s in screens)
          if (!s.wifiOnly) s
      ];

  /// Positions de l'image sur l'écran qui la reçoit.
  static const camPositions = ['tr', 'tl', 'br', 'bl', 'full'];
  static const camSizes = ['s', 'm', 'l'];

  /// Caméra de cet appareil (il filme pour un écran) : `cam.from` = [phone].
  ScreenCam? hostCam;

  void _syncHostCam() {
    final c = cam;
    final to = c?['from'] == phone
        ? screens.where((s) => s.code == c!['to'] && !s.wifiOnly).firstOrNull
        : null;
    final cur = hostCam;
    if (to == null) {
      if (cur != null) {
        hostCam = null;
        cur.dispose();
        (cur.client as HostCamPort).close();
      }
      return;
    }
    if (cur == null || (cur.client as HostCamPort).screen.code != to.code) {
      if (cur != null) {
        cur.dispose();
        (cur.client as HostCamPort).close();
      }
      hostCam = ScreenCam(HostCamPort(to));
    }
    hostCam!.update(c);
  }

  /// Lance la caméra de [from] ([phone] = cet appareil) sur [to] (caméra
  /// arrière par défaut).
  void startCam(String from, String to) {
    if (from == to) return;
    final src = screens.where((s) => s.code == from).firstOrNull;
    cam = {
      'from': from,
      'to': to,
      'sid': '${DateTime.now().millisecondsSinceEpoch}',
      'front': cam?['front'] ?? false,
      'pos': cam?['pos'] ?? 'tr',
      'size': cam?['size'] ?? 'm',
      'name': src?.name ?? '',
    };
    _syncHostCam();
    notifyListeners();
    _resendOrLobby();
  }

  void stopCam() {
    if (cam == null) return;
    cam = null;
    _syncHostCam();
    notifyListeners();
    _resendOrLobby();
  }

  /// Change la caméra (avant/arrière), la position ou la taille.
  void setCam({bool? front, String? pos, String? size}) {
    final c = cam;
    if (c == null) return;
    cam = {
      ...c,
      if (front != null) 'front': front,
      if (pos != null) 'pos': pos,
      if (size != null) 'size': size,
    };
    _syncHostCam();
    notifyListeners();
    _resendOrLobby();
  }

  void _resendOrLobby() => _last == null ? pushLobby() : _resend();

  /// Écran d'attente (accueil, réglages).
  void pushLobby() => _push({
        'screen': 'lobby',
        'host': _hostName,
        // comptes du téléphone : la TV affiche leurs dernières parties
        'ids': [for (final p in PlayerStore.instance.players) p.id],
      });

  /// Partie en cours ([screen] = game) ou terminée ([screen] = results).
  void pushGame(DartsGame game, {String screen = 'game', String? next}) {
    final store = PlayerStore.instance;
    _push({
      'screen': screen,
      'host': _hostName,
      'game': game.toJson(),
      if (next != null) 'next': next,
      'colors': {
        for (final p in game.players) p.id: store.colorOf(p.id).toARGB32(),
      },
    });
  }

  /// Tableau d'un tournoi (entre les matchs).
  void pushTournament(Map<String, dynamic> tournament) => _push({
        'screen': 'tournament',
        'host': _hostName,
        'tournament': tournament,
      });

  /// Renvoie le dernier état (réglage changé).
  void refresh() => _resend();

  bool _paused = false;
  Map<String, dynamic>? _away;

  /// Appli quittée ou passée en arrière-plan sur le téléphone : les écrans
  /// reviennent à l'attente (sinon la partie y restait affichée). Ce qui
  /// serait envoyé entre-temps est gardé, et la partie revient au retour.
  void setPaused(bool on) {
    if (on == _paused) return;
    if (on) {
      final keep = _last;
      if (keep != null && keep['screen'] != 'lobby') pushLobby();
      _away = keep != null && keep['screen'] != 'lobby' ? keep : null;
      _paused = true;
    } else {
      _paused = false;
      final back = _away;
      _away = null;
      if (back != null) _push(back);
    }
  }

  void _resend() {
    final last = _last;
    if (last != null) _push(last);
  }

  int _lastAt = 0;

  /// Identifiant de ce téléphone (tiré au démarrage) : l'écran ne compare
  /// les heures d'envoi qu'entre les envois d'un même téléphone (un autre
  /// téléphone dont l'horloge retarde n'est pas ignoré).
  final String _src = '${math.Random().nextInt(1 << 32)}';

  void _push(Map<String, dynamic> state) {
    if (!enabled) return;
    if (_paused) {
      // pas en écran d'attente pendant l'absence : renvoyé au retour
      _away = state['screen'] == 'lobby' ? null : state;
      return;
    }
    _last = state;
    // heure d'envoi : l'écran garde le plus récent (serveur ou Wi-Fi) et
    // ignore un doublon (même heure) → toujours croissante, même pour 2
    // envois dans la même milliseconde
    final at = math.max(DateTime.now().millisecondsSinceEpoch, _lastAt + 1);
    _lastAt = at;
    for (final s in screens) {
      // Chaque écran sait s'il doit jouer le son
      final st = {
        ...state,
        'at': at,
        'src': _src,
        'sound': soundOn.contains(s.code),
        'skin': BoardSkin.current.value.id,
        'ring': RingAnim.current.value.id,
        'boards': PlayerBoards.instance.all,
        if (PlayerBoards.instance.of(PlayerStore.instance.owner?.key)
            case final b?)
          'idleBoard': b.id,
        'cricket': CricketStyle.current.value,
        'theme': Tv.skin.value.id,
        'calls': AudioService.instance.dartCalls,
        'anim': fullAnim,
        // engine : pour les écrans en 0.6.22
        'gfx': {'render': engine, 'engine': engine, 'video': video, 'res': res},
        'tease': AudioService.instance.teasing,
        'intro': GameIntro.on.value,
        'names': AudioService.instance.turnNames,
        'pron': AudioService.instance.pronunciations,
        'wall': Wallpaper.instance.forTv,
        // musique des menus : l'écran joue le même morceau que nous
        'music': {
          't': AudioService.instance.menuTrack,
          'n': AudioService.instance.musicStarts.value,
        },
        if (cam case final c?) 'cam': c,
      };
      if (!s.wifiOnly) {
        _pending[s.code] = st;
        if (!_sending.contains(s.code)) _flush(s);
      }
      if (s.lan != null) {
        _lanPending[s.code] = st;
        if (!_lanSending.contains(s.code)) _flushLan(s);
      } else {
        _rediscover(s);
      }
    }
  }

  // ─── Wi-Fi local ───

  final _lanPending = <String, Map<String, dynamic>>{};
  final _lanSending = <String>{};
  final _lanOk = <String, bool>{};
  final _lastLook = <String, DateTime>{};

  /// L'écran répond-il sur le Wi-Fi local ?
  bool lanWorks(TvScreen s) => s.lan != null && (_lanOk[s.code] ?? true);

  Future<void> _flushLan(TvScreen s) async {
    _lanSending.add(s.code);
    try {
      while (_lanPending.containsKey(s.code) &&
          screens.contains(s) &&
          s.lan != null) {
        final st = _lanPending.remove(s.code)!;
        final ok = await Lan.push(s.lan!, s.code, st);
        if (ok != _lanOk[s.code]) {
          _lanOk[s.code] = ok;
          if (ok && s.wifiOnly) error = null;
          notifyListeners();
        }
        if (!ok) {
          if (s.wifiOnly) {
            error = '${s.label} ne répond pas sur le Wi-Fi';
            notifyListeners();
          }
          // l'adresse a pu changer : on la recherche
          _rediscover(s, force: true);
          return;
        }
      }
    } finally {
      _lanSending.remove(s.code);
    }
  }

  /// Recherche l'écran sur le Wi-Fi (au plus une fois toutes les 20 s).
  Future<void> _rediscover(TvScreen s, {bool force = false}) async {
    if (!Lan.enabled) return;
    final last = _lastLook[s.code];
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 20)) {
      return;
    }
    _lastLook[s.code] = DateTime.now();
    final f = await Lan.discover(s.code);
    if (f == null || !screens.contains(s)) return;
    final changed = s.lan != f.address;
    s.lan = f.address;
    _lanOk[s.code] = true;
    if (changed) await _save();
    _resend();
  }

  /// Envoi « le dernier gagne » par écran.
  Future<void> _flush(TvScreen s) async {
    _sending.add(s.code);
    try {
      while (_pending.containsKey(s.code) && screens.contains(s)) {
        final st = _pending.remove(s.code)!;
        try {
          await GbServer.rpc('gb_tv_push',
              {'p_code': s.code, 'p_host_key': s.hostKey, 'p_state': st});
          if (error != null) {
            error = null;
            notifyListeners();
          }
        } on ApiError catch (e) {
          if (e.code == 'tv_host' || e.code == 'tv_code') {
            // Écran éteint depuis 2 jours, ou un autre téléphone l'a pris
            error = '${s.label} n\'est plus relié à ce téléphone';
            await unlink(s.code);
            return;
          }
          // hors ligne : on retente avec l'état le plus récent (pas
          // d'erreur affichée si le Wi-Fi local passe)
          final msg = lanWorks(s) ? null : e.message;
          if (msg != error) {
            error = msg;
            notifyListeners();
          }
          _pending.putIfAbsent(s.code, () => st);
          if (s.lan == null) _rediscover(s);
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
    } finally {
      _sending.remove(s.code);
    }
  }
}

/// L'appareil qui pilote filme pour l'écran [screen] : il parle à l'écran
/// avec sa clé de liaison (`gb_tv_host_signal` / `gb_tv_host_signals`),
/// messages relus toutes les 1,5 s pendant la caméra.
class HostCamPort implements CamPort {
  HostCamPort(this.screen);
  final TvScreen screen;

  final _ctrl = StreamController<Map<String, dynamic>>.broadcast();
  Timer? _poll;
  int _since = 0;
  bool _busy = false;
  bool _closed = false;

  @override
  String? get camId => TvLink.phone;

  @override
  Stream<Map<String, dynamic>> get signals => _ctrl.stream;

  @override
  List<dynamic> ice = const [];

  @override
  set signalsWanted(bool v) {
    _poll?.cancel();
    _poll = v && !_closed
        ? Timer.periodic(
            const Duration(milliseconds: 1500), (_) => fetchSignals())
        : null;
  }

  @override
  Future<void> fetchSignals() async {
    if (_busy || _closed) return;
    _busy = true;
    try {
      final r = Map<String, dynamic>.from(await GbServer.rpc(
          'gb_tv_host_signals', {
        'p_code': screen.code,
        'p_host_key': screen.hostKey,
        'p_since': _since
      }) as Map);
      if (r['ice'] is List) ice = r['ice'] as List;
      for (final e in (r['signals'] as List? ?? const [])) {
        final m = Map<String, dynamic>.from(e as Map);
        _since = m['id'] is num && (m['id'] as num) > _since
            ? (m['id'] as num).toInt()
            : _since;
        if (!_closed) {
          _ctrl.add({
            ...Map<String, dynamic>.from(m['msg'] as Map),
            'from': m['from']
          });
        }
      }
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  @override
  Future<bool> signal(String to, Map<String, dynamic> msg) async {
    if (_closed) return false;
    try {
      await GbServer.rpc('gb_tv_host_signal',
          {'p_code': screen.code, 'p_host_key': screen.hostKey, 'p_msg': msg});
      return true;
    } catch (_) {
      return false;
    }
  }

  void close() {
    _closed = true;
    _poll?.cancel();
    _ctrl.close();
  }
}
