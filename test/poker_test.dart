import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/game/practice.dart';
import 'package:granboard_proto/game/x01.dart';
import 'package:granboard_proto/granboard.dart';

List<X01Player> players(int n) => [
      for (var i = 0; i < n; i++)
        X01Player(id: 'guest-${i + 1}', name: 'J${i + 1}'),
    ];
int c(int n, int s) => PokerCard.codeOf(n, s);
DartHit h(int n, Ring r) => DartHit(
    n,
    r == Ring.double
        ? 2
        : r == Ring.triple
            ? 3
            : 1,
    r);

void main() {
  test('Mains : noms, hauteur, joker', () {
    expect(pokerHand([c(13, 0), c(13, 1), c(2, 2)]).name, 'PAIRE DE ROIS');
    final kk = pokerHand([c(13, 0), c(13, 1), c(2, 2), c(5, 3), c(9, 0)]);
    final qq = pokerHand([c(12, 0), c(12, 1), c(1, 2), c(5, 3), c(9, 0)]);
    expect(PokerHand.compare(kk.key, qq.key), greaterThan(0));
    final kkAce = pokerHand([c(13, 2), c(13, 3), c(1, 2), c(5, 3), c(9, 0)]);
    expect(PokerHand.compare(kkAce.key, kk.key), greaterThan(0),
        reason: 'kicker');
    expect(pokerHand([c(7, 0), c(7, 1), c(7, 2), c(3, 3), c(3, 0)]).name,
        'FULL AUX 7 PAR LES 3');
    expect(
        pokerHand([100, c(13, 0), c(13, 1), c(4, 2)]).name, 'BRELAN DE ROIS');
    expect(
        pokerHand([c(10, 3), c(11, 3), c(12, 3), c(13, 3), c(1, 3)]).cat, 10);
    expect(pokerHand([c(2, 0), c(3, 1), c(4, 2), c(5, 3), c(1, 0)]).name,
        'QUINTE AU 5');
    expect(pokerHand([100, 100, 100, 100, c(4, 0)]).cat, 9);
    expect(pokerHand([100, 100, 100, c(12, 2), c(13, 2)]).cat, 10);
    expect(pokerHand([0, 215, 0]).cat, 0);
    // la paire seule est surlignée
    expect(kk.used.length, 2);
  });

  test('Donne : cartes, brûlées, doublons, abattage et jetons', () {
    final g = PracticeGame(
        const PracticeSettings(PracticeKind.pokerDarts, rounds: 3), players(2));
    expect(g.roundLimit, 6);
    g.throwDart(h(13, Ring.singleOuter)); // R♥
    g.throwDart(h(13, Ring.singleOuter)); // déjà tirée
    g.throwDart(h(17, Ring.triple)); // brûlée
    expect(pokerCards(g, 0), [c(13, 2), 300 + c(13, 2), 217]);
    expect(
        g.targetZones.any((z) => z.number == 13 && z.ring == Ring.singleOuter),
        isFalse,
        reason: 'case éteinte');
    g.next();
    g.throwDart(h(2, Ring.singleInner));
    g.next();
    // 2e tour
    g.throwDart(h(13, Ring.double)); // R♠ : paire de rois
    g.throwDart(const DartHit(25, 2, Ring.innerBull)); // joker : brelan
    g.next();
    expect(g.stateOf(0).score, 0, reason: 'abattage après le dernier joueur');
    g.throwDart(h(2, Ring.triple)); // paire de 2
    g.next();
    expect(g.stateOf(0).score, 30 + 50);
    expect(g.stateOf(1).score, 10);
    // nouvelle donne : mains vidées au tour de chacun
    expect(pokerCards(g, 0), isEmpty);
    expect(pokerDeal(g), (2, 1));
  });

  test('Partie complète rejouée à l\'identique', () {
    final g = PracticeGame(
        const PracticeSettings(PracticeKind.pokerDarts, rounds: 3, seed: 2),
        players(3));
    var k = 0;
    while (!g.finished) {
      for (var d = 0; d < 3 && !g.turnOver; d++) {
        k++;
        g.throwDart(k % 7 == 0
            ? const DartHit(25, 1, Ring.outerBull)
            : h(1 + (k * 5) % 20, kPokerRings[k % 4]));
      }
      g.next();
    }
    final copy = PracticeGame(g.settings, g.players);
    for (final a in g.actionLog) {
      copy.applyLogEntry(a);
    }
    expect([for (var i = 0; i < 3; i++) copy.stateOf(i).score],
        [for (var i = 0; i < 3; i++) g.stateOf(i).score]);
    expect(g.winners, isNotEmpty);
  });
}
