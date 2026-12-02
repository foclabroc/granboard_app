// Nine Lives (Party) et Tour d'horloge (entraînement), v0.6.46.

import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/game/practice.dart';
import 'package:granboard_proto/game/x01.dart';
import 'package:granboard_proto/granboard.dart';

List<X01Player> players(int n) => [
      for (var i = 0; i < n; i++)
        X01Player(id: 'guest-${i + 1}', name: 'J${i + 1}'),
    ];

PracticeGame game(PracticeKind k, int n,
        {int? goal, Set<String> opt = const {}}) =>
    PracticeGame(PracticeSettings(k, goal: goal, options: opt), players(n));

DartHit s(int n) => DartHit(n, 1, Ring.singleOuter);
DartHit d(int n) => DartHit(n, 2, Ring.double);
DartHit t(int n) => DartHit(n, 3, Ring.triple);

/// Une volée complète puis « suivant ».
void visit(PracticeGame g, List<DartHit?> hits) {
  for (final h in hits) {
    g.throwDart(h);
  }
  g.next();
}

void main() {
  group('Nine Lives', () {
    test('avance dans l\'ordre, plusieurs numéros par volée', () {
      final g = game(PracticeKind.nineLives, 2);
      expect(g.targetLabel, '1');
      visit(g, [s(1), t(2), s(5)]); // 1 et 2 passés, 5 hors ordre
      expect(g.stateOf(0).step, 2);
      expect(g.scoreText(0), '2/20');
      expect(g.stateOf(0).lives, 3);
      expect(g.painted.length, 0, reason: 'joueur 2 n\'a rien');
      visit(g, [null, null, null]);
      expect(g.painted.length, 2, reason: 'numéros 1 et 2 du joueur 1');
    });

    test('volée sans avancer = une vie, 0 = éliminé, dernier en vie gagne',
        () {
      final g = game(PracticeKind.nineLives, 2);
      for (var k = 0; k < 3; k++) {
        visit(g, [s(20), s(20), s(20)]); // J1 rate le 1
        if (!g.finished) visit(g, [s(1), null, null]); // J2 avance
      }
      expect(g.stateOf(0).out, isTrue);
      expect(g.finished, isTrue);
      expect(g.winners, [1]);
    });

    test('le bull ne compte pas, le 20 fait gagner', () {
      final g = game(PracticeKind.nineLives, 1, goal: 9);
      expect(g.stateOf(0).lives, 9);
      g.throwDart(const DartHit(25, 2, Ring.innerBull));
      expect(g.stateOf(0).step, 0);
      g.next();
      for (var n = 1; n <= 20; n++) {
        g.throwDart(s(n));
        if (g.turnOver && !g.finished) g.next();
      }
      expect(g.finished, isTrue);
      expect(g.winners, [0]);
      expect(g.stateOf(0).lives, 8);
    });

    test('se rejoue à l\'identique', () {
      final g = game(PracticeKind.nineLives, 3);
      visit(g, [s(1), s(2), null]);
      visit(g, [null, null, null]);
      visit(g, [s(1), d(2), t(3)]);
      final copy = PracticeGame.fromJson(g.toJson());
      for (var i = 0; i < 3; i++) {
        expect(copy.scoreText(i), g.scoreText(i));
        expect(copy.stateOf(i).lives, g.stateOf(i).lives);
      }
    });
  });

  group('Tour d\'horloge', () {
    test('ordre de l\'horloge, retour à midi, score en fléchettes', () {
      final g = game(PracticeKind.clockTour, 1);
      expect(kClockOrder.length, kClockSteps);
      expect(kClockOrder.first, 20);
      expect(kClockOrder.last, 20);
      expect(kClockOrder[1], 1);
      expect(kClockOrder[19], 5);
      expect(g.targetLabel, '20');
      g.throwDart(s(1)); // pas encore : il faut le 20 d'abord
      expect(clockStep(g, 0), 0);
      for (final n in kClockOrder) {
        if (g.turnOver) g.next();
        g.throwDart(s(n));
        if (clockStep(g, 0) == kClockSteps - 1) {
          expect(g.targetLabel, contains('RETOUR À MIDI'));
        }
      }
      expect(g.finished, isTrue);
      final darts = g.stateOf(0).darts;
      expect(darts, 22);
      expect(g.scoreText(0), '22 fl.');
      expect(practiceScoreText('clockTour', 1000 - darts), '22 fléchettes');
      expect(practiceScoreText('clockTour', 7), '7/21');
      expect(g.stateOf(0).lives, 3, reason: 'pas de vies');
    });

    test('évènements pour la scène', () {
      final g = game(PracticeKind.clockTour, 1);
      g.throwDart(s(20));
      expect((g.shared['ev'] as Map)['type'], 'tick');
      expect((g.shared['ev'] as Map)['num'], 20);
      g.throwDart(s(7));
      expect((g.shared['ev'] as Map)['type'], 'miss');
    });

    test('doubles seulement', () {
      final g = game(PracticeKind.clockTour, 1, opt: {'double'});
      expect(g.targetLabel, 'D20');
      g.throwDart(s(20));
      expect(clockStep(g, 0), 0);
      g.throwDart(d(20));
      expect(clockStep(g, 0), 1);
      expect(g.targetLabel, 'D1');
    });

    test('le premier revenu à midi gagne', () {
      final g = game(PracticeKind.clockTour, 2);
      visit(g, [s(20), s(1), s(18)]);
      visit(g, [s(20), null, null]);
      expect(g.stateOf(0).step, 3);
      expect(g.stateOf(1).step, 1);
      final copy = PracticeGame.fromJson(g.toJson());
      expect(copy.stateOf(0).step, 3);
    });
  });
}
