import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/tv/tv_idle.dart';

void main() {
  test('La vitrine de la TV montre tous les jeux', () {
    final games = GameShowcase.games;
    expect(games.where((g) => g.$1 == '01').length, 5);
    expect(games.where((g) => g.$1 == 'CRICKET').length, 9);
    expect(games.where((g) => g.$1 == 'PARTY'), isNotEmpty);
    expect(games.where((g) => g.$1 == 'ENTRAÎNEMENT'), isNotEmpty);
  });

  testWidgets('Écran d\'attente : 2 colonnes de 4 qui montent', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: SizedBox(width: 400, height: 400, child: GameShowcase())));
    final g = GameShowcase.games;
    Finder tile(int i) => find.byKey(ValueKey('show-${g[i].$1}-${g[i].$2.id}'));
    expect(tile(0), findsOneWidget);
    expect(tile(7), findsOneWidget);
    final y0 = tester.getTopLeft(tile(2)).dy;
    await tester.pump(GameShowcase.every);
    await tester.pump(const Duration(milliseconds: 700));
    // la 1re rangée est sortie, la 3e est montée d'une rangée
    expect(tile(0), findsNothing);
    expect(tile(9), findsOneWidget);
    expect(tester.getTopLeft(tile(2)).dy, lessThan(y0));
    await tester.pumpWidget(const SizedBox());
  });
}
