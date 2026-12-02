import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'audio.dart';
import 'board_lights.dart';
import 'board_service.dart';
import 'media.dart';
import 'online/online.dart';
import 'players.dart';
import 'server.dart';
import 'tv/screen_cam.dart';
import 'tv/tv_home.dart';
import 'settings_sync.dart';
import 'tv_link.dart';
import 'ui/award.dart' show AwardPlayer;
import 'ui/cricket_view.dart' show CricketStyle;
import 'ui/dartboard.dart' show BoardSkin;
import 'ui/ring_anim.dart';
import 'ui/game_intro.dart';
import 'game/personas.dart';
import 'ui/game_page.dart' show AutoNext;
import 'tv/tv_gfx.dart';
import 'ui/boot_page.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';
import 'ui/wallpaper.dart';
import 'update_check.dart';

const kPrefTvMode = 'tv_mode';

/// Vrai sur une Android TV.
Future<bool> isAndroidTv() async {
  try {
    return await const MethodChannel('granboard/device')
            .invokeMethod<bool>('isTv') ??
        false;
  } catch (_) {
    return false;
  }
}

/// Mode écran : appareil choisi comme écran (tablette…), ou Android TV
/// (box) sauf si on l'utilise seule, sans téléphone (pref `tv_mode` = faux).
Future<bool> detectTv() async {
  final androidTv = await isAndroidTv();
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(kPrefTvMode) ?? androidTv;
  } catch (_) {
    return androidTv;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final androidTv = await isAndroidTv();
  final tv = await detectTv();
  // Box Android TV utilisée seule : mêmes réglages qu'un écran (peu
  // puissante, lecteurs de sons classiques)
  AudioService.instance.tvDevice = tv || androidTv;
  // Écran TV (souvent peu puissant) : animations continues coupées
  Perf.lite = tv || androidTv;
  // Android TV : moteur de rendu et décodeur vidéo choisis par le téléphone
  TvGfx.enabled = androidTv;
  if (androidTv) await TvGfx.load();
  await Future.wait([
    AudioService.instance.init(),
    BoardSkin.load(),
    RingAnim.load(),
    GameIntro.load(),
    PersonaRecords.instance.load(),
    CricketStyle.load(),
    Tv.load(),
    Wallpaper.instance.load(),
    MediaStore.instance.load(),
    if (!tv) BoardService.instance.init(),
    if (!tv) BoardLights.instance.load(),
    if (!tv) PlayerStore.instance.load(),
  ]);
  TvLink.enabled = !tv;
  // Photos et sons des joueurs : demandés avec le jeton d'un compte
  if (!tv) GbServer.mediaAuth = () => PlayerStore.instance.anyToken;
  if (!tv) await AutoNext.load();
  if (!tv) await TvLink.instance.load();
  if (!tv) await SettingsSync.instance.load();
  // Jamais de mise en veille de l'écran tant que l'appli est ouverte
  WakelockPlus.enable().catchError((_) {});
  runApp(GranBoardApp(tv: tv, androidTv: androidTv));
  // Comptes : vérifie les sessions, envoie les parties en attente
  if (!tv) {
    PlayerStore.instance.sync();
    // Hors ligne : renvoi automatique dès que le réseau revient
    PlayerStore.instance.startAutoSync();
    // Jeu en ligne : présence et défis tant que l'appli est ouverte
    OnlineService.instance.start();
  }
}

class GranBoardApp extends StatefulWidget {
  final bool tv;
  final bool androidTv;
  const GranBoardApp({super.key, this.tv = false, this.androidTv = false});

  @override
  State<GranBoardApp> createState() => GranBoardAppState();
}

class GranBoardAppState extends State<GranBoardApp> {
  late bool tv = widget.tv;

  /// Bouton Accueil : plus de son en arrière-plan ; sur Android TV l'appli
  /// se ferme (elle ne tourne pas cachée derrière l'accueil de la TV).
  late final AppLifecycleListener _life = AppLifecycleListener(
    onStateChange: (state) {
      if (state == AppLifecycleState.paused) {
        AudioService.instance.background = true;
        AwardPlayer.stop();
        // Réglages changés : gardés sur le compte du profil principal
        if (!tv) SettingsSync.instance.save();
        // la TV revient à l'attente tant que l'appli n'est pas rouverte
        if (!tv) TvLink.instance.setPaused(true);
        if (widget.androidTv && tv) SystemNavigator.pop();
      } else if (state == AppLifecycleState.resumed) {
        AudioService.instance.background = false;
        if (!tv) TvLink.instance.setPaused(false);
      }
    },
  );

  @override
  void initState() {
    super.initState();
    _life; // écoute dès le départ
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  /// Bascule téléphone ↔ écran TV (mémorisé).
  Future<void> setTvMode(bool on) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kPrefTvMode, on);
    TvLink.enabled = !on;
    if (!on) {
      await Future.wait([
        BoardService.instance.init(),
        PlayerStore.instance.load(),
        TvLink.instance.load(),
      ]);
    }
    if (!on) GbServer.mediaAuth = () => PlayerStore.instance.anyToken;
    on ? OnlineService.instance.stop() : OnlineService.instance.start();
    setState(() => tv = on);
  }

  @override
  Widget build(BuildContext context) {
    // Tout se redessine quand le thème change
    // (thème de l'appli, ou celui du jeu en cours)
    return ListenableBuilder(
      listenable: Tv.changes,
      builder: (context, _) => _app(),
    );
  }

  Widget _app() {
    return MaterialApp(
      title: 'Foclaboard',
      debugShowCheckedModeBanner: false,
      theme: Tv.theme(),
      builder: (context, child) => Tv.appBuilder(
          context,
          // caméra de cet appareil envoyée à la TV : petit aperçu par-dessus
          Stack(fit: StackFit.expand, children: [
            child ?? const SizedBox.shrink(),
            ListenableBuilder(
              listenable: TvLink.instance,
              builder: (context, _) => TvLink.instance.hostCam == null
                  ? const SizedBox.shrink()
                  : ScreenCamLayer(cam: TvLink.instance.hostCam!, host: true),
            ),
          ])),
      home: UpdateGate(
        key: updateGateKey,
        // petite barre de chargement : sons, images et effets préparés
        child: BootGate(
          child: tv
              ? TvHome(
                  key: const ValueKey('tv'),
                  deviceName: widget.androidTv ? 'TV' : 'Tablette',
                  onPhoneMode: () => setTvMode(false),
                  phoneModeLabel: widget.androidTv
                      ? 'UTILISER CETTE BOX SANS TÉLÉPHONE'
                      : 'MODE TÉLÉPHONE',
                )
              : const HomePage(key: ValueKey('phone')),
        ),
      ),
    );
  }
}
