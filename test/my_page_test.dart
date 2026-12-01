import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/board_service.dart';
import 'package:granboard_proto/game/cricket.dart';
import 'package:granboard_proto/game/throws.dart';
import 'package:granboard_proto/game/x01.dart';
import 'package:granboard_proto/granboard.dart';
import 'package:granboard_proto/players.dart';
import 'package:granboard_proto/ui/game_detail_page.dart';
import 'package:granboard_proto/ui/heat_board.dart';
import 'package:granboard_proto/ui/stats_page.dart';
import 'package:granboard_proto/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_server.dart';

const t20 = DartHit(20, 3, Ring.triple);
const s20 = DartHit(20, 1, Ring.singleOuter);
DartHit d(int n) => DartHit(n, 2, Ring.double);

Future<void> phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(2160, 1080);
  tester.view.devicePixelRatio = 2.75; // 785 × 392
  addTearDown(tester.view.reset);
}

Future<void> wait(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 301 gagné en 9 fléchettes (T20 T20 T20, T20 T20 S20 / bust, D…)
X01Game x01(String id) {
  final g = X01Game(
      const X01Settings(startScore: 301), [X01Player(id: id, name: 'Foc')]);
  for (final h in [t20, t20, t20]) {
    g.throwDart(h);
  }
  g.next(); // 121
  for (final h in [t20, s20, null]) {
    g.throwDart(h);
  }
  g.next(); // 41
  g.throwDart(const DartHit(1, 1, Ring.singleInner)); // 40
  g.throwDart(d(20)); // fini
  return g;
}

void main() {
  test('Fléchettes encodées puis relues, stats avancées du 01', () {
    final g = x01('1');
    expect(g.finished, isTrue);
    final s = encodeThrows(g, 0)!;
    expect(s, '301:t20.t20.t20,121:t20.o20.m,41:i1.d20*');
    final turns = parseThrows(s);
    expect(turns.length, 3);
    expect(turns[0].total, 180);
    expect(turns[2].finish, isTrue);
    expect(turns[1].darts[2], isNull);
    final a = advX01(g, 0);
    expect(a['f9p'], 301);
    expect(a['f9d'], 8);
    expect(a['t180'], 1);
    expect(a['dd'], 1, reason: 'seule la fléchette à 40 avait un double');
    expect(a['dh'], 1);
    // Cricket : marques par manche
    final c = CricketGame(
        const CricketSettings(), const [X01Player(id: '1', name: 'Foc')]);
    for (final h in [t20, t20, s20]) {
      c.throwDart(h);
    }
    expect(advCricket(c, 0)['m7'], 1);
    for (final t in ['o20', 'i5', 'd16', 't19', 'b', 'B', 'm']) {
      expect(dartToken(parseDartToken(t)), t);
    }
  });

  group('Ma page', () {
    late PlayerProfile foc;
    late FakeServer server;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      server = FakeServer()..install();
      await PlayerStore.instance.load();
      await BoardService.instance.init();
      foc = await PlayerStore.instance.register('Foc', '1234');
      await PlayerStore.instance.recordX01(x01(foc.key));
      await PlayerStore.instance.recordX01(x01(foc.key));
    });

    test('Partie envoyée avec ses fléchettes et ses stats avancées', () {
      final p = (server.games.values.first['players'] as List).first as Map;
      expect(p['throws'], startsWith('301:t20.t20.t20'));
      expect((p['adv'] as Map)['t180'], 1);
    });

    testWidgets('Onglets : progression, stats, cible, parties → détail',
        (tester) async {
      await phone(tester);
      await tester.pumpWidget(MaterialApp(
          theme: Tv.theme(),
          home: PlayerStatsPage(
              id: foc.key, name: foc.name, color: kPlayerColors[1])));
      await wait(tester);
      expect(find.byKey(const ValueKey('stats-chart')), findsOneWidget);
      // Personnaliser : la fiche du joueur, sur l'onglet perso
      await tester.ensureVisible(find.byKey(const ValueKey('mp-customize')));
      await tester.tap(find.byKey(const ValueKey('mp-customize')));
      await wait(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const ValueKey('pane-perso')), findsOneWidget);
      expect(find.byKey(const ValueKey('player-board')), findsOneWidget);
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('mp-months')), 300,
          scrollable: find.byType(Scrollable).last);
      expect(find.byKey(const ValueKey('mp-records')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('mp-tab-stats')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const ValueKey('mp-x01')), findsOneWidget);
      expect(find.text('9 PREMIÈRES'), findsOneWidget);
      expect(find.text('100 %'), findsWidgets, reason: 'doubles de fin 2/2');
      // filtre Cricket : plus de carte 01
      await tester.tap(find.byKey(const ValueKey('mp-kind-cricket')));
      await wait(tester);
      expect(find.byKey(const ValueKey('mp-x01')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('mp-kind-all')));
      await wait(tester);

      await tester.tap(find.byKey(const ValueKey('mp-tab-board')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(HeatBoard), findsOneWidget);
      expect(find.text('T20'), findsWidgets);
      expect(find.text('16 fléchettes'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('mp-tab-games')));
      await wait(tester);
      await tester.tap(find.byKey(const ValueKey('game-1')));
      await wait(tester);
      expect(find.byType(GameDetailPage), findsOneWidget);
      expect(find.text('M1'), findsOneWidget);
      expect(find.text('FIN !'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
