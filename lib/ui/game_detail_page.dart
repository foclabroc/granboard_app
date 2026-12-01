import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../game/practice.dart';
import '../game/throws.dart';
import '../granboard.dart';
import '../server.dart';
import 'heat_board.dart';
import 'stats_page.dart' show colorOfIndex;
import 'theme.dart';
import 'widgets.dart';

/// Détail d'une partie (Ma page › Parties) : chaque joueur, ses stats et
/// ses manches fléchette par fléchette, avec la carte de ses zones.
class GameDetailPage extends StatefulWidget {
  final int gid;

  /// Joueur montré d'abord.
  final String? focus;
  const GameDetailPage({super.key, required this.gid, this.focus});

  @override
  State<GameDetailPage> createState() => _GameDetailPageState();
}

class _GameDetailPageState extends State<GameDetailPage> {
  Map<String, dynamic>? _g;
  String? _error;
  int _sel = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final g = await GbServer.gameDetail(widget.gid);
      if (!mounted) return;
      final ps = _players(g);
      final i = ps.indexWhere((p) => '${p['id']}' == widget.focus);
      setState(() {
        _g = g;
        _sel = i < 0 ? 0 : i;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Erreur : $e');
    }
  }

  static List<Map<String, dynamic>> _players(Map<String, dynamic>? g) => [
        for (final p in (g?['players'] as List? ?? const []))
          (p as Map).cast<String, dynamic>()
      ];

  String get _kind => '${_g?['kind']}';

  String get _title {
    final g = _g;
    if (g == null) return 'PARTIE';
    if (_kind == 'practice') {
      final k = PracticeKind.values.where((k) => k.name == g['variant']);
      if (k.isNotEmpty) return kPracticeInfo[k.first]!.name.toUpperCase();
    }
    return '${g['mode']}'.toUpperCase();
  }

  static String _date(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final g = _g;
    final ps = _players(g);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        title: Row(children: [
          Flexible(
            child: Text(_title,
                overflow: TextOverflow.ellipsis, style: Tv.title(24)),
          ),
          if (g != null) ...[
            const SizedBox(width: 10),
            Text(
                '${_date('${g['date']}')}${g['online'] == true ? ' · EN LIGNE' : ''}',
                style: Tv.label(12, color: Tv.text)),
          ],
        ]),
        actions: const [HomeButton(), SizedBox(width: 6)],
      ),
      body: g == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!, style: Tv.title(16, color: Tv.red)))
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 190,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(10, 4, 0, 10),
                    children: [
                      for (var i = 0; i < ps.length; i++) _playerCard(ps[i], i),
                      if ((g['n'] as num? ?? 1) > ps.length)
                        Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text(
                              '+ ${(g['n'] as num).toInt() - ps.length} invité(s) ou joueur(s) virtuel(s), pas enregistrés',
                              style: Tv.label(10)),
                        ),
                    ],
                  ),
                ),
                Expanded(
                    child: ps.isEmpty
                        ? const SizedBox()
                        : _detail(ps[_sel.clamp(0, ps.length - 1)])),
              ],
            ),
    );
  }

  Widget _playerCard(Map<String, dynamic> p, int i) {
    final on = i == _sel;
    final color = colorOfIndex(p['color']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: on ? color.withValues(alpha: 0.28) : Tv.panel,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: on ? color : Tv.line, width: on ? 2 : 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('detail-player-${p['id']}'),
          onTap: () => setState(() => _sel = i),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              PlayerAvatar(
                  id: '${p['id']}',
                  name: '${p['pseudo']}',
                  color: color,
                  size: 30),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${p['pseudo']}'.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Tv.title(16)),
                    Text(_headline(p),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Tv.label(10, color: Tv.text)),
                  ],
                ),
              ),
              if (p['won'] == true)
                Icon(Icons.emoji_events, color: Tv.gold, size: 20),
            ]),
          ),
        ),
      ),
    );
  }

  String _headline(Map<String, dynamic> p) {
    final darts = (p['darts'] as num?) ?? 0;
    return switch (_kind) {
      'x01' =>
        darts > 0 ? 'MOY ${((p['points'] as num) * 3 / darts).fr(1)}' : '',
      'cricket' =>
        darts > 0 ? 'MPR ${((p['marks'] as num) * 3 / darts).fr(2)}' : '',
      _ =>
        'SCORE ${practiceScoreText('${_g?['variant']}', (p['points'] as num?) ?? 0)}',
    };
  }

  Widget _stat(String label, String value, {Color? color}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Tv.line),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Tv.label(9)),
            Text(value, style: Tv.title(18, color: color ?? Tv.text)),
          ],
        ),
      );

  Widget _detail(Map<String, dynamic> p) {
    final turns = parseThrows(p['throws'] as String?);
    final adv = (p['adv'] as Map?)?.cast<String, dynamic>() ?? const {};
    final darts = ((p['darts'] as num?) ?? 0).toInt();
    final zones = <String, num>{};
    for (final t in turns) {
      for (final d in t.darts) {
        final k = dartToken(d);
        zones[k] = (zones[k] ?? 0) + 1;
      }
    }
    num a(String k) => (adv[k] as num?) ?? 0;
    final stats = <Widget>[
      _stat('FLÉCHETTES', '$darts'),
      _stat(
          _kind == 'x01'
              ? 'MOYENNE'
              : _kind == 'cricket'
                  ? 'MPR'
                  : 'SCORE',
          _headline(p).split(' ').last,
          color: Tv.gold),
      if (_kind == 'x01') ...[
        if (a('f9d') > 0) _stat('9 PREMIÈRES', (a('f9p') * 3 / a('f9d')).fr(1)),
        _stat('PLUS HAUTE', '${p['highest'] ?? 0}'),
        _stat('180', '${p['n180'] ?? 0}'),
        if (p['checkout'] != null) _stat('FIN', '${p['checkout']}'),
        if (a('dd') > 0)
          _stat('DOUBLES', '${a('dh').toInt()}/${a('dd').toInt()}'),
        if ((p['remaining'] as num? ?? 0) > 0)
          _stat('RESTE', '${p['remaining']}'),
      ],
      if (_kind == 'cricket') ...[
        _stat('MARQUES', '${p['marks'] ?? 0}'),
        _stat('POINTS', '${p['points'] ?? 0}'),
        _stat('MEILLEURE MANCHE', '${p['highest'] ?? 0}'),
      ],
    ];
    return LayoutBuilder(builder: (context, c) {
      final side = turns.isEmpty ? 0.0 : math.min(c.maxWidth * 0.36, 240.0);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ListView(
              key: const ValueKey('detail-turns'),
              padding: const EdgeInsets.fromLTRB(10, 4, 8, 12),
              children: [
                Wrap(spacing: 6, runSpacing: 6, children: stats),
                const SizedBox(height: 10),
                if (turns.isEmpty)
                  Text(
                      'Pas de détail fléchette par fléchette pour cette partie '
                      '(enregistré depuis la v0.6.38).',
                      style: Tv.label(12, color: Tv.text))
                else
                  for (var i = 0; i < turns.length; i++) _turnRow(i, turns[i]),
              ],
            ),
          ),
          if (side > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 12, 0),
              child: Column(children: [
                HeatBoard(zones: zones, size: side),
                const SizedBox(height: 4),
                const HeatLegend(),
              ]),
            ),
        ],
      );
    });
  }

  Widget _dartChip(DartHit? h) {
    final label = h?.label ?? '–';
    final color = h == null
        ? Tv.muted
        : h.ring == Ring.triple
            ? const Color(0xFFFF3D7F)
            : h.ring == Ring.double || h.ring == Ring.innerBull
                ? const Color(0xFF22C55E)
                : h.isBull
                    ? const Color(0xFF2F7BFF)
                    : Tv.text;
    return Container(
      width: 46,
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(label,
          textAlign: TextAlign.center, style: Tv.title(14, color: color)),
    );
  }

  Widget _turnRow(int i, ThrowTurn t) {
    final x01 = t.before != null;
    final after = x01 && !t.bust ? t.before! - t.total : t.before;
    final total = t.total;
    final right = x01
        ? (t.bust
            ? 'BUST'
            : t.finish
                ? 'FIN !'
                : '$after')
        : '';
    final rc = t.bust
        ? Tv.red
        : t.finish
            ? Tv.green
            : Tv.text;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 3),
      decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Tv.line, width: 0.5))),
      child: Row(children: [
        SizedBox(
            width: 34,
            child: Text('M${i + 1}', style: Tv.label(11, color: Tv.gold))),
        if (x01)
          SizedBox(
              width: 40,
              child: Text('${t.before}', style: Tv.title(15, color: Tv.muted))),
        for (final d in t.darts) _dartChip(d),
        const Spacer(),
        if (x01 || _kind != 'cricket')
          Text(t.bust ? '0' : '$total',
              style: Tv.title(16,
                  color: total >= 100 && !t.bust ? Tv.gold : Tv.text)),
        if (x01) ...[
          const SizedBox(width: 10),
          SizedBox(
              width: 50,
              child: Text(right,
                  textAlign: TextAlign.right, style: Tv.title(15, color: rc))),
        ],
      ]),
    );
  }
}
