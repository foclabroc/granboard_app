/// Fléchettes d'une partie gardées au serveur (« Ma page », v0.6.38) :
/// segments touchés, détail tour par tour, stats avancées.
///
/// Format `throws` : manches séparées par « , », fléchettes par « . » ;
/// o20 / i20 = simple extérieur / intérieur, d20, t20, b = 25, B = 50,
/// m = ratée. 01 : « <reste avant>:<fléchettes> », « ! » = bust, « * » = fini.
library;

import '../granboard.dart';
import 'cricket.dart';
import 'darts_game.dart';
import 'practice.dart';
import 'x01.dart';

String dartToken(DartHit? h) {
  if (h == null) return 'm';
  return switch (h.ring) {
    Ring.innerBull => 'B',
    Ring.outerBull => 'b',
    Ring.double => 'd${h.number}',
    Ring.triple => 't${h.number}',
    Ring.singleOuter => 'o${h.number}',
    Ring.singleInner => 'i${h.number}',
  };
}

/// null = ratée (ou jeton inconnu).
DartHit? parseDartToken(String t) {
  if (t == 'B') return const DartHit(25, 2, Ring.innerBull);
  if (t == 'b') return const DartHit(25, 1, Ring.outerBull);
  if (t.length < 2) return null;
  final n = int.tryParse(t.substring(1));
  if (n == null || n < 1 || n > 20) return null;
  return switch (t[0]) {
    'o' => DartHit(n, 1, Ring.singleOuter),
    'i' => DartHit(n, 1, Ring.singleInner),
    'd' => DartHit(n, 2, Ring.double),
    't' => DartHit(n, 3, Ring.triple),
    _ => null,
  };
}

/// Libellé court d'une zone (« T20 », « 20 ext. », « BULL »…).
String zoneLabel(String t) {
  if (t == 'm') return 'RATÉ';
  if (t == 'B') return 'BULL';
  if (t == 'b') return '25';
  final n = t.substring(1);
  return switch (t[0]) {
    'd' => 'D$n',
    't' => 'T$n',
    'o' => '$n ext.',
    'i' => '$n int.',
    _ => t,
  };
}

/// Une manche relue.
class ThrowTurn {
  final List<DartHit?> darts;

  /// 01 : reste avant la manche.
  final int? before;
  final bool bust;
  final bool finish;
  const ThrowTurn(this.darts,
      {this.before, this.bust = false, this.finish = false});

  int get total => bust ? 0 : darts.fold(0, (s, d) => s + (d?.score ?? 0));
}

List<ThrowTurn> parseThrows(String? s) {
  if (s == null || s.isEmpty) return const [];
  final out = <ThrowTurn>[];
  for (var part in s.split(',')) {
    if (part.isEmpty) continue;
    int? before;
    final c = part.indexOf(':');
    if (c > 0) {
      before = int.tryParse(part.substring(0, c));
      part = part.substring(c + 1);
    }
    var bust = false, finish = false;
    while (part.endsWith('!') || part.endsWith('*')) {
      if (part.endsWith('!')) bust = true;
      if (part.endsWith('*')) finish = true;
      part = part.substring(0, part.length - 1);
    }
    out.add(ThrowTurn([
      for (final t in part.split('.'))
        if (t.isNotEmpty) parseDartToken(t)
    ], before: before, bust: bust, finish: finish));
  }
  return out;
}

/// Fléchettes du joueur [p] dans la partie (null si aucune).
String? encodeThrows(DartsGame g, int p) {
  final parts = <String>[];
  switch (g) {
    case X01Game x:
      for (final t in x.turns) {
        if (t.player != p || t.darts.isEmpty) continue;
        parts.add('${t.scoreBefore}:'
            '${t.darts.map((d) => dartToken(d.hit)).join('.')}'
            '${t.isBust ? '!' : ''}${t.checkout ? '*' : ''}');
      }
    case CricketGame c:
      for (final t in c.turns) {
        if (t.player != p || t.darts.isEmpty) continue;
        parts.add(t.darts.map((d) => dartToken(d.hit)).join('.'));
      }
    case PracticeGame pr:
      for (final t in pr.turns) {
        if (t.player != p || t.darts.isEmpty) continue;
        parts.add(t.darts.map((d) => dartToken(d.hit)).join('.'));
      }
    default:
      return null;
  }
  return parts.isEmpty ? null : parts.join(',');
}

/// Stats avancées d'un joueur de 01 :
/// f9p / f9d = points et fléchettes des 3 premières manches,
/// dd = fléchettes lancées avec une fin possible sur un double (Double Out),
/// dh = fins réussies (Double Out), co = fins réussies (toutes),
/// t100 / t140 / t180 = manches à 100-139 / 140-179 / 180,
/// t60 = manches à 60-99, bust, turns = manches.
Map<String, num> advX01(X01Game g, int p) {
  final a = <String, num>{
    'f9p': 0, 'f9d': 0, 'dd': 0, 'dh': 0, 'co': 0, //
    't60': 0, 't100': 0, 't140': 0, 't180': 0, 'bust': 0, 'turns': 0,
  };
  final dbl = g.settings.outRule == OutRule.double;
  var n = 0;
  for (final t in g.turns) {
    if (t.player != p || t.darts.isEmpty) continue;
    n++;
    a['turns'] = a['turns']! + 1;
    if (n <= 3) {
      a['f9p'] = a['f9p']! + t.total;
      a['f9d'] = a['f9d']! + t.darts.length;
    }
    if (t.isBust) a['bust'] = a['bust']! + 1;
    final tot = t.total;
    final key = tot == 180
        ? 't180'
        : tot >= 140
            ? 't140'
            : tot >= 100
                ? 't100'
                : tot >= 60
                    ? 't60'
                    : null;
    if (key != null) a[key] = a[key]! + 1;
    if (t.checkout) {
      a['co'] = a['co']! + 1;
      if (dbl) a['dh'] = a['dh']! + 1;
    }
    if (dbl && t.openedBefore) {
      var rem = t.scoreBefore;
      for (final d in t.darts) {
        if (rem == 50 || (rem <= 40 && rem >= 2 && rem.isEven)) {
          a['dd'] = a['dd']! + 1;
        }
        rem -= d.points;
        if (rem <= 1) break;
      }
    }
  }
  return a;
}

/// Cricket : m0…m9 = nombre de manches à 0…9 marques.
Map<String, num> advCricket(CricketGame g, int p) {
  final a = <String, num>{for (var i = 0; i <= 9; i++) 'm$i': 0};
  for (final t in g.turns) {
    if (t.player != p || t.darts.isEmpty) continue;
    final m = t.marks.clamp(0, 9);
    a['m$m'] = a['m$m']! + 1;
  }
  return a;
}
