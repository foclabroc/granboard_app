part of 'stats_page.dart';

// ─── Ma page : onglets ───

extension _MyPageTabs on _PlayerStatsPageState {
  Map<String, dynamic> _m(String k) =>
      (_mp?[k] as Map?)?.cast<String, dynamic>() ?? const {};

  Map<String, dynamic> _total(String kind) =>
      (_m('totals')[kind] as Map?)?.cast<String, dynamic>() ?? const {};

  Map<String, dynamic> _adv(String kind) =>
      (_m('adv')[kind] as Map?)?.cast<String, dynamic>() ?? const {};

  List<Map<String, dynamic>> get _seriesAll => [
        for (final p in (_mp?['series'] as List? ?? const []))
          (p as Map).cast<String, dynamic>()
      ];

  num _n(Map<String, dynamic> m, String k) => (m[k] as num?) ?? 0;

  // ─── Filtres ───

  Widget _filters({bool kinds = true}) {
    Widget seg<T>(String key, List<(T, String)> items, T value,
            void Function(T) on) =>
        Wrap(
          spacing: 4,
          children: [
            for (final (v, label) in items)
              Material(
                color:
                    v == value ? Tv.gold : Colors.black.withValues(alpha: 0.35),
                shape: StadiumBorder(
                    side: BorderSide(color: v == value ? Tv.gold : Tv.line)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('$key-${v ?? 'all'}'),
                  onTap: () => on(v),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: Text(label,
                        style: Tv.title(13,
                            color: v == value ? Colors.black : Colors.white)),
                  ),
                ),
              ),
          ],
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 14,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text('PÉRIODE ', style: Tv.label(11)),
            seg<int?>(
                'mp-days',
                const [
                  (null, 'TOUT'),
                  (90, '90 J'),
                  (30, '30 J'),
                  (7, '7 J'),
                ],
                _days,
                (v) => _setFilter(days: v, keepDays: false)),
          ]),
          if (kinds)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text('JEU ', style: Tv.label(11)),
              seg<String?>(
                  'mp-kind',
                  const [
                    (null, 'TOUS'),
                    ('x01', '01'),
                    ('cricket', 'CRICKET'),
                    ('practice', 'ENTR. · PARTY'),
                  ],
                  _kind,
                  (v) => _setFilter(kind: v, keepKind: false)),
            ]),
          if (_mpLoading)
            const SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(strokeWidth: 2)),
        ],
      ),
    );
  }

  Widget _noData(String text) => _Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(text, style: Tv.label(13, color: Tv.text)),
        ),
      );

  Widget _tile(String label, String value, {Color? color, String? sub}) =>
      Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Tv.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Tv.label(10)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: Tv.title(22, color: color ?? Tv.text)),
            ),
            if (sub != null)
              Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tv.label(9, color: Tv.muted)),
          ],
        ),
      );

  /// Grille de chiffres (colonnes selon la largeur).
  Widget _tiles(List<Widget> items) => LayoutBuilder(builder: (context, c) {
        const gap = 6.0;
        final cols = (c.maxWidth / 130).floor().clamp(2, 6);
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final i in items) SizedBox(width: w, child: i)],
        );
      });

  Widget _section(String title, List<Widget> children, {Key? key}) => _Card(
        key: key,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Tv.label(13, color: Tv.gold)),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      );

  String _pct(num a, num b) => b <= 0 ? '–' : '${(a * 100 / b).round()} %';

  // ─── PROGRESSION ───

  List<Widget> _progression() {
    final s = _seriesAll;
    final x01 = [
      for (final p in s)
        if (p['k'] == 'x01' && p['avg'] != null) (p['avg'] as num).toDouble()
    ];
    final cr = [
      for (final p in s)
        if (p['k'] == 'cricket' && p['mpr'] != null)
          (p['mpr'] as num).toDouble()
    ];
    return [
      _rankRow(),
      const SizedBox(height: 10),
      _filters(kinds: false),
      if (_mp == null && !_mpLoading)
        _noData('Courbes et records : le serveur doit être mis à jour '
            '(SQL de la v0.6.38).')
      else ...[
        SizedBox(
          height: 220,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _trend(
                    'MOYENNE 01 (PPR) · ${plural(x01.length, 'partie')}',
                    x01,
                    180,
                    _ppr,
                    key: const ValueKey('stats-chart')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _trend('MPR CRICKET · ${plural(cr.length, 'partie')}',
                    cr, 9, _mpr),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _records(),
        const SizedBox(height: 10),
        _months(),
      ],
    ];
  }

  Widget _trend(String title, List<double> v, double max, Color color,
          {Key? key}) =>
      _Card(
        key: key,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tv.label(11, color: color)),
              ),
              if (v.length >= 2)
                Text(_trendText(v), style: Tv.label(11, color: Tv.text)),
            ]),
            const SizedBox(height: 4),
            Expanded(
              child: v.isEmpty
                  ? Center(child: Text('Aucune partie', style: Tv.label(12)))
                  : CustomPaint(
                      size: Size.infinite,
                      painter: _TrendPainter(v, max, color),
                    ),
            ),
          ],
        ),
      );

  /// Évolution : moyenne des 5 dernières contre les 5 d'avant.
  String _trendText(List<double> v) {
    final k = math.min(5, v.length ~/ 2);
    if (k == 0) return '';
    double avg(Iterable<double> x) => x.reduce((a, b) => a + b) / x.length;
    final now = avg(v.sublist(v.length - k));
    final before = avg(v.sublist(v.length - 2 * k, v.length - k));
    final d = now - before;
    return '${d >= 0 ? '+' : '−'}${d.abs().fr(2)} sur 5 parties';
  }

  Widget _records() {
    final s = _seriesAll;
    var best = 0, cur = 0;
    for (final p in s) {
      if (p['w'] == true) {
        cur++;
        best = math.max(best, cur);
      } else {
        cur = 0;
      }
    }
    // Meilleur leg gagné en 501 / 301 (fléchettes)
    int? bestLeg(String mode) {
      final v = [
        for (final p in s)
          if (p['k'] == 'x01' && p['w'] == true && '${p['m']}' == mode)
            (p['darts'] as num).toInt()
      ];
      return v.isEmpty ? null : v.reduce(math.min);
    }

    final x = _total('x01'), c = _total('cricket');
    final b501 = bestLeg('501'), b301 = bestLeg('301');
    return _section(
        'RECORDS',
        [
          _tiles([
            _tile('MEILLEURE MOYENNE', (x['bestAvg'] as num?)?.fr(2) ?? '–',
                color: _ppr, sub: 'une partie de 01'),
            _tile('MEILLEUR MPR', (c['bestMpr'] as num?)?.fr(2) ?? '–',
                color: _mpr, sub: 'une partie de Cricket'),
            _tile('PLUS HAUTE FIN', '${x['checkout'] ?? '–'}'),
            _tile('PLUS HAUTE MANCHE', '${x['highest'] ?? '–'}'),
            _tile('MEILLEUR 501', b501 == null ? '–' : '$b501',
                sub: 'fléchettes'),
            _tile('MEILLEUR 301', b301 == null ? '–' : '$b301',
                sub: 'fléchettes'),
            _tile('180', '${_n(x, 'n180')}'),
            _tile('SÉRIE DE VICTOIRES', '$best', sub: 'en cours : $cur'),
          ]),
        ],
        key: const ValueKey('mp-records'));
  }

  Widget _months() {
    final rows = <String, List<Map<String, dynamic>>>{};
    for (final p in _seriesAll) {
      final d = DateTime.tryParse('${p['d']}')?.toLocal();
      if (d == null) continue;
      rows
          .putIfAbsent(
              '${d.year}-${d.month.toString().padLeft(2, '0')}', () => [])
          .add(p);
    }
    const names = [
      'JANV.', 'FÉVR.', 'MARS', 'AVRIL', 'MAI', 'JUIN', //
      'JUIL.', 'AOÛT', 'SEPT.', 'OCT.', 'NOV.', 'DÉC.'
    ];
    final keys = rows.keys.toList()..sort((a, b) => b.compareTo(a));
    Widget cell(String t, {Color? c, bool head = false, int flex = 1}) =>
        Expanded(
          flex: flex,
          child: Text(t,
              textAlign: flex > 1 ? TextAlign.left : TextAlign.center,
              style: head ? Tv.label(10) : Tv.title(15, color: c ?? Tv.text)),
        );
    return _section(
        'MOIS PAR MOIS',
        [
          if (keys.isEmpty)
            Text('Aucune partie sur la période', style: Tv.label(12))
          else ...[
            Row(children: [
              cell('MOIS', head: true, flex: 2),
              cell('PARTIES', head: true),
              cell('VICTOIRES', head: true),
              cell('MOY. 01', head: true),
              cell('MPR', head: true),
              cell('180', head: true),
            ]),
            for (final k in keys.take(12))
              Builder(builder: (_) {
                final ps = rows[k]!;
                final wins = ps.where((p) => p['w'] == true).length;
                double? mean(String kind, String f) {
                  final v = [
                    for (final p in ps)
                      if (p['k'] == kind && p[f] != null)
                        (p[f] as num).toDouble()
                  ];
                  return v.isEmpty
                      ? null
                      : v.reduce((a, b) => a + b) / v.length;
                }

                final a = mean('x01', 'avg'), m = mean('cricket', 'mpr');
                final n180 =
                    ps.fold<num>(0, (s, p) => s + ((p['n180'] as num?) ?? 0));
                final y = k.substring(0, 4), mo = int.parse(k.substring(5));
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                      border:
                          Border(top: BorderSide(color: Tv.line, width: 0.5))),
                  child: Row(children: [
                    cell('${names[mo - 1]} $y', flex: 2),
                    cell('${ps.length}'),
                    cell(_pct(wins, ps.length)),
                    cell(a?.fr(1) ?? '–', c: _ppr),
                    cell(m?.fr(2) ?? '–', c: _mpr),
                    cell('$n180'),
                  ]),
                );
              }),
          ],
        ],
        key: const ValueKey('mp-months'));
  }

  // ─── STATS ───

  List<Widget> _statsTab() {
    final x = _total('x01'), c = _total('cricket'), pr = _total('practice');
    final ax = _adv('x01'), ac = _adv('cricket');
    final all = [x, c, pr];
    num sum(String k) => all.fold<num>(0, (s, m) => s + _n(m, k));
    final tracked = sum('tracked'), games = sum('games');
    final turns = _n(ax, 'turns');
    final legs = _n(x, 'games');
    final crTurns = [for (var i = 0; i <= 9; i++) _n(ac, 'm$i')];
    final crAll = crTurns.fold<num>(0, (s, v) => s + v);
    num crAtLeast(int k) => crTurns.skip(k).fold<num>(0, (s, v) => s + v);
    return [
      _filters(),
      if (_mp == null && !_mpLoading)
        _noData('Stats avancées : le serveur doit être mis à jour '
            '(SQL de la v0.6.38).')
      else ...[
        _section(
            'GÉNÉRAL',
            [
              _tiles([
                _tile('PARTIES', '${games.toInt()}'),
                _tile('VICTOIRES', '${sum('wins').toInt()}',
                    sub: _pct(sum('wins'), games)),
                _tile('FLÉCHETTES', '${sum('darts').toInt()}'),
                _tile('SUIVIES EN DÉTAIL', '${tracked.toInt()}',
                    sub: 'depuis la v0.6.38'),
              ]),
            ],
            key: const ValueKey('mp-general')),
        const SizedBox(height: 10),
        if (_kind == null || _kind == 'x01') ...[
          _section(
              '01',
              [
                if (legs == 0)
                  Text('Aucune partie de 01', style: Tv.label(12))
                else
                  _tiles([
                    _tile(
                        'MOYENNE',
                        _n(x, 'darts') > 0
                            ? (_n(x, 'points') * 3 / _n(x, 'darts')).fr(2)
                            : '–',
                        color: _ppr),
                    _tile(
                        '9 PREMIÈRES',
                        _n(ax, 'f9d') > 0
                            ? (_n(ax, 'f9p') * 3 / _n(ax, 'f9d')).fr(2)
                            : '–',
                        color: _ppr,
                        sub: 'moyenne des 3 1res manches'),
                    _tile('DOUBLES DE FIN', _pct(_n(ax, 'dh'), _n(ax, 'dd')),
                        sub: '${_n(ax, 'dh')} sur ${_n(ax, 'dd')} fléchettes'),
                    _tile('LEGS GAGNÉS', _pct(_n(x, 'wins'), legs),
                        sub: '${_n(x, 'wins')} sur $legs'),
                    _tile('PLUS HAUTE FIN', '${x['checkout'] ?? '–'}'),
                    _tile('PLUS HAUTE MANCHE', '${x['highest'] ?? '–'}'),
                    _tile('60+', '${_n(ax, 't60')}',
                        sub: turns > 0 ? _pct(_n(ax, 't60'), turns) : null),
                    _tile('100+', '${_n(ax, 't100')}',
                        sub: turns > 0 ? _pct(_n(ax, 't100'), turns) : null),
                    _tile('140+', '${_n(ax, 't140')}',
                        sub: turns > 0 ? _pct(_n(ax, 't140'), turns) : null),
                    _tile('180', '${_n(x, 'n180')}',
                        sub: legs > 0
                            ? '${(_n(x, 'n180') / legs).fr(2)} par partie'
                            : null),
                    _tile('BUSTS', '${_n(ax, 'bust')}',
                        sub: turns > 0 ? _pct(_n(ax, 'bust'), turns) : null),
                    _tile('MANCHES SUIVIES', '${turns.toInt()}'),
                  ]),
              ],
              key: const ValueKey('mp-x01')),
          const SizedBox(height: 10),
        ],
        if (_kind == null || _kind == 'cricket') ...[
          _section(
              'CRICKET',
              [
                if (_n(c, 'games') == 0)
                  Text('Aucune partie de Cricket', style: Tv.label(12))
                else ...[
                  _tiles([
                    _tile(
                        'MPR',
                        _n(c, 'darts') > 0
                            ? (_n(c, 'marks') * 3 / _n(c, 'darts')).fr(2)
                            : '–',
                        color: _mpr),
                    _tile('MEILLEUR MPR', (c['bestMpr'] as num?)?.fr(2) ?? '–',
                        color: _mpr),
                    _tile('VICTOIRES', _pct(_n(c, 'wins'), _n(c, 'games')),
                        sub: '${_n(c, 'wins')} sur ${_n(c, 'games')}'),
                    _tile('5 MARQUES ET +', '${crAtLeast(5)}',
                        sub: _pct(crAtLeast(5), crAll)),
                    _tile('7 MARQUES ET +', '${crAtLeast(7)}',
                        sub: _pct(crAtLeast(7), crAll)),
                    _tile('9 MARQUES', '${crTurns[9]}'),
                  ]),
                  if (crAll > 0) ...[
                    const SizedBox(height: 10),
                    Text('MARQUES PAR MANCHE', style: Tv.label(11)),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 90,
                      child: _bars([
                        for (var i = 0; i <= 9; i++) ('$i', crTurns[i], _mpr)
                      ]),
                    ),
                  ],
                ],
              ],
              key: const ValueKey('mp-cricket')),
          const SizedBox(height: 10),
        ],
      ],
      if (_kind == null || _kind == 'practice') _practice(),
    ];
  }

  /// Histogramme simple : (étiquette, valeur, couleur).
  Widget _bars(List<(String, num, Color)> items) {
    final max = items.fold<num>(0, (m, e) => math.max(m, e.$2));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (label, v, color) in items)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('${v.toInt()}', style: Tv.label(9, color: Tv.text)),
                  const SizedBox(height: 2),
                  Flexible(
                    child: FractionallySizedBox(
                      heightFactor: max == 0 ? 0 : (v / max).clamp(0.02, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(3)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(label, style: Tv.label(10, color: Tv.text)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ─── CIBLE ───

  List<Widget> _boardTab() {
    final zones = {
      for (final e in _m('zones').entries) e.key: (e.value as num)
    };
    final total = zones.values.fold<num>(0, (s, v) => s + v);
    num ring(bool Function(String) f) => zones.entries
        .where((e) => f(e.key))
        .fold<num>(0, (s, e) => s + e.value);
    final rings = [
      (
        'SIMPLES',
        ring((k) => k.startsWith('o') || k.startsWith('i')),
        const Color(0xFFB8BFCC)
      ),
      ('DOUBLES', ring((k) => k.startsWith('d')), const Color(0xFF22C55E)),
      ('TRIPLES', ring((k) => k.startsWith('t')), const Color(0xFFFF3D7F)),
      ('25', ring((k) => k == 'b'), const Color(0xFF2F7BFF)),
      ('BULL', ring((k) => k == 'B'), const Color(0xFFE8303A)),
      ('RATÉES', ring((k) => k == 'm'), Tv.muted),
    ];
    final top = zones.entries.where((e) => e.key != 'm').toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    // Par numéro (toutes zones du numéro)
    final perNumber = <int, num>{};
    for (final e in zones.entries) {
      final h = parseDartToken(e.key);
      if (h == null) continue;
      perNumber[h.number] = (perNumber[h.number] ?? 0) + e.value;
    }
    final numbers = perNumber.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      _filters(),
      if (_mp == null && !_mpLoading)
        _noData('Segments touchés : le serveur doit être mis à jour '
            '(SQL de la v0.6.38).')
      else if (total == 0)
        _noData('Pas encore de fléchette enregistrée sur la période. Les '
            'segments touchés sont gardés depuis la v0.6.38.')
      else
        LayoutBuilder(builder: (context, c) {
          final side = math.min(c.maxWidth * 0.48, 330.0);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Card(
                key: const ValueKey('mp-heat'),
                child: Column(children: [
                  HeatBoard(zones: zones, size: side - 20),
                  const SizedBox(height: 6),
                  const HeatLegend(),
                  const SizedBox(height: 2),
                  Text('${total.toInt()} fléchettes',
                      style: Tv.label(10, color: Tv.text)),
                ]),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _section(
                        'ANNEAUX',
                        [
                          for (final (label, v, color) in rings)
                            _hBar(label, v, total, color),
                        ],
                        key: const ValueKey('mp-rings')),
                    const SizedBox(height: 8),
                    _section(
                        'ZONES LES PLUS TOUCHÉES',
                        [
                          for (final e in top.take(8))
                            _hBar(zoneLabel(e.key), e.value, total,
                                heatColor(e.value / top.first.value)),
                        ],
                        key: const ValueKey('mp-top')),
                    const SizedBox(height: 8),
                    _section('PAR NUMÉRO', [
                      for (final e in numbers.take(6))
                        _hBar(e.key == 25 ? 'BULL' : '${e.key}', e.value, total,
                            Tv.gold),
                    ]),
                  ],
                ),
              ),
            ],
          );
        }),
    ];
  }

  Widget _hBar(String label, num v, num total, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          SizedBox(
              width: 62,
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tv.title(13))),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : (v / total).toDouble(),
                minHeight: 9,
                color: color,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          SizedBox(
            width: 70,
            child: Text('${v.toInt()} · ${_pct(v, total)}',
                textAlign: TextAlign.right,
                style: Tv.label(10, color: Tv.text)),
          ),
        ]),
      );

  // ─── PARTIES ───

  List<Widget> _gamesTab() {
    Widget chip(String? k, String label) {
      final on = _histKind == k;
      return Material(
        color: on ? Tv.gold : Colors.black.withValues(alpha: 0.35),
        shape: StadiumBorder(side: BorderSide(color: on ? Tv.gold : Tv.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('hist-kind-${k ?? 'all'}'),
          onTap: () => setState(() => _histKind = k),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(label,
                style: Tv.title(13, color: on ? Colors.black : Colors.white)),
          ),
        ),
      );
    }

    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(spacing: 4, children: [
          chip(null, 'TOUS'),
          chip('x01', '01'),
          chip('cricket', 'CRICKET'),
          chip('practice', 'ENTR. · PARTY'),
        ]),
      ),
      _history(),
    ];
  }
}

/// Courbe d'une stat partie après partie (la plus récente à droite) +
/// moyenne glissante sur 5 parties.
class _TrendPainter extends CustomPainter {
  final List<double> v;
  final double max;
  final Color color;
  _TrendPainter(this.v, this.max, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const left = 30.0, bottom = 4.0, top = 4.0, right = 4.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    final hi = math.max(v.reduce(math.max) * 1.1, max * 0.25);
    const lo = 0.0;
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.1)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = top + h - h * i / 4;
      canvas.drawLine(Offset(left, y), Offset(left + w, y), grid);
      final tp = TextPainter(
          text: TextSpan(
              text: (lo + (hi - lo) * i / 4).fr(hi < 20 ? 1 : 0),
              style: Tv.label(9)),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(left - 4 - tp.width, y - tp.height / 2));
    }
    double x(int i) => v.length == 1 ? left + w : left + w * i / (v.length - 1);
    double y(double val) => top + h - h * ((val - lo) / (hi - lo)).clamp(0, 1);
    final pts = [for (var i = 0; i < v.length; i++) Offset(x(i), y(v[i]))];
    canvas.drawPath(
        Path()..addPolygon(pts, false),
        Paint()
          ..color = color.withValues(alpha: 0.45)
          ..strokeWidth = 1.4
          ..style = PaintingStyle.stroke);
    final dot = Paint()..color = color.withValues(alpha: 0.7);
    for (final p in pts) {
      canvas.drawCircle(p, v.length > 60 ? 1.6 : 2.6, dot);
    }
    // Moyenne glissante
    if (v.length >= 3) {
      final avg = <Offset>[];
      for (var i = 0; i < v.length; i++) {
        final from = math.max(0, i - 4);
        final s = v.sublist(from, i + 1);
        avg.add(Offset(x(i), y(s.reduce((a, b) => a + b) / s.length)));
      }
      canvas.drawPath(
          Path()..addPolygon(avg, false),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 2.4
            ..style = PaintingStyle.stroke);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter o) => o.v != v || o.color != color;
}
