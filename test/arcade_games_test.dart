import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/game/bot.dart';
import 'package:granboard_proto/game/practice.dart';
import 'package:granboard_proto/game/x01.dart';
import 'package:granboard_proto/granboard.dart';

const arcade = [
  PracticeKind.tugOfWar,
  PracticeKind.vault,
  PracticeKind.fightClub,
  PracticeKind.connect4,
  PracticeKind.snakesLadders,
  PracticeKind.bowls,
  PracticeKind.conqueror,
  PracticeKind.testMatch,
  PracticeKind.snooker,
  PracticeKind.pool,
  PracticeKind.zombies,
  PracticeKind.wallBreaker,
  PracticeKind.pokerDarts,
  PracticeKind.duckShoot,
  PracticeKind.invaders,
];

List<X01Player> players(int n) => [
      for (var i = 0; i < n; i++)
        X01Player(id: 'guest-${i + 1}', name: 'J${i + 1}'),
    ];

PracticeGame game(PracticeKind k, int n,
        {int seed = 1, int? goal, int? rounds, Set<String> opt = const {}}) =>
    PracticeGame(
        PracticeSettings(k,
            seed: seed, goal: goal, rounds: rounds, options: opt),
        players(n));

DartHit s(int n) => DartHit(n, 1, Ring.singleOuter);
DartHit si(int n) => DartHit(n, 1, Ring.singleInner);
DartHit d(int n) => DartHit(n, 2, Ring.double);
DartHit t(int n) => DartHit(n, 3, Ring.triple);
const bull = DartHit(25, 2, Ring.innerBull);
const b25 = DartHit(25, 1, Ring.outerBull);

void throws(PracticeGame g, List<DartHit?> hits) {
  for (final h in hits) {
    g.throwDart(h);
  }
}

int autoplay(PracticeGame g, {int limit = 6000, int seed = 3}) {
  final rnd = Random(seed);
  var n = 0;
  while (!g.finished && n < limit) {
    n++;
    if (g.turnOver || g.turnHits.length >= 12) {
      g.next();
    } else {
      g.throwDart(Bot.throwAt(Bot.aim(g, rnd), 0.07, rnd));
    }
  }
  return n;
}

void main() {
  test('Chaque jeu se termine avec des bots et se rejoue à l\'identique', () {
    for (final k in arcade) {
      final info = kPracticeInfo[k]!;
      for (final n in {max(1, info.minPlayers), min(4, info.maxPlayers)}) {
        for (final seed in [0, 5, 9]) {
          final g = game(k, n, seed: seed);
          autoplay(g, seed: seed);
          expect(g.finished, isTrue, reason: '${k.name} x$n graine $seed');
          expect(g.winners, isNotEmpty, reason: k.name);
          final copy = PracticeGame.fromJson(g.toJson());
          expect(copy.finished, isTrue, reason: '${k.name} rejoué');
          for (var i = 0; i < n; i++) {
            expect(copy.scoreText(i), g.scoreText(i), reason: k.name);
          }
          expect(copy.winners, g.winners, reason: k.name);
          // annulation : on revient à l'état d'avant
          final before = PracticeGame.fromJson({
            ...g.toJson(),
            'actions': g.actionLog.sublist(0, g.actionLog.length - 1),
          });
          g.undo();
          for (var i = 0; i < n; i++) {
            expect(g.scoreText(i), before.scoreText(i), reason: k.name);
          }
        }
      }
    }
  });

  test('Tir à la corde : chaque camp tire, le premier au but gagne', () {
    final g = game(PracticeKind.tugOfWar, 2, goal: 100);
    throws(g, [t(20), t(20), null]);
    expect(g.scoreText(0), '+100');
    expect(g.finished, isTrue);
    expect(g.winners, [0]);
    final h = game(PracticeKind.tugOfWar, 4, goal: 100);
    throws(h, [t(20), null, null]);
    h.next();
    throws(h, [t(19), s(1), null]);
    expect(h.scoreText(1), '-2');
    expect(h.scoreText(3), '-2', reason: 'même camp');
  });

  test('Coffre-fort : 0 pile = coffre pillé, en dessous = alarme', () {
    final g = game(PracticeKind.vault, 1, seed: 4);
    final code = int.parse(g.targetLabel.split(' ').last);
    // descendre pile : la cible montre une fin en une fléchette
    if (code > 20) {
      final first = code - 20;
      g.throwDart(first <= 20 ? s(first) : t(first ~/ 3));
    }
    final left = int.parse(g.targetLabel.split(' ').last);
    expect(g.targetZones, isNotEmpty);
    g.throwDart(g.targetZones
        .firstWhere((z) => z.score == left, orElse: () => s(left)));
    expect(g.stateOf(0).score, code);
    expect(g.currentTurn.note, contains('PILLÉ'));
    g.next();
    throws(g, [bull, bull]);
    expect(g.currentTurn.note, 'ALARME !');
    expect(g.turnOver, isTrue);
  });

  test('Fight Club : frapper, se soigner, K.O.', () {
    final g = game(PracticeKind.fightClub, 2, goal: 60);
    final nums = fightNumbers(g);
    throws(g, [t(nums[1][0]), t(nums[1][1]), d(nums[0][0])]);
    expect(g.stateOf(1).score, 0);
    expect(g.stateOf(1).out, isTrue);
    expect(g.finished, isTrue);
    expect(g.winners, [0]);
    final h = game(PracticeKind.fightClub, 3, goal: 60);
    throws(h, [bull]);
    expect(h.stateOf(1).score, 50);
    expect(h.stateOf(2).score, 50);
  });

  test('Puissance 4 : colonnes, pile, alignement', () {
    expect(connect4Column(1), 0);
    expect(connect4Column(15), 0);
    expect(connect4Column(20), 5);
    expect(connect4Column(25), 6);
    final g = game(PracticeKind.connect4, 2);
    throws(g, [s(1), s(2), s(3)]);
    g.next();
    throws(g, [s(8), s(9), s(10)]);
    g.next();
    var (cells, line) = connect4State(g);
    expect(cells[35], 0, reason: 'colonne 1, en bas');
    expect(cells[28], 1, reason: 'posé au-dessus');
    g.throwDart(s(4));
    (cells, line) = connect4State(g);
    expect(line, isNotNull);
    expect(g.finished, isTrue);
    expect(g.winners, [0]);
  });

  test('Serpents et échelles : anneaux, échelle, serpent, rebond', () {
    expect(snakesMoves(bull), 6);
    expect(snakesMoves(b25), 5);
    expect(snakesMoves(s(20)), 4);
    expect(snakesMoves(t(20)), 3);
    expect(snakesMoves(si(20)), 2);
    expect(snakesMoves(d(20)), 1);
    final g = game(PracticeKind.snakesLadders, 2);
    g.throwDart(s(1)); // 0 → 4 : échelle → 25
    expect(g.stateOf(0).score, 25);
    expect(g.currentTurn.note, contains('ÉCHELLE'));
    g.throwDart(si(1)); // 27 : serpent → 5
    expect(g.stateOf(0).score, 5);
  });

  test('Boules : la meilleure boule gagne la mène', () {
    final g = game(PracticeKind.bowls, 2, goal: 3);
    for (final (a, b) in [(bull, si(3)), (t(20), s(1)), (d(5), si(7))]) {
      g.throwDart(a);
      expect(g.turnOver, isTrue, reason: '1 fléchette par tour');
      g.next();
      g.throwDart(b);
      g.next();
    }
    // J1 : bull (0), triple (3), double (5) ; J2 : simples intérieurs (2)
    // → J1 gagne la mène, 1 boule plus près que 2 : +1
    expect(g.stateOf(0).score, 1);
    expect(g.stateOf(1).score, 0);
  });

  test('Conquérant : portée, prise, boucliers, vol', () {
    final g = game(PracticeKind.conqueror, 2, seed: 3);
    final (own, sh, reach) = conquerorState(g);
    final base0 = own.entries.firstWhere((e) => e.value == 0).key;
    final i = kArcadeBoardOrder.indexOf(base0);
    final next = kArcadeBoardOrder[(i + 1) % 20];
    expect(reach, contains(next));
    expect(reach, contains(25));
    g.throwDart(t(next)); // prise + 2 boucliers
    final (own2, sh2, _) = conquerorState(g);
    expect(own2[next], 0);
    expect(sh2[next], 2);
    final far = kArcadeBoardOrder[(i + 10) % 20];
    g.throwDart(s(far));
    expect(g.currentTurn.note, contains('HORS DE PORTÉE'));
    expect(g.stateOf(0).hits, 2);
  });

  test('Test Match : courses au-dessus de 40, guichets, 2 manches', () {
    final g = game(PracticeKind.testMatch, 2, goal: 3);
    throws(g, [t(20), t(19), s(1)]); // 118 → 78 courses
    g.next();
    expect(g.stateOf(0).score, 78);
    throws(g, [bull, b25, null]); // 3 guichets
    g.next();
    expect(testMatchState(g).$1, 2, reason: '2e manche');
    expect(testMatchState(g).$2, 1, reason: 'J2 au bâton');
    throws(g, [null, null, null]); // J1 lance, rien
    g.next();
    throws(g, [t(20), t(20), t(20)]); // 180 → 140 > 78
    g.next();
    expect(g.finished, isTrue);
    expect(g.winners, [1]);
  });

  test('Snooker : rouge, couleur, faute', () {
    final g = game(PracticeKind.snooker, 2);
    throws(g, [s(3), s(20), s(7)]);
    expect(g.stateOf(0).score, 1 + 6 + 1);
    g.next();
    g.throwDart(s(18)); // pas une rouge : faute
    expect(g.stateOf(0).score, 12);
    expect(g.turnOver, isTrue);
    expect(snookerState(g).$1.length, 13);
  });

  test('8 Ball Pool : la série continue, un raté l\'arrête, la 8 gagne', () {
    final g = game(PracticeKind.pool, 2);
    final mine = poolBalls(g)[0].map((b) => b.$1).toList();
    throws(g, [for (final n in mine) s(n)]);
    expect(g.turnOver, isFalse, reason: '7 billes de suite');
    g.throwDart(bull);
    expect(g.finished, isTrue);
    expect(g.winners, [0]);
    final h = game(PracticeKind.pool, 2);
    final his = poolBalls(h)[1].first.$1;
    h.throwDart(s(his));
    expect(h.turnOver, isTrue, reason: 'bille adverse');
  });

  test('Zombies : abattre, avancer, morsures', () {
    final g = game(PracticeKind.zombies, 1, goal: 20);
    var (z, hp) = zombiesState(g);
    expect(z, isNotEmpty);
    final first = z.first;
    final hit = first.n == 25
        ? (first.m == 2 ? bull : b25)
        : DartHit(
            first.n,
            first.m,
            first.m == 3
                ? Ring.triple
                : first.m == 2
                    ? Ring.double
                    : Ring.singleOuter);
    g.throwDart(hit);
    expect(g.stateOf(0).hits, 1);
    // laisser venir : 5 manches sans tirer, la base est mordue
    for (var i = 0; i < 6; i++) {
      g.next();
    }
    (z, hp) = zombiesState(g);
    expect(hp, lessThan(5));
  });

  test('Casse-mur : viser = toucher au même endroit, trous, fer, TNT', () {
    // le bull tape au milieu, le 20 en haut, le 3 en bas, le 6 à droite
    expect(wallCellOf(bull), 3 * kWallCols + 4);
    expect(wallCellOf(d(20)) ~/ kWallCols, 0);
    expect(wallCellOf(d(3)) ~/ kWallCols, kWallRows - 1);
    expect(wallCellOf(d(6)) % kWallCols, kWallCols - 1);
    expect(wallCellOf(d(11)) % kWallCols, 0);
    expect(wallShape(bull, wallCellOf(bull), 0).length, 13);
    expect(wallShape(t(20), wallCellOf(si(20)), 0).length, 9);
    expect(wallShape(d(20), 3 * kWallCols + 4, 0).length, 5);
    expect(wallShape(s(20), 3 * kWallCols + 4, 0).length, 2);

    final g = game(PracticeKind.wallBreaker, 2, rounds: 3);
    expect(wallState(g).length, kWallCols * kWallRows);
    expect(wallState(g).every((c) => c == kWallBrick), isTrue,
        reason: 'manche 1 : que des briques');
    g.throwDart(bull);
    expect(g.stateOf(0).score, 130);
    expect(g.stateOf(0).hits, 13);
    g.throwDart(bull); // même trou : plus rien à casser
    expect(g.stateOf(0).score, 130);
    g.throwDart(null);
    g.next();
    expect(wallState(g).where((c) => c == kWallGone), isEmpty,
        reason: 'mur neuf pour le joueur suivant');

    // fer : 2 coups en simple, 1 en double ; TNT fait sauter autour
    final h = game(PracticeKind.wallBreaker, 1, rounds: 8, seed: 3);
    while (h.round < 6) {
      h.next();
    }
    final w = wallState(h);
    expect(w.contains(kWallIron) || w.contains(kWallBomb), isTrue);
    final bomb = w.indexOf(kWallBomb);
    if (bomb >= 0) {
      // un 25 sur le milieu ne touche pas forcément la bombe : on la fait
      // sauter directement par la règle
      final before = wallState(h).where((c) => c != kWallGone).length;
      final hits = [
        for (final n in kArcadeBoardOrder)
          for (final r in [Ring.double, Ring.singleOuter, Ring.triple])
            DartHit(
                n,
                r == Ring.double
                    ? 2
                    : r == Ring.triple
                        ? 3
                        : 1,
                r)
      ].where((x) => wallShape(x, wallCellOf(x), 0).contains(bomb));
      if (hits.isNotEmpty) {
        h.throwDart(hits.first);
        final after = wallState(h).where((c) => c != kWallGone).length;
        expect(before - after, greaterThan(1));
        expect(h.currentTurn.note, startsWith('BOUM'));
      }
    }
  });

  test('Tir aux canards : rangées, anneaux, défilement, or, carton plein', () {
    final g = game(PracticeKind.duckShoot, 2, rounds: 5, seed: 4);
    var ducks = duckState(g);
    expect(ducks, isNotEmpty);
    for (var row = 0; row < 3; row++) {
      final ns = [
        for (final d in ducks)
          if (d.row == row) d.n
      ];
      expect(ns.toSet().length, ns.length, reason: 'numéros uniques');
    }
    // un canard de devant au simple
    final front = ducks.firstWhere((d) => d.row == 2);
    final before = {for (final d in ducks) d.id: d.x};
    g.throwDart(si(front.n));
    expect(g.stateOf(0).score, front.gold ? 20 : 10);
    expect(g.stateOf(0).hits, 1);
    ducks = duckState(g);
    expect(ducks.any((d) => d.id == front.id), isFalse);
    for (final d in ducks) {
      if (before.containsKey(d.id)) {
        expect(d.x, before[d.id]! + kDuckDir[d.row], reason: 'une place');
      }
    }
    // mauvais anneau : rien
    final back = ducks.where((d) => d.row == 0).toList();
    if (back.isNotEmpty) {
      final s0 = g.stateOf(0).score;
      final n = back.first.n;
      final front2 = duckState(g).any((d) => d.row == 2 && d.n == n);
      g.throwDart(s(n));
      if (!front2) expect(g.stateOf(0).score, s0);
    }
    g.next();
    // bull sans canard d'or : 25
    final h = game(PracticeKind.duckShoot, 1, seed: 9);
    if (!duckState(h).any((d) => d.gold)) {
      h.throwDart(bull);
      expect(h.stateOf(0).score, 25);
    }
    // carton plein : 3 canards touchés dans le tour
    final c = game(PracticeKind.duckShoot, 1, seed: 2);
    for (var i = 0; i < 3; i++) {
      final x = duckState(c).first;
      c.throwDart(switch (x.row) { 0 => t(x.n), 1 => d(x.n), _ => s(x.n) });
    }
    expect(c.stateOf(0).hits, 3);
    expect(c.currentTurn.note, startsWith('CARTON PLEIN'));
    // rejeu identique
    final r = PracticeGame.fromJson(c.toJson());
    expect([for (final d in duckState(r)) '${d.id}:${d.n}:${d.x}'],
        [for (final d in duckState(c)) '${d.id}:${d.n}:${d.x}']);
    expect(r.stateOf(0).score, c.stateOf(0).score);
  });

  test('Envahisseurs : colonnes, laser, soucoupe, descente, boucliers', () {
    final g = game(PracticeKind.invaders, 1, goal: 3, seed: 5);
    var st = invadersState(g);
    expect(st.army.length, 4 * kInvCols);
    expect(st.cols.toSet().length, kInvCols);
    // simple : le plus bas de la colonne (robot, 10)
    g.throwDart(s(st.cols[0]));
    expect(g.stateOf(0).score, 10);
    expect(invadersState(g).army.where((v) => v.c == 0).length, 3);
    // double : les 2 plus bas
    g.throwDart(d(st.cols[1]));
    expect(invadersState(g).army.where((v) => v.c == 1).length, 2);
    expect(g.stateOf(0).score, 30);
    // triple : toute la colonne (30 + 20 + 10 + 10)
    g.throwDart(t(st.cols[2]));
    expect(invadersState(g).army.where((v) => v.c == 2), isEmpty);
    expect(g.stateOf(0).score, 100);
    g.next();
    st = invadersState(g);
    expect(st.army.map((v) => v.k).reduce(max), 4, reason: 'un cran plus bas');
    // numéro sans colonne : rien
    final none = [for (var n = 1; n <= 20; n++) n]
        .firstWhere((n) => !st.cols.contains(n));
    g.throwDart(t(none));
    expect(g.stateOf(0).score, 100);
    g.next(); // 2e tour fini : la soucoupe arrive
    expect(invadersState(g).ufo, isTrue);
    g.throwDart(b25);
    expect(g.stateOf(0).score, 200);
    expect(invadersState(g).ufo, isFalse);
    // bombe : le plus bas et ses voisins
    final low = invadersState(g).army.where((v) => v.k == 5).length;
    g.throwDart(bull);
    expect(invadersState(g).army.where((v) => v.k == 5).length, lessThan(low));
    // ils finissent par toucher le sol
    var turns = 0;
    while (invadersState(g).shields == kInvShields && turns++ < 20) {
      g.next();
    }
    expect(invadersState(g).shields, kInvShields - 1);
    expect(invadersState(g).army.every((v) => v.k < kInvGround), isTrue);
    // sans bouclier : perdu
    while (!g.finished && turns++ < 60) {
      g.next();
    }
    expect(g.finished, isTrue);
    expect(invadersState(g).won, isFalse);
    // rejeu identique
    final r = PracticeGame.fromJson(g.toJson());
    expect(invadersState(r).shields, invadersState(g).shields);
    expect(r.stateOf(0).score, g.stateOf(0).score);

    // victoire : tout abattre au laser
    final w = game(PracticeKind.invaders, 2, goal: 2, seed: 1);
    var n = 0;
    while (!w.finished && n++ < 400) {
      final s2 = invadersState(w);
      final c = s2.army.isEmpty ? 0 : s2.army.first.c;
      if (w.turnOver) {
        w.next();
      } else {
        w.throwDart(t(s2.cols[c]));
      }
    }
    expect(invadersState(w).won, isTrue);
    expect(w.finished, isTrue);
  });
}
