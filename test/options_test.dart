import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/board_service.dart';
import 'package:granboard_proto/players.dart';
import 'package:granboard_proto/ui/dartboard.dart';
import 'package:granboard_proto/ui/home_page.dart';
import 'package:granboard_proto/ui/options_page.dart';
import 'package:granboard_proto/ui/players_page.dart';
import 'package:granboard_proto/ui/ring_anim.dart';
import 'package:granboard_proto/ui/setup_widgets.dart';
import 'package:granboard_proto/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_server.dart';

Future<void> phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(2160, 1080);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

Future<void> frames(WidgetTester tester, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'welcome_done_v1': true});
    FakeServer().install();
    await PlayerStore.instance.load();
    await BoardService.instance.init();
  });

  testWidgets('Tuile OPTIONS : joueurs à gauche, réglages à droite',
      (tester) async {
    await phone(tester);
    final store = PlayerStore.instance;
    await store.register('Foc', '1234');
    await store.register('Ced', '1234');
    await tester
        .pumpWidget(MaterialApp(theme: Tv.theme(), home: const HomePage()));
    await frames(tester);
    // la tuile Options est devenue Ma page, Options passe dans la barre
    expect(find.text('MA PAGE'), findsOneWidget);
    expect(find.text('FOC · PROGRESSION'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bar-options')));
    await frames(tester);
    expect(find.byType(OptionsPage), findsOneWidget);
    expect(tester.widget<SetupBand>(find.byType(SetupBand)).title, 'Options');
    expect(tester.takeException(), isNull);
    expect(find.text('JOUEURS (2)'), findsOneWidget);
    expect(find.text('FOC'), findsOneWidget);
    expect(find.text('CED'), findsOneWidget);
    expect(find.text('Style de la cible'), findsOneWidget);

    // Un joueur : sa fiche
    await tester.tap(find.text('CED'));
    await frames(tester);
    expect(find.byType(PlayerDetailPage), findsOneWidget);
    Navigator.of(tester.element(find.byType(PlayerDetailPage))).pop();
    await frames(tester);

    // Plus de choix du thème de l'appli (v0.6.35)
    expect(find.byKey(const ValueKey('opt-theme')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Animation du contour : 12 aperçus, choix gardé', (tester) async {
    await phone(tester);
    await tester
        .pumpWidget(MaterialApp(theme: Tv.theme(), home: const HomePage()));
    await frames(tester);
    await tester.tap(find.byKey(const ValueKey('bar-options')));
    await frames(tester);
    expect(RingAnim.current.value, RingAnim.fast);
    await tester.tap(find.byKey(const ValueKey('opt-ring')));
    await frames(tester, 10);
    expect(find.text('ANIMATION DU CONTOUR'), findsWidgets);
    expect(find.byType(AnimatedDartboard), findsNWidgets(12));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('ring-rainbow')));
    await tester.tap(find.byKey(const ValueKey('ring-rainbow')));
    await frames(tester);
    expect(RingAnim.current.value, RingAnim.rainbow);
    final p = await SharedPreferences.getInstance();
    expect(p.getString('ring_anim_v1'), 'rainbow');
    RingAnim.current.value = RingAnim.fast;
  });

  testWidgets('Options : tableau sur petit écran et actions conservées',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await PlayerStore.instance.register('Foc', '1234');
    await tester.pumpWidget(
        MaterialApp(theme: Tv.theme(), home: const OptionsPage()));
    await frames(tester);
    expect(find.text('JOUEURS (1)'), findsOneWidget);
    expect(find.byKey(const ValueKey('opt-theme')), findsNothing);
    expect(find.byKey(const ValueKey('opt-board')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('opt-settings')));
    expect(find.byKey(const ValueKey('opt-settings')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
