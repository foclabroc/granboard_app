import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/game/cricket.dart';
import 'package:granboard_proto/game/practice.dart';
import 'package:granboard_proto/game/x01.dart';
import 'package:granboard_proto/granboard.dart';
import 'package:granboard_proto/ui/game_page.dart';
import 'package:granboard_proto/ui/theme.dart';
import 'package:granboard_proto/ui/victory.dart';

List<X01Player> players(int n) => [
      for (var i = 0; i < n; i++)
        X01Player(id: 'guest-${i + 1}', name: 'Joueur ${i + 1}'),
    ];

PracticeGame finished(int n) {
  final g = PracticeGame(
      const PracticeSettings(PracticeKind.countUp, rounds: 1), players(n));
  for (var p = 0; p < n; p++) {
    for (var d = 0; d < 3; d++) {
      g.throwDart(DartHit(20 - p, 3, Ring.triple));
    }
    g.next();
  }
  return g;
}

void main() {
  test('Podium : meilleur d\'abord, 3 places au plus', () {
    final g = finished(4);
    expect(g.finished, isTrue);
    final p = podiumOf(g);
    expect(p.length, 3);
    expect(p.first.name, 'Joueur 1');
    expect(p[1].name, 'Joueur 2');
    final c = CricketGame(
        const CricketSettings(teams: true),
        [
          for (var i = 0; i < 4; i++)
            X01Player(id: 'guest-$i', name: 'J$i', team: i % 2),
        ]);
    expect(podiumOf(c).first.players.length, 2, reason: 'équipe');
  });

  testWidgets('Écran de victoire par-dessus les résultats, fermé au toucher',
      (t) async {
    VictoryIntro.enabled = true;
    addTearDown(() => VictoryIntro.enabled = false);
    t.view.physicalSize = const Size(785, 392) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        theme: Tv.theme(),
        builder: Tv.appBuilder,
        home: resultsPageFor(finished(3))));
    await t.pump(const Duration(seconds: 3));
    expect(find.byKey(const Key('victory')), findsOneWidget);
    expect(find.text('JOUEUR 1'), findsWidgets);
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const Key('victory')));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('victory')), findsNothing);
    await t.pump(VictoryIntro.stay);
  });
}
