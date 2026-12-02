import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granboard_proto/audio.dart';
import 'package:granboard_proto/game/practice.dart';
import 'package:granboard_proto/game/x01.dart';
import 'package:granboard_proto/granboard.dart';
import 'package:granboard_proto/ui/arcade/arcade_view.dart';
import 'package:granboard_proto/ui/arcade/common.dart';

void main() {
  test('Les bruitages des jeux arcade existent', () {
    final src = File('lib/ui/arcade/common.dart').readAsStringSync() +
        File('lib/ui/grand_prix_view.dart').readAsStringSync();
    final names = {
      for (final m in RegExp(r"arcadeSfx\('(\w+)'").allMatches(src)) m[1]!,
      'punch1', 'punch2', 'punch3',
    };
    expect(names.length, greaterThan(15));
    for (final n in names) {
      expect(File('assets/sounds/arcade/ar_$n.ogg').existsSync(), isTrue,
          reason: n);
    }
  });

  for (final (kind, dart, want) in [
    (PracticeKind.tugOfWar, const DartHit(20, 3, Ring.triple), 'ar_rope'),
    (PracticeKind.connect4, const DartHit(1, 1, Ring.singleOuter), 'ar_chip'),
    (PracticeKind.snakesLadders, const DartHit(5, 1, Ring.singleOuter),
        'ar_chip'),
    (PracticeKind.duckShoot, const DartHit(5, 1, Ring.singleOuter),
        'ar_dk_cork'),
    (PracticeKind.invaders, const DartHit(25, 2, Ring.innerBull),
        'ar_iv_bigboom'),
  ]) {
    testWidgets('Bruitage du ${kind.name}', (tester) async {
      final g = PracticeGame(PracticeSettings(kind), [
        const X01Player(id: 'guest-1', name: 'A'),
        const X01Player(id: 'guest-2', name: 'B')
      ]);
      final audio = AudioService.instance;
      Widget scene() => MaterialApp(
          home: SizedBox(
              width: 600,
              height: 340,
              child: arcadeScene(g, (_) => Colors.red)));
      await tester.pumpWidget(scene());
      audio.playedFiles.clear();
      g.throwDart(dart);
      await tester.pumpWidget(scene());
      await tester.pump(const Duration(milliseconds: 500));
      expect(audio.playedFiles.any((f) => f.contains(want)), isTrue,
          reason: '${audio.playedFiles}');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }

  test('arcadeSfx passe par la file des bruitages', () async {
    final audio = AudioService.instance;
    audio.playedFiles.clear();
    arcadeSfx('crowd');
    expect(audio.playedFiles.last, 'sounds/arcade/ar_crowd.ogg');
  });
}
