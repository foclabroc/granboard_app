// Télécommande : tout ce qu'on touche doit aussi se choisir aux flèches.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/board_service.dart';
import 'package:granboard_proto/game/x01.dart';
import 'package:granboard_proto/online/relay.dart';
import 'package:granboard_proto/players.dart';
import 'package:granboard_proto/ui/account_page.dart';
import 'package:granboard_proto/ui/game_page.dart';
import 'package:granboard_proto/ui/game_picker_page.dart';
import 'package:granboard_proto/ui/home_page.dart';
import 'package:granboard_proto/ui/online_page.dart';
import 'package:granboard_proto/ui/options_page.dart';
import 'package:granboard_proto/ui/players_page.dart';
import 'package:granboard_proto/ui/ranking_page.dart';
import 'package:granboard_proto/ui/setup_page.dart';
import 'package:granboard_proto/ui/sound_settings.dart';
import 'package:granboard_proto/ui/stats_page.dart';
import 'package:granboard_proto/ui/theme.dart';
import 'package:granboard_proto/ui/tournament_page.dart';
import 'package:granboard_proto/ui/tv_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_server.dart';

Future<void> box(WidgetTester tester) async {
  // Box Android TV : 960 × 540 logiques
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

Future<void> frames(WidgetTester tester, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Widget app(Widget home) => MaterialApp(
    theme: Tv.theme(), builder: Tv.appBuilder, home: home);

/// Zones qu'on peut toucher mais pas choisir à la télécommande : un
/// GestureDetector(onTap) sans élément focusable de la même taille autour.
List<String> unreachable(WidgetTester tester) {
  final bad = <String>[];
  for (final e in find.byType(GestureDetector).hitTestable().evaluate()) {
    final g = e.widget as GestureDetector;
    if (g.onTap == null) continue;
    final ro = e.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize) continue;
    final rect = ro.localToGlobal(Offset.zero) & ro.size;
    if (rect.width < 2 || rect.height < 2) continue;
    // nœud de focus le plus proche au-dessus
    FocusNode? node = Focus.maybeOf(e, scopeOk: true);
    // poignées de sélection de texte : pas des boutons
    if (e.findAncestorWidgetOfExactType<CompositedTransformFollower>() !=
        null) {
      continue;
    }
    // contrôle exclu exprès (interrupteur d'une ligne) : c'est la ligne
    // autour qui se choisit
    final excluded = e.findAncestorWidgetOfExactType<ExcludeFocus>() != null;
    if (excluded) {
      for (final a in [node, ...?node?.ancestors]) {
        if (a != null && a is! FocusScopeNode && a.canRequestFocus &&
            !a.skipTraversal) {
          node = a;
          break;
        }
      }
    }
    var ok = false;
    final n = node;
    if (n != null && n.canRequestFocus && !n.skipTraversal) {
      final nro = n.context?.findRenderObject();
      if (nro is RenderBox && nro.hasSize) {
        final nr = nro.localToGlobal(Offset.zero) & nro.size;
        ok = excluded ||
            nr.width * nr.height <= rect.width * rect.height * 6 + 4000;
      }
    }
    if (!ok) {
      final texts = find
          .descendant(of: find.byElementPredicate((x) => x == e), matching: find.byType(Text))
          .evaluate()
          .map((t) => (t.widget as Text).data ?? '')
          .where((s) => s.isNotEmpty)
          .take(2)
          .join(' / ');
      final label = texts.isEmpty ? '${e.widget.key ?? ''}' : texts;
      final chain = <String>[];
      e.visitAncestorElements((a) {
        chain.add(a.widget.runtimeType.toString());
        return chain.length < 12;
      });
      bad.add('$label @ ${rect.topLeft.dx.round()},${rect.topLeft.dy.round()} ${rect.size} node=${n?.debugLabel}/${n?.canRequestFocus}/${n?.skipTraversal} ${chain.join(">")}');
    }
  }
  return bad;
}

void main() {
  setUp(() async {
    Relay.enabled = false;
    SharedPreferences.setMockInitialValues({'welcome_done_v1': true});
    FakeServer().install();
    await PlayerStore.instance.load();
    await BoardService.instance.init();
    final store = PlayerStore.instance;
    for (final n in ['Foc', 'Ced']) {
      await store.register(n, '1234');
    }
  });

  testWidgets('Chaque écran : tout ce qui se touche se choisit aux flèches',
      (tester) async {
    await box(tester);
    final store = PlayerStore.instance;
    final foc = store.players.first;
    final players = [
      X01Player(id: foc.key, name: foc.name),
      X01Player(id: store.players[1].key, name: store.players[1].name),
    ];
    final screens = <String, Widget>{
      'accueil': const HomePage(),
      'mosaïque 01': const GamePickerPage(kind: 'x01'),
      'mosaïque party': const GamePickerPage(kind: 'party'),
      'réglages 501': const SetupPage(kind: 'x01', game: '501'),
      'réglages 01': const SetupPage(kind: 'x01'),
      'partie': GamePage(
          settings: const X01Settings(startScore: 501), players: players),
      'options': const OptionsPage(),
      'joueurs': const PlayersPage(),
      'fiche joueur': PlayerDetailPage(player: foc),
      'compte': const AccountPage(),
      'classements': const RankingPage(),
      'en ligne': const OnlinePage(),
      'tournois': const TournamentsPage(),
      'ma page': PlayerStatsPage(id: foc.key, name: foc.name, color: foc.color),
    };
    final all = <String>[];
    for (final s in screens.entries) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(s.value));
      await frames(tester);
      for (final b in unreachable(tester)) {
        all.add('${s.key} : $b');
      }
    }
    // fenêtres du bas
    final sheets = <String, Future<void> Function(BuildContext)>{
      'cibles': showBoardSkinSheet,
      'son': showSoundSettings,
      'tv': showTvSheet,
    };
    for (final s in sheets.entries) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(Builder(
          builder: (c) => Scaffold(
              body: Center(
                  child: TextButton(
                      key: const Key('open'),
                      onPressed: () => s.value(c),
                      child: const Text('open')))))));
      await tester.tap(find.byKey(const Key('open')));
      await frames(tester);
      for (final b in unreachable(tester)) {
        all.add('${s.key} : $b');
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
    expect(all, isEmpty, reason: all.join('\n'));
  });

  testWidgets('Accueil à la télécommande : flèches + OK ouvrent un jeu',
      (tester) async {
    await box(tester);
    await tester.pumpWidget(app(const HomePage()));
    await frames(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await frames(tester, 2);
    expect(FocusManager.instance.primaryFocus?.context, isNotNull);
    // le cadre lumineux suit l'élément choisi
    expect(find.byKey(const Key('focus-ring')), findsOneWidget);
    // descendre jusqu'aux tuiles puis OK
    for (var i = 0; i < 3; i++) {
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx != null &&
          ctx.findAncestorWidgetOfExactType<KeyedSubtree>() != null) {}
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await frames(tester, 2);
    }
    final before = find.byType(GamePickerPage).evaluate().length +
        find.byType(SetupPage).evaluate().length;
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await frames(tester);
    final after = find.byType(GamePickerPage).evaluate().length +
        find.byType(SetupPage).evaluate().length +
        find.byType(OptionsPage).evaluate().length +
        find.byType(TournamentsPage).evaluate().length +
        find.byType(OnlinePage).evaluate().length +
        find.byType(PlayerStatsPage).evaluate().length;
    expect(after, greaterThan(before));
  });

  testWidgets('Partie : OK = SUIVANT quand aucun bouton n\'est choisi',
      (tester) async {
    await box(tester);
    final store = PlayerStore.instance;
    final players = [
      for (final p in store.players) X01Player(id: p.key, name: p.name)
    ];
    final g = X01Game(const X01Settings(startScore: 501), players);
    await tester.pumpWidget(app(GamePage(
        settings: const X01Settings(startScore: 501),
        players: players,
        game: g)));
    await frames(tester);
    expect(g.current, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await frames(tester, 2);
    expect(g.current, 1);
  });

  testWidgets('Code PIN tapé avec les chiffres de la télécommande',
      (tester) async {
    await box(tester);
    await tester.pumpWidget(app(const AccountPage(initialPseudo: 'Foc')));
    await frames(tester);
    // pseudo pas en cours de saisie : les chiffres vont au code
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    for (final k in [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
    ]) {
      await tester.sendKeyEvent(k);
      await tester.pump();
    }
    // 3 points remplis sur 4 (le 4e lance la connexion)
    final state = tester.state(find.byType(AccountPage)) as dynamic;
    expect(state.pinLength, 3);
  });
}
