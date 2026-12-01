import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/game/cricket.dart';
import 'package:granboard_proto/game/practice.dart';
import 'package:granboard_proto/game/x01.dart';
import 'package:granboard_proto/granboard.dart';

DartHit t(int n) => DartHit(n, 3, Ring.triple);
DartHit d(int n) => DartHit(n, 2, Ring.double);
DartHit si(int n) => DartHit(n, 1, Ring.singleInner);
DartHit so(int n) => DartHit(n, 1, Ring.singleOuter);
const bull = DartHit(25, 2, Ring.innerBull);
const outer = DartHit(25, 1, Ring.outerBull);
const one = [X01Player(id: 'a', name: 'A')];
const two = [X01Player(id: 'a', name: 'A'), X01Player(id: 'b', name: 'B')];

void main() {
  group('Cricket Shanghai', () {
    CricketGame game([List<X01Player> p = two]) =>
        CricketGame(const CricketSettings(variant: CricketVariant.shanghai), p);

    test('un triple ne ferme pas : il faut S, D et T', () {
      final g = game();
      g.throwDart(t(20));
      expect(g.marksOf(0, 0), 1);
      expect(g.ringsOf(0, 0), 4);
      g.throwDart(t(20)); // anneau déjà touché : rien
      expect(g.marksOf(0, 0), 1);
      expect(g.scoreOf(0), 0);
      g.throwDart(d(20));
      expect(g.marksOf(0, 0), 2);
      g.next();
      g.next();
      g.throwDart(so(20));
      expect(g.closedBy(0, 0), isTrue);
      expect(g.scoreOf(0), 0); // la fléchette qui ferme ne marque pas
      g.throwDart(t(20)); // fermé : points comme au Cricket
      expect(g.scoreOf(0), 60);
    });

    test('bull = 25 + 50, et partie gagnée en fermant tout', () {
      final g = game(one);
      for (final n in [20, 19, 18, 17, 16, 15]) {
        g.throwDart(si(n));
        g.throwDart(d(n));
        g.throwDart(t(n));
        g.next();
      }
      expect(g.finished, isFalse);
      g.throwDart(bull);
      expect(g.closedBy(0, 6), isFalse);
      g.throwDart(outer);
      expect(g.finished, isTrue);
      expect(g.winners, [0]);
    });

    test('rejeu identique (TV / annulation)', () {
      final g = game();
      for (final h in [t(20), d(19), so(20), null]) {
        g.throwDart(h);
      }
      final copy = CricketGame.fromJson(g.toJson());
      expect(copy.ringsOf(0, 0), g.ringsOf(0, 0));
      g.undo();
      expect(g.ringsOf(0, 0), 4);
    });
  });

  group('Cross', () {
    PracticeGame game({int way = 0, List<X01Player> p = two}) =>
        PracticeGame(PracticeSettings(PracticeKind.cross, goal: way), p);

    test('traversée horizontale 11 → 6', () {
      final path = crossPath(const PracticeSettings(PracticeKind.cross));
      expect(path.map(crossLabel).join(' '),
          'D11 GRAND 11 T11 PETIT 11 25 BULL 25 PETIT 6 T6 GRAND 6 D6');
      final v = crossPath(const PracticeSettings(PracticeKind.cross, goal: 1));
      expect(v.first.number, 20);
      expect(v.last.number, 3);
    });

    test('seule la case suivante compte, le premier arrivé gagne', () {
      final g = game();
      g.throwDart(so(11)); // pas encore : il faut D11 d'abord
      expect(g.stateOf(0).step, 0);
      final path = crossPath(g.settings);
      var i = 0;
      while (!g.finished) {
        if (g.current == 0) {
          g.throwDart(path[i++]);
          if (g.turnOver && !g.finished) g.next();
        } else {
          g.next();
        }
      }
      expect(g.winners, [0]);
      expect(g.stateOf(0).score, 1000 - g.stateOf(0).darts);
      expect(practiceScoreText('cross', g.stateOf(0).score),
          '${g.stateOf(0).darts} fléchettes');
    });

    test('au hasard : un diamètre de la cible, même tirage partout', () {
      const s = PracticeSettings(PracticeKind.cross, goal: 2, seed: 123);
      final (a, b) = crossEnds(s);
      expect(a, isNot(b));
      expect(crossEnds(PracticeSettings.fromJson(s.toJson())), (a, b));
    });
  });
}
