import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../game/practice.dart';
import '../game/throws.dart';
import '../players.dart';
import '../rank.dart';
import '../server.dart';
import 'theme.dart';
import 'players_page.dart' show PlayerDetailPage, RatingBadge;
import 'widgets.dart';
import 'game_detail_page.dart';
import 'heat_board.dart';

part 'my_page_parts.dart';

/// Couleurs de la page (comme GranBoard) : PPR rose, MPR vert.
const _ppr = Color(0xFFFF3D7F);
const _mpr = Color(0xFF19D36B);

/// Ouvre « Ma page » d'un joueur (n'importe lequel).
Future<void> openPlayerStats(BuildContext context,
        {required String id, required String name, required Color color}) =>
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => PlayerStatsPage(id: id, name: name, color: color)));

/// Ma page : progression (rangs façon GranBoard, courbes, mois, records),
/// stats avancées, cible (segments touchés), historique des parties avec
/// le détail tour par tour. N'importe quel joueur.
class PlayerStatsPage extends StatefulWidget {
  final String id;
  final String name;
  final Color color;
  final int tab;
  const PlayerStatsPage(
      {super.key,
      required this.id,
      required this.name,
      required this.color,
      this.tab = 0});

  @override
  State<PlayerStatsPage> createState() => _PlayerStatsPageState();
}

class _PlayerStatsPageState extends State<PlayerStatsPage> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _all = false; // false = 80 %, true = 100 %

  late String _id = widget.id;
  late String _name = widget.name;
  late Color _color = widget.color;
  late int _tab = widget.tab;

  // ─── Ma page (gb_mypage) ───
  Map<String, dynamic>? _mp;
  bool _mpLoading = false;
  String? _kind; // null = tous les jeux
  int? _days; // null = depuis toujours

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ─── Historique ───
  List<Map<String, dynamic>> _games = const [];
  bool _moreGames = false;
  bool _loadingGames = false;
  String? _histKind;
  static const _page = 30;

  Future<void> _loadGames({bool more = false}) async {
    if (_loadingGames) return;
    setState(() => _loadingGames = true);
    final id = _id;
    try {
      final before = more && _games.isNotEmpty
          ? DateTime.tryParse('${_games.last['date']}')
          : null;
      final r =
          await GbServer.history(int.parse(id), before: before, limit: _page);
      if (!mounted || id != _id) return;
      setState(() {
        _games = more ? [..._games, ...r] : r;
        _moreGames = r.length == _page;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingGames = false);
    }
  }

  Future<void> _loadMine() async {
    final id = _id;
    setState(() => _mpLoading = true);
    try {
      final r = await GbServer.myPage(int.parse(id), kind: _kind, days: _days);
      if (mounted && id == _id) setState(() => _mp = r);
    } catch (_) {
      // Serveur pas encore à jour (SQL de la v0.6.38) : la page reste
      // utilisable avec les rangs et l'historique
    } finally {
      if (mounted) setState(() => _mpLoading = false);
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    _loadGames();
    _loadMine();
    final id = _id;
    try {
      final d = await GbServer.stats(int.parse(id));
      if (mounted && id == _id) setState(() => _data = d);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Erreur : $e');
    }
  }

  /// Un autre compte du téléphone.
  void _switchTo(PlayerProfile p) {
    if (p.key == _id) return;
    setState(() {
      _id = p.key;
      _name = p.name;
      _color = PlayerStore.instance.colorOf(p.key);
      _data = null;
      _mp = null;
      _games = const [];
    });
    _load();
  }

  void _setFilter(
      {String? kind, int? days, bool keepKind = true, bool keepDays = true}) {
    setState(() {
      if (!keepKind) _kind = kind;
      if (!keepDays) _days = days;
    });
    _loadMine();
  }

  Grade get _grade => Grade.fromJson(
      (_data?[_all ? 'g100' : 'g80'] as Map?)?.cast<String, dynamic>());

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final mine = PlayerStore.instance.players;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        title: Row(
          children: [
            PlayerAvatar(id: _id, name: _name, color: _color, size: 34),
            const SizedBox(width: 10),
            Flexible(
              child: Text(_name.toUpperCase(),
                  overflow: TextOverflow.ellipsis, style: Tv.title(24)),
            ),
            const SizedBox(width: 8),
            Text('· MA PAGE', style: Tv.title(16, color: Tv.gold)),
          ],
        ),
        actions: [
          if (mine.length > 1 && mine.any((p) => p.key == _id))
            PopupMenuButton<PlayerProfile>(
              key: const ValueKey('mp-switch'),
              tooltip: 'Autre joueur',
              icon: const Icon(Icons.swap_horiz),
              onSelected: _switchTo,
              itemBuilder: (_) => [
                for (final p in mine)
                  PopupMenuItem(
                    key: ValueKey('mp-switch-${p.key}'),
                    value: p,
                    child: Row(children: [
                      PlayerAvatar.of(p, size: 24),
                      const SizedBox(width: 8),
                      Text(p.name.toUpperCase(), style: Tv.title(15)),
                    ]),
                  ),
              ],
            ),
          IconButton(
            key: const ValueKey('rank-table'),
            tooltip: 'Tableau des rangs',
            onPressed: () => showRankTable(context, _grade.rating),
            icon: const Icon(Icons.table_rows_outlined),
          ),
          const HomeButton(),
          const SizedBox(width: 6),
        ],
      ),
      body: d == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, style: Tv.title(16, color: Tv.red)),
                        const SizedBox(height: 10),
                        OutlinedButton(
                            onPressed: _load, child: const Text('RÉESSAYER')),
                      ],
                    ))
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _rail(),
                Expanded(child: _content()),
              ],
            ),
    );
  }

  static const _tabs = [
    (Icons.trending_up, 'PROGRESSION', 'prog'),
    (Icons.insights, 'STATS', 'stats'),
    (Icons.track_changes, 'CIBLE', 'board'),
    (Icons.history, 'PARTIES', 'games'),
  ];

  Widget _rail() => Container(
        width: 150,
        margin: const EdgeInsets.fromLTRB(10, 4, 0, 10),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_grade.rating != null) ...[
                Center(child: RatingBadge(rating: _grade.rating!, big: true)),
                const SizedBox(height: 8),
              ],
              for (var i = 0; i < _tabs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Material(
                    color: _tab == i
                        ? Tv.gold
                        : Colors.black.withValues(alpha: 0.35),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(color: _tab == i ? Tv.gold : Tv.line)),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: ValueKey('mp-tab-${_tabs[i].$3}'),
                      onTap: () => setState(() => _tab = i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 9),
                        child: Row(children: [
                          Icon(_tabs[i].$1,
                              size: 20,
                              color: _tab == i ? Colors.black : Tv.text),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(_tabs[i].$2,
                                  style: Tv.title(16,
                                      color: _tab == i
                                          ? Colors.black
                                          : Colors.white)),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              // Compte du téléphone : photo, couleur, son, cible, prononciation
              if (_mineProfile != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: OutlinedButton.icon(
                    key: const ValueKey('mp-customize'),
                    style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 10)),
                    onPressed: () async {
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => PlayerDetailPage(
                                  player: _mineProfile!, tab: 'perso')));
                      if (!mounted) return;
                      final p = _mineProfile;
                      if (p != null) {
                        setState(() {
                          _name = p.name;
                          _color = PlayerStore.instance.colorOf(p.key);
                        });
                      }
                    },
                    icon: const Icon(Icons.palette_outlined, size: 18),
                    label: const FittedBox(child: Text('PERSONNALISER')),
                  ),
                ),
            ],
          ),
        ),
      );

  PlayerProfile? get _mineProfile =>
      PlayerStore.instance.players.where((p) => p.key == _id).firstOrNull;

  Widget _content() {
    final children = switch (_tab) {
      0 => _progression(),
      1 => _statsTab(),
      2 => _boardTab(),
      _ => _gamesTab(),
    };
    return ListView(
      key: ValueKey('mp-pane-${_tabs[_tab].$3}'),
      padding: const EdgeInsets.fromLTRB(10, 4, 12, 16),
      children: children,
    );
  }

  // ─── Rangs ───

  Widget _rankRow() {
    final g = _grade;
    return SizedBox(
      height: 212,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
              child: _Gauge(
                  title: '01',
                  rating: g.r01,
                  label: 'PPR',
                  value: g.ppr?.fr(2))),
          const SizedBox(width: 8),
          Expanded(
              child: _Gauge(
                  title: 'GÉNÉRAL',
                  rating: g.rating,
                  label: 'RATING',
                  value: g.rating?.fr(2))),
          const SizedBox(width: 8),
          Expanded(
              child: _Gauge(
                  title: 'CRICKET',
                  rating: g.rcr,
                  label: 'MPR',
                  value: g.mpr?.fr(2))),
          const SizedBox(width: 8),
          Expanded(flex: 2, child: _overall(g)),
        ],
      ),
    );
  }

  Widget _overall(Grade g) {
    final r = g.rating;
    final next = r == null ? null : nextRank(r);
    // Tout tient dans la carte, quitte à réduire (écran étroit)
    return _Card(
      child: LayoutBuilder(
        builder: (context, box) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: box.maxWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('30 DERNIÈRES PARTIES',
                          maxLines: 2, style: Tv.label(10)),
                    ),
                    Row(
                      key: const ValueKey('stats-pct'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (v, t) in const [
                          (false, '80 %'),
                          (true, '100 %')
                        ])
                          GestureDetector(
                            onTap: () => setState(() => _all = v),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: _all == v ? Tv.gold : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Tv.gold),
                              ),
                              child: Text(t,
                                  style: Tv.title(12,
                                      color:
                                          _all == v ? Colors.black : Tv.text)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (r == null)
                  Text('Pas encore de partie de 01 ou de Cricket',
                      style: Tv.title(16, color: Tv.muted))
                else if (next == null)
                  Text('RANG MAXIMUM',
                      style: Tv.title(22, color: rankOf(r).color))
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text('REQUIS POUR LE RANG SUIVANT',
                            style: Tv.label(12, color: Tv.text)),
                      ),
                      Text((next.from - r).clamp(0, 20).toDouble().fr(2),
                          style: Tv.title(30)),
                      const SizedBox(width: 8),
                      Text(next.label, style: Tv.title(22, color: next.color)),
                    ],
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: _bar('PPR', g.ppr?.fr(2), _ppr)),
                    Expanded(child: _bar('MPR', g.mpr?.fr(2), _mpr)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar(String label, String? value, Color color) => Container(
        height: 34,
        color: color,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            Text(label, style: Tv.title(16, color: Colors.white)),
            const Spacer(),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value ?? '–',
                    style: Tv.title(24, color: Colors.white)),
              ),
            ),
          ],
        ),
      );

  // ─── Entraînement ───

  Widget _practice() {
    final p = (_data?['practice'] as Map?)?.cast<String, dynamic>() ?? {};
    final kinds = [
      for (final k in PracticeKind.values)
        if (p.containsKey(k.name)) k
    ];
    const colors = [
      Color(0xFF2F7BFF),
      Color(0xFF22D3B4),
      Color(0xFFB45CFF),
      Color(0xFFFF5C8A),
      Color(0xFF22C55E),
      Color(0xFFFF8A3D),
      Color(0xFFF2D43B),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TvSection('Analyse de l\'entraînement',
            padding: EdgeInsets.fromLTRB(2, 4, 0, 8)),
        if (kinds.isEmpty)
          Text('Aucun jeu d\'entraînement pour l\'instant', style: Tv.label(13))
        else
          LayoutBuilder(builder: (context, c) {
            const gap = 8.0;
            final cols = c.maxWidth > 700 ? 3 : 2;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < kinds.length; i++)
                  SizedBox(
                    width: w,
                    child: _PracticeCard(
                      name: kPracticeInfo[kinds[i]]!.name,
                      kind: kinds[i].name,
                      data: Map<String, dynamic>.from(p[kinds[i].name] as Map),
                      color: colors[i % colors.length],
                    ),
                  ),
              ],
            );
          }),
      ],
    );
  }
}

extension on _PlayerStatsPageState {
  /// Toutes les parties enregistrées sur le serveur, les plus récentes
  /// d'abord, avec les autres joueurs (comptes) de la partie.
  Widget _history() {
    return _Card(
      key: const ValueKey('history'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('HISTORIQUE DES PARTIES', style: Tv.label(13, color: Tv.gold)),
          const SizedBox(height: 4),
          if (_games.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                  _loadingGames ? 'Chargement…' : 'Aucune partie enregistrée',
                  style: Tv.label(13, color: Tv.text)),
            ),
          for (final g in _games)
            if (_histKind == null || g['kind'] == _histKind) _gameRow(g),
          if (_moreGames)
            Center(
              child: TextButton(
                key: const ValueKey('history-more'),
                onPressed: _loadingGames ? null : () => _loadGames(more: true),
                child: Text(_loadingGames ? 'CHARGEMENT…' : 'VOIR PLUS'),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                'Les invités et les joueurs virtuels ne sont pas enregistrés.',
                style: TextStyle(color: Tv.muted, fontSize: 11)),
          ),
        ],
      ),
    );
  }

  Widget _gameRow(Map<String, dynamic> g) {
    final won = g['won'] == true;
    final kind = '${g['kind']}';
    final others = [
      for (final o in (g['with'] as List? ?? const [])) (o as Map)
    ];
    final n = (g['n'] as num?)?.toInt() ?? 1;
    // En ligne : l'adversaire vient de la partie de l'autre téléphone
    final guests = g['online'] == true ? 0 : n - 1 - others.length;
    final vs = [
      for (final o in others) '${o['pseudo']}',
      if (guests > 0) '$guests invité${guests > 1 ? 's' : ''}',
    ];
    final winners = [
      for (final o in others)
        if (o['won'] == true) '${o['pseudo']}'
    ];
    final right = switch (kind) {
      'practice' =>
        'SCORE ${practiceScoreText('${g['variant']}', (g['points'] as num?) ?? 0)}',
      'cricket' => 'MPR ${(g['mpr'] as num?)?.fr(2) ?? '–'}',
      _ => 'MOY ${(g['avg'] as num?)?.fr(1) ?? '–'}'
          '${g['checkout'] == null ? '' : ' · FIN ${g['checkout']}'}',
    };
    final mode = kind == 'practice'
        ? kPracticeInfo[PracticeKind.values
                    .where((k) => k.name == g['variant'])
                    .firstOrNull]
                ?.name ??
            '${g['mode']}'
        : '${g['mode']}';
    final gid = (g['gid'] as num?)?.toInt();
    final tracked = g['tracked'] == true;
    final row = Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Tv.line, width: 0.5))),
      child: Row(
        children: [
          Icon(won ? Icons.emoji_events : Icons.remove_circle_outline,
              size: 20, color: won ? Tv.gold : Tv.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '${mode.toUpperCase()}'
                    '${g['online'] == true ? ' · EN LIGNE' : ''}'
                    '${won ? ' · GAGNÉ' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tv.title(16, color: won ? Tv.gold : Tv.text)),
                Text(
                    [
                      _histDate('${g['date']}'),
                      if (vs.isNotEmpty) 'avec ${vs.join(', ')}',
                      if (vs.isEmpty && n <= 1) 'seul',
                      if (!won && winners.isNotEmpty)
                        'gagnée par ${winners.join(', ')}',
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Tv.muted, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(right, style: Tv.label(13, color: Tv.text)),
          if (gid != null)
            Icon(Icons.chevron_right,
                color: tracked ? Tv.gold : Tv.muted, size: 22),
        ],
      ),
    );
    if (gid == null) return row;
    return InkWell(
      key: ValueKey('game-$gid'),
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => GameDetailPage(gid: gid, focus: _id))),
      child: row,
    );
  }

  static String _histDate(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Tv.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Tv.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
}

/// Carte avec l'anneau du rang (lettres au centre, avancement dans le rang).
class _Gauge extends StatelessWidget {
  final String title;
  final double? rating;
  final String label;
  final String? value;
  const _Gauge(
      {required this.title,
      required this.rating,
      required this.label,
      required this.value});

  @override
  Widget build(BuildContext context) {
    final r = rating;
    final rank = r == null ? null : rankOf(r);
    final color = rank?.color ?? Tv.muted;
    return _Card(
      child: Column(
        children: [
          Text(title, style: Tv.title(16, color: Tv.text)),
          const SizedBox(height: 4),
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: CustomPaint(
                painter: _RingPainter(r == null ? 0 : rankProgress(r), color),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(rank?.label ?? '–',
                          style: Tv.title(44, color: color)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: Tv.label(11, color: Tv.text)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value ?? '–', style: Tv.title(26)),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  _RingPainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final stroke = s * 0.07;
    final rect = Rect.fromCircle(
        center: size.center(Offset.zero), radius: s / 2 - stroke / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
        rect, 0, math.pi * 2, false, p..color = color.withValues(alpha: 0.25));
    if (progress > 0) {
      canvas.drawArc(
          rect, -math.pi / 2, math.pi * 2 * progress, false, p..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.progress != progress || o.color != color;
}

/// Courbe des 30 dernières parties : PPR (0-180, à droite de l'axe en rose)
/// et MPR (0-9, en vert) ; la partie la plus récente est à droite (« 1 »).
class _ChartPainter extends CustomPainter {
  final List<double> s01;
  final List<double> scr;
  _ChartPainter(this.s01, this.scr);

  @override
  void paint(Canvas canvas, Size size) {
    const left = 58.0, bottom = 18.0, top = 6.0, right = 8.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    void label(String t, Offset at, Color c,
        {TextAlign align = TextAlign.right}) {
      final tp = TextPainter(
          text: TextSpan(text: t, style: Tv.label(10, color: c)),
          textDirection: TextDirection.ltr)
        ..layout();
      final dx = align == TextAlign.right
          ? at.dx - tp.width
          : align == TextAlign.center
              ? at.dx - tp.width / 2
              : at.dx;
      tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
    }

    for (var i = 0; i <= 6; i++) {
      final y = top + h - h * i / 6;
      canvas.drawLine(Offset(left, y), Offset(left + w, y), grid);
      label((1.5 * i).fr(1), Offset(left - 28, y), _mpr);
      label('${30 * i}', Offset(left - 4, y), _ppr);
    }
    // 30 positions, la plus récente à droite
    double x(int fromEnd) => left + w - w * (fromEnd - 1) / 29;
    for (final n in [30, 25, 20, 15, 10, 5, 1]) {
      canvas.drawLine(Offset(x(n), top), Offset(x(n), top + h), grid);
      label('$n', Offset(x(n), top + h + 10), Tv.muted,
          align: TextAlign.center);
    }

    void series(List<double> v, double max, Color c) {
      if (v.isEmpty) return;
      final pts = [
        for (var i = 0; i < v.length; i++)
          Offset(x(v.length - i), top + h - h * (v[i] / max).clamp(0.0, 1.0))
      ];
      final line = Paint()
        ..color = c
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke;
      canvas.drawPath(Path()..addPolygon(pts, false), line);
      final dot = Paint()..color = c;
      for (final p in pts) {
        canvas.drawCircle(p, 3, dot);
      }
    }

    series(s01, 180, _ppr);
    series(scr, 9, _mpr);
  }

  @override
  bool shouldRepaint(_ChartPainter o) => o.s01 != s01 || o.scr != scr;
}

class _PracticeCard extends StatelessWidget {
  final String name;
  final Map<String, dynamic> data;
  final Color color;
  final String kind;
  const _PracticeCard(
      {required this.name,
      required this.data,
      required this.color,
      required this.kind});

  @override
  Widget build(BuildContext context) {
    final avg = (data['avg'] as num?)?.toDouble();
    final best = (data['best'] as num?)?.toInt();
    final games = (data['games'] as num?)?.toInt() ?? 0;
    return _Card(
      child: Row(
        children: [
          Icon(Icons.keyboard_double_arrow_down_rounded,
              color: color, size: 34),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(name.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Tv.title(17)),
                    ),
                    Text(plural(games, 'PARTIE'), style: Tv.label(10)),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(children: [
                          Text('MOYENNE ', style: Tv.label(11)),
                          Text(
                              avg == null || kind == 'timeAttack'
                                  ? '–'
                                  : avg.fr(2),
                              style: Tv.title(20, color: color)),
                        ]),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(children: [
                          Text('MEILLEUR ', style: Tv.label(11)),
                          Text(
                              best == null
                                  ? '–'
                                  : practiceScoreText(kind, best),
                              style: Tv.title(20, color: color)),
                        ]),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tableau des rangs (fenêtre du bas, avec la croix) ; la ligne de la note
/// [rating] est en surbrillance.
Future<void> showRankTable(BuildContext context, double? rating) =>
    showAppSheet(
      context,
      builder: (context) {
        String range(List<double> lo, int i, int digits) => i == 19
            ? '${lo[19].fr(digits)}-'
            : '${lo[i].fr(digits)}-${(lo[i + 1] - (digits == 2 ? 0.01 : 0.01)).fr(digits)}';
        final cur = rating?.floor();
        TextStyle cell([Color c = Tv.text]) => Tv.title(15, color: c);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const TvSection('Tableau des rangs',
                  padding: EdgeInsets.only(bottom: 4)),
              Text(
                  'Calculé sur les 30 dernières parties. « 80 % » ne garde que les '
                  '80 % meilleures (comme GranBoard), « 100 % » les compte toutes.',
                  style: Tv.label(11)),
              const SizedBox(height: 8),
              Table(
                key: const ValueKey('rank-table-grid'),
                border: TableBorder.all(color: Tv.line),
                columnWidths: const {
                  0: FlexColumnWidth(0.8),
                  1: FlexColumnWidth(1),
                  2: FlexColumnWidth(1.6),
                  3: FlexColumnWidth(1.3),
                },
                children: [
                  TableRow(
                    decoration: BoxDecoration(color: Tv.panel2),
                    children: [
                      for (final h in ['RANG', 'NOTE', '01 PPR', 'CR MPR'])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(h,
                              textAlign: TextAlign.center,
                              style: Tv.label(12, color: Tv.text)),
                        ),
                    ],
                  ),
                  for (var n = 20; n >= 1; n--)
                    TableRow(
                      decoration: BoxDecoration(
                          color: n == cur
                              ? rankOf(n.toDouble())
                                  .color
                                  .withValues(alpha: 0.22)
                              : null),
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(
                              n == 20 ||
                                      rankOf(n.toDouble()).label !=
                                          rankOf(n + 1.0).label
                                  ? rankOf(n.toDouble()).label
                                  : '',
                              textAlign: TextAlign.center,
                              style: Tv.title(17,
                                  color: rankOf(n.toDouble()).color)),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(n.toDouble().fr(2),
                              textAlign: TextAlign.center, style: cell()),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(range(kPprBounds, n - 1, 2),
                              textAlign: TextAlign.center, style: cell()),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(range(kMprBounds, n - 1, 2),
                              textAlign: TextAlign.center, style: cell()),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );

/// Couleur d'un joueur à partir de son index de couleur serveur.
Color colorOfIndex(Object? c) =>
    kPlayerColors[((c as num?)?.toInt() ?? 0) % kPlayerColors.length];
