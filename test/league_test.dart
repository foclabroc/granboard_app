// Championnat à la maison : tout le monde rencontre tout le monde (v0.6.48).

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/game/x01.dart';
import 'package:granboard_proto/tournament.dart';

final game = X01Game(const X01Settings(startScore: 301), const [
  X01Player(id: '1', name: 'A'),
  X01Player(id: '0', name: 'B', team: 1),
]).toJson();

LocalTournament league(int n, {int finals = 0}) => LocalTournament.create(
    name: 'Championnat',
    label: '301',
    game: game,
    league: true,
    finals: finals,
    random: math.Random(3),
    players: [
      for (var i = 1; i <= n; i++) X01Player(id: 'guest-$i', name: 'J$i')
    ]);

/// Joue tout le championnat : le plus petit numéro de tirage gagne.
void playLeague(LocalTournament t) {
  while (true) {
    final m = t.view().nextMatch;
    if (m == null || !m.isLeague) return;
    t.advance(m.round, m.slot, math.min(m.a!, m.b!));
  }
}

void main() {
  for (final n in [3, 4, 5, 6, 8]) {
    test('Calendrier à $n joueurs : chaque paire une fois, une fois par journée',
        () {
      final t = league(n);
      expect(t.league.length, n * (n - 1) ~/ 2);
      final pairs = <String>{};
      for (final m in t.league) {
        final a = m['a'] as int, b = m['b'] as int;
        expect(a, isNot(b));
        expect(pairs.add('${math.min(a, b)}-${math.max(a, b)}'), isTrue);
      }
      for (var d = 1; d <= t.leagueDays; d++) {
        final ids = [
          for (final m in t.league.where((m) => m['d'] == d)) ...[
            m['a'],
            m['b']
          ]
        ];
        expect(ids.toSet().length, ids.length, reason: 'journée $d');
      }
      expect(t.leagueDays, n.isEven ? n - 1 : n);
    });
  }

  test('Classement : 2 points par victoire, vainqueur = 1er à la fin', () {
    final t = league(4);
    final v = t.view();
    expect(v.inLeague, isTrue);
    expect(v.roundName(v.nextMatch!.round), 'JOURNÉE 1');
    playLeague(t);
    final s = t.standings();
    expect([for (final r in s) r.no], [1, 2, 3, 4]);
    expect([for (final r in s) r.points], [6, 4, 2, 0]);
    expect(s.first.played, 3);
    expect(t.winner, 1);
    expect(t.view().done, isTrue);
  });

  test('Legs du Medley : départage à la différence de legs', () {
    final t = league(3);
    // 3 joueurs, chacun 1 victoire : départage aux legs
    for (final m in [...t.league]) {
      final a = m['a'] as int, b = m['b'] as int;
      // cycle : 1 bat 2, 2 bat 3, 3 bat 1 ; 1 gagne 3-0, les autres 3-2
      final w = {
        '1-2': 1, '2-1': 1, '2-3': 2, '3-2': 2, '1-3': 3, '3-1': 3
      }['$a-$b']!;
      final big = w == 1;
      final legs = w == a ? (3, big ? 0 : 2) : (big ? 0 : 2, 3);
      t.advance(LocalTournament.kLeagueRound + (m['d'] as int),
          m['s'] as int, w,
          legs: legs);
    }
    final s = t.standings();
    expect([for (final r in s) r.points], [2, 2, 2]);
    expect(s.first.no, 1, reason: '+3 −… : meilleure différence de legs');
    expect(t.winner, 1);
  });

  test('Phase finale : demi-finales 1-4 et 2-3 puis finale', () {
    final t = league(5, finals: 4);
    expect(t.finals, 4);
    playLeague(t);
    expect(t.winner, isNull);
    expect(t.finalsStarted, isTrue);
    final v = t.view();
    expect(v.inLeague, isFalse);
    expect(v.rounds, 2);
    final semis = v.round(1);
    expect([semis[0].a, semis[0].b], [1, 4]);
    expect([semis[1].a, semis[1].b], [2, 3]);
    expect(v.roundName(1), 'DEMI-FINALES');
    t.advance(1, 0, 4);
    t.advance(1, 1, 2);
    t.advance(2, 0, 4);
    expect(t.winner, 4, reason: 'la phase finale décide');
  });

  test('Finale des 2 premiers ; trop peu de joueurs = classement seul', () {
    final t = league(3, finals: 2);
    playLeague(t);
    expect(t.view().round(1).single.a, 1);
    expect(t.view().round(1).single.b, 2);
    expect(league(3, finals: 4).finals, 2);
    expect(league(2, finals: 2).finals, 0);
  });

  test('Sauvegarde et relecture, forfait', () {
    final t = league(4, finals: 2);
    final m = t.view().nextMatch!;
    t.advance(m.round, m.slot, m.b!, forfeit: true);
    final back = LocalTournament.fromJson(t.toJson());
    expect(back.isLeague, isTrue);
    expect(back.finals, 2);
    expect(back.league.where((m) => m['winner'] != null).length, 1);
    expect(back.standings().first.no, m.b);
    expect(back.view().toJson()['league'], isTrue);
    final tv = Tournament.fromJson(back.view().toJson());
    expect(tv.standings.length, 4);
    // tournoi à élimination directe inchangé
    final ko = LocalTournament.fromJson(LocalTournament.create(
        name: 'K', label: '301', game: game, players: [
      for (var i = 1; i <= 4; i++) X01Player(id: 'guest-$i', name: 'J$i')
    ]).toJson());
    expect(ko.isLeague, isFalse);
    expect(ko.view().rounds, 2);
  });
}
