import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../game/match.dart';
import '../game/x01.dart';
import '../media.dart';
import '../online/online.dart';
import '../players.dart';
import '../server.dart';
import '../tournament.dart';
import '../tv_link.dart';
import '../game/darts_game.dart';
import 'game_page.dart';
import 'online_page.dart' show waitForAnswer;
import 'remote.dart';
import 'setup_page.dart';
import 'setup_widgets.dart';
import 'stats_page.dart' show openPlayerStats;
import 'game_theme.dart';
import 'theme.dart';
import 'widgets.dart';

void _toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

String _err(Object e) => e is ApiError ? e.message : 'Erreur : $e';

/// Tuile « Tournois » (maquette « Liste + aperçu » choisie par foclabroc) :
/// onglets À LA MAISON / EN LIGNE dans le bandeau, liste des tournois à
/// gauche, tournoi choisi à droite (prochain match + JOUER, tableau).
/// Toucher un tournoi le montre à droite ; le toucher de nouveau l'ouvre.
class TournamentsPage extends StatefulWidget {
  const TournamentsPage({super.key});

  @override
  State<TournamentsPage> createState() => _TournamentsPageState();
}

class _TournamentsPageState extends State<TournamentsPage> {
  List<TnSummary>? _list;
  String? _error;
  bool _online = false;

  /// Tournoi montré à droite (uid à la maison, id en ligne).
  String? _selLocal;
  int? _selOnline;

  /// Tableaux des tournois en ligne déjà lus (aperçu).
  final _details = <int, Tournament>{};

  PlayerProfile? get _me => OnlineService.instance.me;
  final _local = LocalTournamentStore.instance;

  @override
  void initState() {
    super.initState();
    _local.load();
    _load();
  }

  /// Tournoi à la maison : joueurs du téléphone (comptes + invités), matchs
  /// sur cette cible.
  Future<void> _createLocal() async {
    final r = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => const SetupPage(tournament: true)),
    );
    if (r == null || !mounted) return;
    final t = LocalTournament.create(
      name: r['name'] as String,
      label: r['label'] as String,
      game: Map<String, dynamic>.from(r['game'] as Map),
      players: [
        for (final p in r['players'] as List)
          X01Player.fromJson(Map<String, dynamic>.from(p as Map))
      ],
      league: r['league'] == true,
      finals: (r['finals'] as num?)?.toInt() ?? 0,
    );
    await _local.add(t);
    if (!mounted) return;
    setState(() => _selLocal = t.uid);
    _openLocal(t.uid);
  }

  Future<void> _openLocal(String uid, {bool play = false}) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => LocalTournamentPage(uid: uid, playNext: play)));
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final me = _me;
    if (me == null) return;
    try {
      final l = await TournamentApi.list(me.token);
      if (mounted) {
        setState(() {
          _list = l;
          _error = null;
        });
      }
      _loadDetail();
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    }
  }

  /// Lit le tableau du tournoi en ligne montré à droite.
  Future<void> _loadDetail() async {
    final s = _onlineSel;
    if (s == null) return;
    try {
      final t = await TournamentApi.get(s.id);
      MediaStore.instance.ensure(t.players.map((p) => p.key));
      if (mounted) setState(() => _details[s.id] = t);
    } catch (_) {}
  }

  Future<void> _open(int id, {bool play = false}) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => TournamentPage(id: id, playMine: play)));
    _load();
  }

  Future<void> _create() async {
    final me = _me;
    if (me == null) return;
    final r = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => SetupPage(
          tournament: true,
          online: [
            X01Player(id: me.key, name: me.name),
            const X01Player(id: '0', name: 'Adversaire'),
          ],
        ),
      ),
    );
    if (r == null || !mounted) return;
    try {
      final id = await TournamentApi.create(me.token,
          name: r['name'] as String,
          size: r['size'] as int,
          label: r['label'] as String,
          game: Map<String, dynamic>.from(r['game'] as Map));
      if (!mounted) return;
      setState(() => _selOnline = id);
      _open(id);
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    }
  }

  // ─── Sélection ───

  /// Mon match à jouer dans un tournoi à la maison (profil principal).
  TnMatch? _myLocal(Tournament t) {
    final me = _me;
    if (me == null) return null;
    final p = t.players.where((p) => p.key == me.key);
    return p.isEmpty ? null : t.myMatch(p.first.id);
  }

  /// Tournoi à la maison montré : celui touché, sinon celui où j'ai un
  /// match, sinon le premier.
  LocalTournament? get _localSel {
    final l = _local.list;
    if (l.isEmpty) return null;
    for (final t in l) {
      if (t.uid == _selLocal) return t;
    }
    for (final t in l) {
      if (_myLocal(t.view()) != null) return t;
    }
    return l.first;
  }

  TnSummary? get _onlineSel {
    final l = _list;
    if (l == null || l.isEmpty) return null;
    for (final t in l) {
      if (t.id == _selOnline) return t;
    }
    for (final t in l) {
      if (t.joined && t.status == 'running') return t;
    }
    return l.first;
  }

  @override
  Widget build(BuildContext context) => GameThemeScope(
      skin: GameSkins.tournament, child: Builder(builder: _menuBuild));

  Widget _menuBuild(BuildContext context) {
    final me = _me;
    return Scaffold(
      body: SafeArea(
        left: false,
        right: false,
        child: Column(
          children: [
            SetupBand(
              title: 'Tournois',
              sub: _online ? 'En ligne' : 'À la maison',
              actions: [
                _tab('À LA MAISON', false, Icons.home),
                const SizedBox(width: 6),
                _tab('EN LIGNE', true, Icons.public),
                if (_online && me != null)
                  IconButton(
                    key: const ValueKey('tn-refresh'),
                    tooltip: 'Actualiser',
                    onPressed: _load,
                    icon: const Icon(Icons.refresh),
                  ),
              ],
            ),
            Expanded(
              child: SidePad(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                  child: ListenableBuilder(
                    listenable: _local,
                    builder: (context, _) => LayoutBuilder(
                      builder: (context, c) {
                        final listW = (c.maxWidth * .3).clamp(190.0, 300.0);
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                                width: listW,
                                child:
                                    _online ? _onlineList(me) : _localList()),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _online
                                    ? _onlinePreview(me)
                                    : _localPreview()),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tab(String label, bool online, IconData icon) {
    final on = _online == online;
    return TextButton.icon(
      key: ValueKey(online ? 'tn-tab-online' : 'tn-tab-local'),
      onPressed: () {
        setState(() => _online = online);
        if (online) _loadDetail();
      },
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        foregroundColor: on ? Colors.black : Tv.text,
        backgroundColor: on ? Tv.gold : Tv.panel2,
        side: BorderSide(color: on ? Tv.gold : Tv.line),
      ),
      icon: Icon(icon, size: 16),
      label:
          Text(label, style: Tv.title(14, color: on ? Colors.black : Tv.text)),
    );
  }

  /// Bouton CRÉER en tête de liste.
  Widget _createButton() => SizedBox(
        height: 40,
        child: FilledButton.icon(
          key: ValueKey(_online ? 'tn-new' : 'tn-new-local'),
          onPressed: _online ? (_me == null ? null : _create) : _createLocal,
          icon: const Icon(Icons.add, size: 19),
          label: const FittedBox(child: Text('CRÉER UN TOURNOI')),
        ),
      );

  // ─── À la maison ───

  Widget _localList() {
    final sel = _localSel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _createButton(),
        const SizedBox(height: 6),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final lt in _local.list)
                Builder(builder: (_) {
                  final t = lt.view();
                  return _ListItem(
                    key: ValueKey('tn-local-${lt.uid}'),
                    name: lt.name,
                    sub: '${lt.label} · ${plural(lt.players.length, 'joueur')}'
                        '${lt.isLeague ? ' · championnat' : ''}',
                    status: lt.winner == null ? 'EN COURS' : 'TERMINÉ',
                    statusColor: lt.winner == null ? Tv.gold : Tv.green,
                    mine: _myLocal(t) != null,
                    selected: lt == sel,
                    onTap: () => lt == sel
                        ? _openLocal(lt.uid)
                        : setState(() => _selLocal = lt.uid),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _localPreview() {
    final lt = _localSel;
    if (lt == null) {
      return _emptyPanel('Aucun tournoi à la maison pour l’instant.\n'
          'Crée le premier : il suffit de choisir le jeu et les joueurs.');
    }
    final t = lt.view();
    final mine = _myLocal(t);
    final next = mine ?? t.nextMatch;
    return _Preview(
      t: t,
      sub: '${t.label} · ${plural(t.players.length, 'joueur')}'
          '${lt.isLeague ? ' · championnat' : ''}',
      body: t.inLeague ? _LeagueTable(t: t) : null,
      strip: _MatchStrip(
        t: t,
        match: next,
        label: mine != null ? 'TON PROCHAIN MATCH' : 'PROCHAIN MATCH',
        playKey: mine != null ? 'tn-next-match' : 'tn-preview-play',
        onPlay: next == null ? null : () => _openLocal(lt.uid, play: true),
      ),
      onOpen: () => _openLocal(lt.uid),
    );
  }

  // ─── En ligne ───

  Widget _onlineList(PlayerProfile? me) {
    if (me == null) return _createButton();
    final l = _list;
    final sel = _onlineSel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _createButton(),
        const SizedBox(height: 6),
        if (_error != null && l != null)
          Text(_error!, style: Tv.label(12, color: Tv.red)),
        Expanded(
          child: l == null
              ? const SizedBox()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    children: [
                      for (final t in l)
                        _ListItem(
                          key: ValueKey('tn-card-${t.id}'),
                          name: t.name,
                          sub: [
                            t.label,
                            if (t.status == 'open')
                              '${t.count}/${t.size} inscrits'
                            else
                              '${t.size} places',
                            if (t.owner != null) 'par ${t.owner!.name}',
                          ].join(' · '),
                          status: switch (t.status) {
                            'open' => 'INSCRIPTIONS',
                            'running' => 'EN COURS',
                            _ => 'TERMINÉ',
                          },
                          statusColor: switch (t.status) {
                            'open' => Tv.ice,
                            'running' => Tv.gold,
                            _ => Tv.green,
                          },
                          mine: t.joined && t.status != 'done',
                          mineText: t.status == 'open' ? 'INSCRIT' : null,
                          selected: t == sel,
                          onTap: () {
                            if (t == sel) {
                              _open(t.id);
                            } else {
                              setState(() => _selOnline = t.id);
                              _loadDetail();
                            }
                          },
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _onlinePreview(PlayerProfile? me) {
    if (me == null) {
      return _emptyPanel(
          'Crée ton profil (Joueurs) pour jouer les tournois en ligne.');
    }
    final l = _list;
    if (l == null) {
      return GlassBox(
        radius: 12,
        shadow: false,
        child: Center(
          child: _error == null
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, style: Tv.title(16, color: Tv.red)),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _load,
                      child: const Text('RÉESSAYER'),
                    ),
                  ],
                ),
        ),
      );
    }
    final s = _onlineSel;
    if (s == null) {
      return _emptyPanel('Aucun tournoi pour l\'instant : crée le premier !\n'
          'Les autres joueurs le trouveront ici pour s\'inscrire.');
    }
    final t = _details[s.id];
    if (t == null) {
      return const GlassBox(
          radius: 12,
          shadow: false,
          child: Center(child: CircularProgressIndicator()));
    }
    final mine = t.myMatch(me.id);
    final sub = '${t.label} · ${t.size} places'
        '${s.owner != null ? ' · par ${s.owner!.name}' : ''}';
    if (t.open) {
      return _Preview(
        t: t,
        sub: sub,
        onOpen: () => _open(t.id),
        body: _Registered(t: t),
      );
    }
    return _Preview(
      t: t,
      sub: sub,
      strip: _MatchStrip(
        t: t,
        match: mine ?? t.nextMatch,
        label: mine != null ? 'TON MATCH' : 'PROCHAIN MATCH',
        playKey: 'tn-preview-play',
        onPlay: mine == null ? null : () => _open(t.id, play: true),
      ),
      onOpen: () => _open(t.id),
    );
  }

  Widget _emptyPanel(String message) => GlassBox(
        radius: 12,
        shadow: false,
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.emoji_events_outlined, size: 44, color: Tv.gold),
              const SizedBox(height: 10),
              Text(message,
                  textAlign: TextAlign.center,
                  style: Tv.title(18, color: Tv.text)),
            ],
          ),
        ),
      );
}

/// Ligne de la liste des tournois (à gauche).
class _ListItem extends StatelessWidget {
  final String name, sub, status;
  final Color statusColor;
  final bool mine, selected;
  final String? mineText;
  final VoidCallback onTap;
  const _ListItem(
      {super.key,
      required this.name,
      required this.sub,
      required this.status,
      required this.statusColor,
      required this.mine,
      required this.selected,
      required this.onTap,
      this.mineText});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Tappable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
            decoration: Glass.deco(r: 10, shadow: false).copyWith(
                gradient: selected
                    ? LinearGradient(colors: [
                        Tv.gold.withValues(alpha: .32),
                        Tv.panel.withValues(alpha: .75),
                      ])
                    : null,
                border: Border.all(
                    color: selected ? Tv.gold : Tv.line,
                    width: selected ? 1.6 : 1)),
            foregroundDecoration: Glass.sheen(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(name.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Tv.title(16)),
                    ),
                    const SizedBox(width: 4),
                    _StatusChip(status, statusColor),
                  ],
                ),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: sub),
                    if (mine)
                      TextSpan(
                          text: ' · ${mineText ?? 'À TOI DE JOUER'}',
                          style: Tv.label(11, color: Tv.goldLight)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tv.label(11, color: Tv.muted),
                ),
              ],
            ),
          ),
        ),
      );
}

class _StatusChip extends StatelessWidget {
  final String text;
  final Color color;
  const _StatusChip(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color),
        ),
        child: Text(text, style: Tv.title(11, color: color)),
      );
}

/// Panneau de droite : nom, prochain match, tableau (ou inscrits).
/// Toucher le tableau ou OUVRIR ouvre la page du tournoi.
class _Preview extends StatelessWidget {
  final Tournament t;
  final String sub;
  final Widget? strip;
  final Widget? body;
  final VoidCallback onOpen;
  const _Preview(
      {required this.t,
      required this.sub,
      required this.onOpen,
      this.strip,
      this.body});

  @override
  Widget build(BuildContext context) => GlassBox(
        key: const ValueKey('tn-preview'),
        radius: 12,
        shadow: false,
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(t.name.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Tv.title(20)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Tv.label(12, color: Tv.muted)),
                ),
                TextButton.icon(
                  key: const ValueKey('tn-open'),
                  onPressed: onOpen,
                  style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: Tv.text),
                  icon: const Icon(Icons.account_tree_outlined, size: 17),
                  label: Text('TABLEAU', style: Tv.title(14)),
                ),
              ],
            ),
            if (strip != null) ...[strip!, const SizedBox(height: 6)],
            Expanded(
              child: body ??
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpen,
                    child: _Bracket(t: t, me: null, fit: true, compact: true),
                  ),
            ),
          ],
        ),
      );
}

/// Inscrits d'un tournoi en ligne ouvert (aperçu).
class _Registered extends StatelessWidget {
  final Tournament t;
  const _Registered({required this.t});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('INSCRITS ${t.players.length}/${t.size}',
              style: Tv.title(14, color: Tv.gold)),
          const SizedBox(height: 6),
          Expanded(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in t.players)
                    Container(
                      padding: const EdgeInsets.fromLTRB(4, 3, 10, 3),
                      decoration: Glass.deco(r: 8, shadow: false),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PlayerAvatar(
                              id: p.key,
                              name: p.name,
                              color: p.color,
                              size: 24),
                          const SizedBox(width: 6),
                          Text(p.name.toUpperCase(), style: Tv.title(15)),
                        ],
                      ),
                    ),
                  for (var i = t.players.length; i < t.size; i++)
                    Container(
                      width: 92,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Tv.line),
                      ),
                      child: Text('PLACE LIBRE', style: Tv.label(10)),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
}

/// Bandeau « prochain match » : A VS B + JOUER ; vainqueur à la fin.
class _MatchStrip extends StatelessWidget {
  final Tournament t;
  final TnMatch? match;
  final String label;
  final String playKey;
  final VoidCallback? onPlay;
  final bool big;
  const _MatchStrip(
      {required this.t,
      required this.match,
      required this.label,
      required this.playKey,
      this.onPlay,
      this.big = false});

  @override
  Widget build(BuildContext context) {
    final champion = t.player(t.winner);
    final m = match;
    final h = big ? 50.0 : 42.0;
    Widget who(TnPlayer? p, {bool right = false}) {
      final av = p == null
          ? const SizedBox()
          : PlayerAvatar(id: p.key, name: p.name, color: p.color, size: h - 16);
      final name = Flexible(
        child: Text(p?.name.toUpperCase() ?? 'À VENIR',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Tv.title(big ? 20 : 17)),
      );
      return Flexible(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: right
              ? [name, const SizedBox(width: 6), av]
              : [av, const SizedBox(width: 6), name],
        ),
      );
    }

    final List<Widget> content;
    if (champion != null) {
      content = [
        Icon(Icons.emoji_events, size: h * .6, color: Tv.goldLight),
        const SizedBox(width: 8),
        PlayerAvatar(
            id: champion.key,
            name: champion.name,
            color: champion.color,
            size: h - 14),
        const SizedBox(width: 8),
        Expanded(
          child: Text('${champion.name.toUpperCase()} REMPORTE LE TOURNOI',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Tv.title(big ? 20 : 17, color: Tv.goldLight)),
        ),
      ];
    } else if (m == null) {
      content = [
        Expanded(
            child: Text('EN ATTENTE DES AUTRES MATCHS',
                style: Tv.title(15, color: Tv.muted))),
      ];
    } else {
      content = [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: big ? 170 : 110),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Tv.label(11, color: Tv.goldLight)),
                Text(t.roundName(m.round).toUpperCase(),
                    style: Tv.title(13, color: Tv.text)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Row(
            children: [
              who(t.player(m.a)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text('VS', style: Tv.title(14, color: Tv.goldLight)),
              ),
              who(t.player(m.b), right: true),
            ],
          ),
        ),
        if (onPlay != null) ...[
          const SizedBox(width: 8),
          FilledButton.icon(
            key: ValueKey(playKey),
            onPressed: onPlay,
            style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 14)),
            icon: const Icon(Icons.play_arrow),
            label: Text('JOUER', style: Tv.title(17, color: Colors.black)),
          ),
        ],
      ];
    }
    return Container(
      height: h,
      padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Tv.gold),
        gradient: LinearGradient(colors: [
          Tv.gold.withValues(alpha: .28),
          Tv.panel.withValues(alpha: .7),
        ]),
      ),
      child: Row(children: content),
    );
  }
}

/// Un tournoi : inscriptions, puis tableau ; mon match à jouer en haut.
class TournamentPage extends StatefulWidget {
  final int id;

  /// Lancer tout de suite mon match (JOUER depuis la liste).
  final bool playMine;
  const TournamentPage({super.key, required this.id, this.playMine = false});

  /// Relecture du tournoi (faux en test : pas de minuterie).
  static bool poll = true;

  @override
  State<TournamentPage> createState() => _TournamentPageState();
}

class _TournamentPageState extends State<TournamentPage> {
  Tournament? _t;
  String? _error;
  bool _busy = false;
  Timer? _timer;

  PlayerProfile? get _me => OnlineService.instance.me;
  int? get _myId => _me?.id;

  @override
  void initState() {
    super.initState();
    _load();
    if (TournamentPage.poll) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final t = await TournamentApi.get(widget.id);
      PlayerStore.instance.ensureRatings(t.players.map((p) => p.key));
      MediaStore.instance.ensure(t.players.map((p) => p.key));
      // Pendant un match (partie ouverte par-dessus), la TV garde la partie :
      // le tableau revient dès que cette page est de nouveau au premier plan.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        TvLink.instance.pushTournament(t.toJson());
      }
      if (mounted) {
        setState(() {
          _t = t;
          _error = null;
        });
      }
      final me = _myId;
      if (widget.playMine && !_autoPlayed && me != null && mounted) {
        _autoPlayed = true;
        final m = t.myMatch(me);
        if (m != null) _play(m);
      }
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    }
  }

  bool _autoPlayed = false;

  Future<void> _run(Future<void> Function(String token) f) async {
    final me = _me;
    if (me == null || _busy) return;
    setState(() => _busy = true);
    try {
      await f(me.token);
      await _load();
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer le tournoi ?', style: Tv.title(22)),
        content: const Text('Le tableau et les résultats seront effacés.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ANNULER')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('SUPPRIMER')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final me = _me;
    if (me == null) return;
    try {
      await TournamentApi.delete(me.token, widget.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    }
  }

  /// Lance mon match : défi à l'adversaire, attente, partie.
  Future<void> _play(TnMatch m) async {
    final t = _t, me = _me;
    if (t == null || me == null) return;
    final opp = t.player(m.a == me.id ? m.b : m.a);
    if (opp == null) return;
    int id;
    try {
      id = await OnlineService.instance
          .challengeTournament(t.id, m.round, m.slot, opp.online);
    } catch (e) {
      if (mounted) _toast(context, _err(e));
      return;
    }
    if (!mounted) return;
    final game = {
      ...t.game,
      'players': [
        {'id': me.key, 'name': me.name, 'team': 0},
        {'id': opp.key, 'name': opp.name, 'team': 1},
      ],
      'actions': const [],
      'tn': {
        't': t.id,
        'r': m.round,
        's': m.slot,
        'name': t.name,
        'rounds': t.rounds
      },
    };
    await waitForAnswer(context, id, opp.online, game);
    _load();
  }

  /// Le créateur déclare un vainqueur (forfait).
  Future<void> _declare(TnMatch m) async {
    final t = _t;
    if (t == null) return;
    final a = t.player(m.a), b = t.player(m.b);
    if (a == null || b == null) return;
    final w = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Qui gagne ce match ?', style: Tv.title(22)),
        content: const Text(
            'Forfait, ou match joué hors de l\'appli. Le vainqueur passe au tour suivant.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ANNULER')),
          for (final p in [a, b])
            FilledButton(
                onPressed: () => Navigator.pop(ctx, p.id),
                child: Text(p.name.toUpperCase())),
        ],
      ),
    );
    if (w == null) return;
    await _run((token) => TournamentApi.setWinner(token, t.id, m, w));
  }

  @override
  Widget build(BuildContext context) => GameThemeScope(
      skin: GameSkins.tournament, child: Builder(builder: _menuBuild));

  Widget _menuBuild(BuildContext context) {
    final t = _t;
    final owner = t != null && t.owner == _myId;
    return _TournamentScaffold(
      title: t?.name ?? 'Tournoi',
      sub: t == null ? '' : '${t.label} · ${t.size} places · en ligne',
      dim: t != null && !t.open,
      actions: [
        if (owner)
          IconButton(
            tooltip: 'Supprimer le tournoi',
            onPressed: _delete,
            icon: const Icon(Icons.delete_outline),
          ),
      ],
      child: t == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!, style: Tv.title(16, color: Tv.red)))
          : t.open
              ? _registration(t, owner)
              : _bracketView(t, owner),
    );
  }

  // ─── Inscriptions ───

  Widget _registration(Tournament t, bool owner) {
    final me = _myId;
    final joined = t.players.any((p) => p.id == me);
    final full = t.players.length >= t.size;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 3,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            children: [
              TvSection('Inscrits ${t.players.length}/${t.size}',
                  padding: const EdgeInsets.only(bottom: 8)),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in t.players)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => openPlayerStats(context,
                          id: p.key, name: p.name, color: p.color),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                        decoration: Glass.deco(r: 10, shadow: false).copyWith(
                            border: Border.all(
                                color: p.id == t.owner ? Tv.gold : Tv.line)),
                        foregroundDecoration: Glass.sheen(10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PlayerAvatar(
                                id: p.key,
                                name: p.name,
                                color: p.color,
                                size: 34),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(p.name.toUpperCase(), style: Tv.title(17)),
                                RankChip(p.key, size: 10),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  for (var i = t.players.length; i < t.size; i++)
                    Container(
                      width: 120,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Tv.line),
                      ),
                      child: Text('PLACE LIBRE', style: Tv.label(11)),
                    ),
                ],
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('ÉLIMINATION DIRECTE · EN LIGNE',
                    style: Tv.title(15, color: Tv.gold)),
                const SizedBox(height: 6),
                Text(
                    owner
                        ? 'Les autres joueurs trouvent ton tournoi dans « Tournois ». '
                            'Lance-le quand tout le monde est inscrit.'
                        : 'Le créateur lance le tournoi quand tout le monde est inscrit. '
                            'Tes matchs se jouent ensuite en ligne, chez toi.',
                    style: Tv.label(12, color: Tv.text)),
                const Spacer(),
                if (owner)
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      key: const ValueKey('tn-start'),
                      onPressed: _busy || t.players.length < 2
                          ? null
                          : () => _run((tok) => TournamentApi.start(tok, t.id)),
                      icon: const Icon(Icons.play_arrow),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                            t.players.length < 2
                                ? 'IL FAUT 2 INSCRITS'
                                : 'LANCER LE TOURNOI',
                            style: Tv.title(20, color: Colors.black)),
                      ),
                    ),
                  )
                else if (joined)
                  OutlinedButton.icon(
                    key: const ValueKey('tn-leave'),
                    onPressed: _busy
                        ? null
                        : () => _run((tok) => TournamentApi.leave(tok, t.id)),
                    icon: const Icon(Icons.logout),
                    label: const Text('ME DÉSINSCRIRE'),
                  )
                else
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      key: const ValueKey('tn-join'),
                      onPressed: _busy || full
                          ? null
                          : () => _run((tok) => TournamentApi.join(tok, t.id)),
                      icon: const Icon(Icons.how_to_reg),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(full ? 'COMPLET' : 'M\'INSCRIRE',
                            style: Tv.title(20, color: Colors.black)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ─── Tableau ───

  Widget _bracketView(Tournament t, bool owner) {
    final me = _myId;
    final mine = me == null ? null : t.myMatch(me);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
            child: _Bracket(
              t: t,
              me: me,
              onMatch: owner ? _declare : null,
            ),
          ),
        ),
        _MatchStrip(
          t: t,
          match: mine ?? t.nextMatch,
          label: mine != null ? 'TON MATCH' : 'PROCHAIN MATCH',
          playKey: 'tn-play',
          big: true,
          onPlay: mine == null || _busy ? null : () => _play(mine),
        ),
      ],
    );
  }
}

/// Page d'un tournoi : bandeau (retour, accueil, nom), fond assombri pour
/// bien lire le tableau, contenu avec les marges de l'encoche.
class _TournamentScaffold extends StatelessWidget {
  final String title, sub;
  final List<Widget> actions;
  final bool dim;
  final Widget child;
  const _TournamentScaffold(
      {required this.title,
      required this.sub,
      required this.child,
      this.actions = const [],
      this.dim = true});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          color: Colors.black.withValues(alpha: dim ? .62 : .3),
          child: SafeArea(
            left: false,
            right: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SetupBand(title: title, sub: sub, actions: actions),
                Expanded(
                  child: SidePad(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                      child: child,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _Banner extends StatelessWidget {
  final Color color;
  final Widget child;
  const _Banner({required this.color, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color),
        ),
        child: child,
      );
}

/// Tableau « arbre ajusté » (maquette choisie par foclabroc) : une colonne
/// par tour + la case du vainqueur au bout, le tout calculé pour tenir dans
/// la place donnée (cases plus petites à 16 joueurs). Trop serré sur un
/// téléphone (cases < 34 px) : défilement vertical ; [fit] (TV, aperçu) :
/// on dessine plus grand puis on réduit le tout.
class _Bracket extends StatelessWidget {
  final Tournament t;
  final int? me;
  final void Function(TnMatch)? onMatch;

  /// Tout faire tenir (TV, aperçu de la liste) : jamais de défilement.
  final bool fit;

  /// Aperçu : sans la case du vainqueur.
  final bool compact;

  /// Match mis en avant (prochain match à la maison).
  final TnMatch? highlight;
  const _Bracket(
      {required this.t,
      required this.me,
      this.onMatch,
      this.fit = false,
      this.compact = false,
      this.highlight});

  /// Hauteur minimale d'une case (plus petite à 16 joueurs pour que tout
  /// tienne sur un téléphone).
  static double minCard(int first) => first >= 8 ? 26 : 34;

  @override
  Widget build(BuildContext context) {
    final first = t.round(1).length;
    final cols = t.rounds + (compact ? 0 : 1);
    return LayoutBuilder(builder: (context, c) {
      var w = c.maxWidth, h = c.maxHeight;
      const headH = 20.0;
      // hauteur minimale pour des cases lisibles
      final minH = minCard(first);
      final gapY = first >= 8 ? 4.0 : 8.0;
      final needH = headH + first * (minH + gapY);
      var scroll = false;
      if (h < needH) {
        if (fit) {
          // on dessine dans une boîte plus grande, réduite ensuite
          w = w * needH / h;
          h = needH;
        } else {
          scroll = true;
          h = needH;
        }
      }
      final gapX = (w * .045).clamp(16.0, 44.0);
      final cardW = ((w - (cols - 1) * gapX) / cols).clamp(80.0, 260.0);
      final unit = (h - headH) / first;
      final cardH = (unit - gapY).clamp(minH, 84.0);
      final totalW = cols * cardW + (cols - 1) * gapX;
      final g = _Geo(cardW, cardH, gapX, headH, unit);
      final box = SizedBox(
        width: totalW,
        height: h,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _LinesPainter(t, g, !compact)),
            ),
            for (var r = 1; r <= t.rounds; r++) ...[
              Positioned(
                left: g.x(r),
                top: 0,
                width: cardW,
                height: headH,
                child: Center(
                  child: FittedBox(
                    child: Text(t.roundName(r).toUpperCase(),
                        style: Tv.title(13, color: Tv.goldLight)),
                  ),
                ),
              ),
              for (final m in t.round(r))
                Positioned(
                  left: g.x(r),
                  top: g.y(r, m.slot) - cardH / 2,
                  width: cardW,
                  height: cardH,
                  child: _MatchCard(
                    t: t,
                    m: m,
                    me: me,
                    lit: highlight != null &&
                        highlight!.round == m.round &&
                        highlight!.slot == m.slot,
                    onTap: onMatch != null && m.playable
                        ? () => onMatch!(m)
                        : null,
                  ),
                ),
            ],
            if (!compact) ...[
              Positioned(
                left: g.x(t.rounds + 1),
                top: 0,
                width: cardW,
                height: headH,
                child: Center(
                  child: FittedBox(
                    child: Text('VAINQUEUR',
                        style: Tv.title(13, color: Tv.goldLight)),
                  ),
                ),
              ),
              Positioned(
                left: g.x(t.rounds + 1),
                top: g.y(t.rounds, 0) - (cardH + 30) / 2,
                width: cardW,
                height: cardH + 30,
                child: _ChampionBox(player: t.player(t.winner)),
              ),
            ],
          ],
        ),
      );
      if (fit) {
        return Center(child: FittedBox(fit: BoxFit.contain, child: box));
      }
      if (scroll) {
        return SingleChildScrollView(child: Center(child: box));
      }
      return Center(child: box);
    });
  }
}

/// Positions du tableau.
class _Geo {
  final double cardW, cardH, gapX, headH, unit;
  const _Geo(this.cardW, this.cardH, this.gapX, this.headH, this.unit);
  double x(int r) => (r - 1) * (cardW + gapX);
  double y(int r, int slot) => headH + (slot + 0.5) * unit * (1 << (r - 1));
}

class _LinesPainter extends CustomPainter {
  final Tournament t;
  final _Geo g;
  final bool champion;
  _LinesPainter(this.t, this.g, this.champion);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.32)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    final lit = Paint()
      ..color = Tv.gold
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;
    for (var r = 1; r < t.rounds; r++) {
      for (final m in t.round(r)) {
        final y = g.y(r, m.slot);
        final ny = g.y(r + 1, m.slot ~/ 2);
        final x0 = g.x(r) + g.cardW;
        final path = Path()
          ..moveTo(x0, y)
          ..lineTo(x0 + g.gapX / 2, y)
          ..lineTo(x0 + g.gapX / 2, ny)
          ..lineTo(x0 + g.gapX, ny);
        canvas.drawPath(path, m.winner != null ? lit : p);
      }
    }
    if (champion) {
      final y = g.y(t.rounds, 0);
      final x0 = g.x(t.rounds) + g.cardW;
      canvas.drawLine(
          Offset(x0, y), Offset(x0 + g.gapX, y), t.winner != null ? lit : p);
    }
  }

  @override
  bool shouldRepaint(_LinesPainter o) => true;
}

/// Case du vainqueur, au bout du tableau.
class _ChampionBox extends StatelessWidget {
  final TnPlayer? player;
  const _ChampionBox({required this.player});

  @override
  Widget build(BuildContext context) {
    final p = player;
    return Container(
      key: const ValueKey('tn-champion'),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Tv.gold, width: p != null ? 2 : 1),
        gradient: RadialGradient(
          center: const Alignment(0, -.4),
          radius: 1.1,
          colors: [
            Tv.gold.withValues(alpha: p != null ? .5 : .3),
            const Color(0xD914120A),
          ],
        ),
        boxShadow: p == null
            ? null
            : [
                BoxShadow(color: Tv.gold.withValues(alpha: .45), blurRadius: 16)
              ],
      ),
      child: FittedBox(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.emoji_events, size: 30, color: Tv.goldLight),
            if (p == null)
              Text('À VENIR', style: Tv.title(15, color: Tv.muted))
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PlayerAvatar(
                      id: p.key, name: p.name, color: p.color, size: 22),
                  const SizedBox(width: 6),
                  Text(p.name.toUpperCase(),
                      style: Tv.title(17, color: Tv.goldLight)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  final Tournament t;
  final TnMatch m;
  final int? me;
  final bool lit;
  final VoidCallback? onTap;
  const _MatchCard(
      {required this.t,
      required this.m,
      required this.me,
      this.lit = false,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    final mine = m.playable && (m.a == me || m.b == me);
    final glow = lit || mine;
    return LayoutBuilder(builder: (context, c) {
      final lineH = (c.maxHeight - 2) / 2;
      final av = (lineH - 6).clamp(12.0, 30.0);
      Widget line(int? id, {bool byeLine = false}) {
        final p = t.player(id);
        final won = id != null && m.winner == id;
        final lost = m.winner != null && id != null && !won;
        return Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: won
                ? BoxDecoration(
                    gradient: LinearGradient(colors: [
                    Tv.gold.withValues(alpha: .28),
                    Colors.transparent
                  ]))
                : null,
            child: Opacity(
              opacity: lost ? 0.42 : 1,
              child: Row(
                children: [
                  if (p != null)
                    PlayerAvatar(
                        id: p.key, name: p.name, color: p.color, size: av)
                  else
                    SizedBox(width: av),
                  const SizedBox(width: 5),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                          p?.name.toUpperCase() ??
                              (byeLine ? 'EXEMPT' : 'À VENIR'),
                          style: Tv.title((lineH * .62).clamp(11.0, 22.0),
                              color: won
                                  ? Tv.goldLight
                                  : p == null
                                      ? Tv.muted
                                      : Tv.text)),
                    ),
                  ),
                  if (won)
                    Icon(m.forfeit ? Icons.flag : Icons.check_circle,
                        size: (lineH * .55).clamp(11.0, 16.0), color: Tv.gold),
                ],
              ),
            ),
          ),
        );
      }

      return InkWell(
        key: ValueKey('tn-match-${m.round}-${m.slot}'),
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: Glass.deco(r: 8, shadow: false).copyWith(
              border: Border.all(
                  color: glow
                      ? Tv.gold
                      : m.winner != null
                          ? Tv.gold.withValues(alpha: 0.55)
                          : Tv.line,
                  width: glow ? 2 : 1),
              boxShadow: glow
                  ? [
                      BoxShadow(
                          color: Tv.gold.withValues(alpha: .45), blurRadius: 12)
                    ]
                  : null),
          foregroundDecoration: Glass.sheen(8),
          child: Column(
            children: [
              line(m.a),
              Divider(height: 1, color: Tv.line),
              line(m.b, byeLine: m.bye),
            ],
          ),
        ),
      );
    });
  }
}

/// Tournoi à la maison : tableau, prochain match à jouer sur cette cible,
/// vainqueur déclaré à la main si besoin. Le tableau s'affiche sur la TV
/// entre les matchs.
class LocalTournamentPage extends StatefulWidget {
  final String uid;

  /// Partie coupée à reprendre tout de suite : (partie, tour, emplacement).
  final (DartsGame, int, int)? resume;

  /// Lancer tout de suite le prochain match (JOUER depuis la liste).
  final bool playNext;
  const LocalTournamentPage(
      {super.key, required this.uid, this.resume, this.playNext = false});

  @override
  State<LocalTournamentPage> createState() => _LocalTournamentPageState();
}

class _LocalTournamentPageState extends State<LocalTournamentPage> {
  final store = LocalTournamentStore.instance;

  LocalTournament? get _lt => store.byUid(widget.uid);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pushTv();
      final r = widget.resume;
      final lt = _lt;
      if (widget.playNext && r == null && lt != null) {
        final next = lt.view().nextMatch;
        if (next != null) _play(next);
        return;
      }
      if (r == null || lt == null) return;
      final (game, round, slot) = r;
      final m =
          lt.view().matches.where((m) => m.round == round && m.slot == slot);
      if (m.isNotEmpty && m.first.winner == null) _play(m.first, game: game);
    });
  }

  void _pushTv() {
    final lt = _lt;
    if (lt != null) TvLink.instance.pushTournament(lt.view().toJson());
  }

  Future<void> _play(TnMatch m, {DartsGame? game}) async {
    final lt = _lt;
    if (lt == null) return;
    game ??= gameFromJson(lt.gameFor(m));
    var tie = false;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GamePage(
          game: game,
          tournament: {'uid': widget.uid, 'r': m.round, 's': m.slot},
          nextMatch: lt.view().nextLine(m.round, m.slot),
          onTournamentEnd: (g) {
            if (g.winners.length != 1) {
              tie = true;
              return;
            }
            final key = g.players[g.winners.first].id;
            final no = lt.players.indexWhere((p) => p.id == key) + 1;
            // Medley : legs de chacun (classement du championnat)
            (int, int)? legs;
            if (g is MatchGame) {
              int legsOf(int? n) {
                if (n == null) return 0;
                final i =
                    g.players.indexWhere((p) => p.id == lt.playerNo(n).id);
                return i < 0 ? 0 : g.legWinsOf(i);
              }

              legs = (legsOf(m.a), legsOf(m.b));
            }
            if (no > 0) {
              lt.advance(m.round, m.slot, no, legs: legs);
              store.save();
            }
          },
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    _pushTv();
    if (tie) _toast(context, 'Égalité : rejouez ce match');
  }

  Future<void> _matchSheet(TnMatch m) async {
    final lt = _lt;
    if (lt == null) return;
    final t = lt.view();
    final a = t.player(m.a)!, b = t.player(m.b)!;
    await showAppSheet(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
                '${t.roundName(m.round)} · ${a.name.toUpperCase()} CONTRE ${b.name.toUpperCase()}',
                style: Tv.title(20)),
            const SizedBox(height: 12),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                key: const ValueKey('tn-local-play'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _play(m);
                },
                icon: const Icon(Icons.play_arrow),
                label: Text('JOUER CE MATCH',
                    style: Tv.title(20, color: Colors.black)),
              ),
            ),
            const SizedBox(height: 14),
            Text('OU DÉCLARER LE VAINQUEUR (FORFAIT)', style: Tv.label(12)),
            const SizedBox(height: 6),
            Row(
              children: [
                for (final p in [a, b]) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        lt.advance(m.round, m.slot, p.id, forfeit: true);
                        store.save();
                        Navigator.pop(ctx);
                        setState(() {});
                        _pushTv();
                      },
                      child: Text(p.name.toUpperCase(),
                          overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  if (p == a) const SizedBox(width: 10),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer le tournoi ?', style: Tv.title(22)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ANNULER')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('SUPPRIMER')),
        ],
      ),
    );
    if (ok != true) return;
    await store.remove(widget.uid);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => GameThemeScope(
      skin: GameSkins.tournament, child: Builder(builder: _menuBuild));

  Widget _menuBuild(BuildContext context) {
    final lt = _lt;
    if (lt == null) {
      return const Scaffold(body: Center(child: Text('Tournoi introuvable')));
    }
    final t = lt.view();
    final next = t.nextMatch;
    if (lt.isLeague && (t.inLeague || !_showFinals)) {
      return _leagueBuild(lt, t);
    }
    return _TournamentScaffold(
      title: t.name,
      sub: lt.isLeague
          ? '${t.label} · phase finale du championnat'
          : '${t.label} · ${plural(t.players.length, 'joueur')} · à la maison',
      actions: [
        if (lt.isLeague) ..._phaseTabs(),
        IconButton(
          tooltip: 'Supprimer le tournoi',
          onPressed: _delete,
          icon: const Icon(Icons.delete_outline),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
              child: _Bracket(
                  t: t, me: null, onMatch: _matchSheet, highlight: next),
            ),
          ),
          _MatchStrip(
            t: t,
            match: next,
            label: 'PROCHAIN MATCH',
            playKey: 'tn-play',
            big: true,
            onPlay: next == null ? null : () => _play(next),
          ),
        ],
      ),
    );
  }

  /// Championnat : classement à gauche, matchs par journée à droite.
  /// Après le championnat, onglets CLASSEMENT / PHASE FINALE.
  bool _showFinals = true;

  List<Widget> _phaseTabs() => [
        for (final (fin, label) in [
          (false, 'CLASSEMENT'),
          (true, 'PHASE FINALE')
        ])
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: TextButton(
              key: ValueKey(fin ? 'phase-finals' : 'phase-league'),
              onPressed: () => setState(() => _showFinals = fin),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                backgroundColor: _showFinals == fin ? Tv.gold : Tv.panel2,
                side: BorderSide(color: _showFinals == fin ? Tv.gold : Tv.line),
              ),
              child: Text(label,
                  style: Tv.title(13,
                      color: _showFinals == fin ? Colors.black : Tv.text)),
            ),
          ),
      ];

  Widget _leagueBuild(LocalTournament lt, Tournament t) {
    final next = t.nextMatch;
    final played = lt.league.where((m) => m['winner'] != null).length;
    // phase finale commencée : on regarde le classement final
    final view = lt.finalsStarted
        ? Tournament(
            local: true,
            id: 0,
            name: t.name,
            size: t.size,
            label: t.label,
            status: t.status,
            rounds: 0,
            owner: 0,
            winner: lt.finals == 0 ? t.winner : null,
            game: t.game,
            players: t.players,
            league: true,
            finals: lt.finals,
            standings: t.standings,
            matches: [
                for (final m in lt.league)
                  TnMatch(
                      round: LocalTournament.kLeagueRound + (m['d'] as int),
                      slot: m['s'] as int,
                      a: m['a'] as int,
                      b: m['b'] as int,
                      winner: m['winner'] as int?,
                      forfeit: m['forfeit'] == true,
                      legsA: m['la'] as int?,
                      legsB: m['lb'] as int?)
              ])
        : t;
    return _TournamentScaffold(
      title: t.name,
      sub: '${t.label} · championnat · $played/${lt.league.length} matchs',
      actions: [
        if (lt.finalsStarted) ..._phaseTabs(),
        IconButton(
          tooltip: 'Supprimer le tournoi',
          onPressed: _delete,
          icon: const Icon(Icons.delete_outline),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 11,
                  child: GlassBox(
                    radius: 12,
                    shadow: false,
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                    child: _LeagueTable(t: view),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 9,
                  child: _LeagueMatches(
                      t: view,
                      next: lt.finalsStarted ? null : next,
                      onTap: lt.finalsStarted ? null : _matchSheet),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          if (lt.finalsStarted && t.winner == null)
            _MatchStrip(
              t: t,
              match: next,
              label: 'PHASE FINALE',
              playKey: 'tn-play',
              big: true,
              onPlay: next == null
                  ? null
                  : () {
                      setState(() => _showFinals = true);
                      _play(next);
                    },
            )
          else
            _MatchStrip(
              t: t,
              match: next,
              label: 'PROCHAIN MATCH',
              playKey: 'tn-play',
              big: true,
              onPlay: next == null ? null : () => _play(next),
            ),
        ],
      ),
    );
  }
}

class _ChampionBanner extends StatelessWidget {
  final TnPlayer champion;
  final double size;
  const _ChampionBanner({required this.champion, this.size = 20});

  @override
  Widget build(BuildContext context) => _Banner(
        color: Tv.gold,
        child: Row(
          children: [
            Text('🏆', style: TextStyle(fontSize: size * 1.3)),
            const SizedBox(width: 10),
            PlayerAvatar(
                id: champion.key,
                name: champion.name,
                color: champion.color,
                size: size * 1.7),
            const SizedBox(width: 10),
            Expanded(
              child: Text('${champion.name.toUpperCase()} REMPORTE LE TOURNOI',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tv.title(size, color: Tv.goldLight)),
            ),
          ],
        ),
      );
}

/// Écran TV : tableau du tournoi en grand, prochain match ou vainqueur.
class TvTournamentView extends StatefulWidget {
  final Tournament tournament;
  const TvTournamentView({super.key, required this.tournament});

  @override
  State<TvTournamentView> createState() => _TvTournamentViewState();
}

class _TvTournamentViewState extends State<TvTournamentView> {
  @override
  void initState() {
    super.initState();
    _ensure();
  }

  @override
  void didUpdateWidget(TvTournamentView old) {
    super.didUpdateWidget(old);
    _ensure();
  }

  void _ensure() {
    final keys = widget.tournament.players.map((p) => p.key);
    MediaStore.instance.ensure(keys);
    PlayerStore.instance.ensureRatings(keys);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tournament;
    final next = t.nextMatch;
    final champion = t.player(t.winner);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.account_tree, color: Tv.gold, size: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Text(t.name.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tv.title(36, color: Tv.gold)),
              ),
              Text(t.label.toUpperCase(), style: Tv.title(20, color: Tv.text)),
            ],
          ),
          if (champion != null)
            _ChampionBanner(champion: champion, size: 28)
          else if (next != null)
            _Banner(
              color: Tv.green,
              child: Text(
                  'PROCHAIN MATCH (${t.roundName(next.round)}) : '
                  '${t.player(next.a)?.name.toUpperCase() ?? '?'} CONTRE '
                  '${t.player(next.b)?.name.toUpperCase() ?? '?'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tv.title(24)),
            ),
          const SizedBox(height: 6),
          Expanded(
              child: t.inLeague
                  ? _LeagueTable(t: t, scale: 1.4)
                  : _Bracket(t: t, me: null, fit: true)),
        ],
      ),
    );
  }
}

/// Classement d'un championnat (page, aperçu, TV) : rang, joueur, joués,
/// victoires, défaites, différence de legs, points. Les qualifiés pour la
/// phase finale ont un liseré or.
class _LeagueTable extends StatelessWidget {
  final Tournament t;
  final double scale;
  const _LeagueTable({required this.t, this.scale = 1});

  @override
  Widget build(BuildContext context) {
    final rows = t.standings;
    return LayoutBuilder(builder: (context, c) {
      // hauteur de ligne : tout tient si possible
      final note = t.finals > 0 && t.inLeague ? 18 * scale : 0.0;
      final lineH =
          ((c.maxHeight - 26 * scale - note) / math.max(rows.length, 1) - 2)
              .clamp(20.0 * scale, 44.0 * scale);
      final fs = (lineH * .52).clamp(11.0, 26.0);
      TextStyle st(Color col, {bool bold = false}) => Tv.title(fs, color: col)
          .copyWith(fontWeight: bold ? FontWeight.w800 : FontWeight.w700);
      Widget num(String v, {Color? col, bool bold = false, double w = 1}) =>
          SizedBox(
              width: 34 * scale * w,
              child: Text(v,
                  textAlign: TextAlign.center,
                  style: st(col ?? Tv.text, bold: bold)));
      final head = SizedBox(
        height: 24 * scale,
        child: Row(
          children: [
            SizedBox(width: 30 * scale),
            Expanded(
                child: Text('CLASSEMENT',
                    style: Tv.label(11 * scale, color: Tv.goldLight))),
            for (final h in ['J', 'V', 'D'])
              SizedBox(
                  width: 34 * scale,
                  child: Text(h,
                      textAlign: TextAlign.center,
                      style: Tv.label(11 * scale))),
            SizedBox(
                width: 44 * scale,
                child: Text('+/−',
                    textAlign: TextAlign.center, style: Tv.label(11 * scale))),
            SizedBox(
                width: 44 * scale,
                child: Text('PTS',
                    textAlign: TextAlign.center,
                    style: Tv.label(11 * scale, color: Tv.goldLight))),
          ],
        ),
      );
      final list = [
        for (final (i, r) in rows.indexed)
          Builder(builder: (_) {
            final p = t.player(r.no)!;
            final qualified = t.finals > 0 && i < t.finals;
            final champ = t.winner == r.no;
            return Container(
              key: ValueKey('league-row-${r.no}'),
              height: lineH,
              margin: const EdgeInsets.only(bottom: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                gradient: i == 0 || champ
                    ? LinearGradient(colors: [
                        Tv.gold.withValues(alpha: .3),
                        Colors.transparent
                      ])
                    : null,
                color: i == 0 ? null : Colors.white.withValues(alpha: .04),
                border: Border(
                    left: BorderSide(
                        color: qualified ? Tv.gold : Colors.transparent,
                        width: 3)),
              ),
              child: Row(
                children: [
                  SizedBox(
                      width: 27 * scale,
                      child: Text('${i + 1}',
                          textAlign: TextAlign.center,
                          style: st(i == 0 ? Tv.goldLight : Tv.muted,
                              bold: true))),
                  PlayerAvatar(
                      id: p.key, name: p.name, color: p.color, size: lineH - 8),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(p.name.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: st(Tv.text, bold: true)),
                  ),
                  if (champ)
                    Icon(Icons.emoji_events,
                        size: lineH * .6, color: Tv.goldLight),
                  num('${r.played}', col: Tv.muted),
                  num('${r.won}'),
                  num('${r.lost}', col: Tv.muted),
                  num(r.diff > 0 ? '+${r.diff}' : '${r.diff}',
                      col: Tv.muted, w: 44 / 34),
                  num('${r.points}', col: Tv.goldLight, bold: true, w: 44 / 34),
                ],
              ),
            );
          }),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          head,
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: list),
          ),
          if (t.finals > 0 && t.inLeague)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                  t.finals == 4
                      ? 'Les 4 premiers jouent les demi-finales (1-4, 2-3).'
                      : 'Les 2 premiers jouent la finale.',
                  style: Tv.label(11 * scale, color: Tv.goldLight)),
            ),
        ],
      );
    });
  }
}

/// Matchs du championnat, par journée ; le prochain en or, résultats
/// (legs ou ✔). Toucher un match à jouer = [onTap].
class _LeagueMatches extends StatelessWidget {
  final Tournament t;
  final TnMatch? next;
  final void Function(TnMatch)? onTap;
  const _LeagueMatches({required this.t, this.next, this.onTap});

  @override
  Widget build(BuildContext context) {
    final days = <int, List<TnMatch>>{};
    for (final m in t.matches.where((m) => m.isLeague)) {
      days.putIfAbsent(m.round, () => []).add(m);
    }
    Widget side(int? id, bool right, bool won, bool lost) {
      final p = t.player(id);
      final name = Flexible(
        child: Text(p?.name.toUpperCase() ?? '?',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: right ? TextAlign.right : TextAlign.left,
            style: Tv.title(14, color: won ? Tv.goldLight : Tv.text)),
      );
      final av = p == null
          ? const SizedBox()
          : PlayerAvatar(id: p.key, name: p.name, color: p.color, size: 20);
      return Expanded(
        child: Opacity(
          opacity: lost ? .45 : 1,
          child: Row(
            mainAxisAlignment:
                right ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: right
                ? [name, const SizedBox(width: 5), av]
                : [av, const SizedBox(width: 5), name],
          ),
        ),
      );
    }

    return ListView(
      key: const ValueKey('league-matches'),
      padding: EdgeInsets.zero,
      children: [
        for (final d in days.keys.toList()..sort()) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 3),
            child:
                Text(t.roundName(d), style: Tv.label(11, color: Tv.goldLight)),
          ),
          for (final m in days[d]!)
            Builder(builder: (_) {
              final isNext = next != null &&
                  next!.round == m.round &&
                  next!.slot == m.slot;
              final done = m.winner != null;
              final score = !done
                  ? 'VS'
                  : m.forfeit
                      ? 'F'
                      : '${m.legsA ?? (m.winner == m.a ? 1 : 0)}'
                          ' - ${m.legsB ?? (m.winner == m.b ? 1 : 0)}';
              return Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Tappable(
                  onTap: onTap != null && m.playable ? () => onTap!(m) : null,
                  child: Container(
                    key: ValueKey('league-match-${m.round}-${m.slot}'),
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: Glass.deco(r: 8, shadow: false).copyWith(
                        border: Border.all(
                            color: isNext ? Tv.gold : Tv.line,
                            width: isNext ? 2 : 1),
                        boxShadow: isNext
                            ? [
                                BoxShadow(
                                    color: Tv.gold.withValues(alpha: .4),
                                    blurRadius: 10)
                              ]
                            : null),
                    child: Row(
                      children: [
                        side(m.a, false, done && m.winner == m.a,
                            done && m.winner != m.a),
                        SizedBox(
                          width: 46,
                          child: Text(score,
                              textAlign: TextAlign.center,
                              style: Tv.title(14,
                                  color: done ? Tv.goldLight : Tv.muted)),
                        ),
                        side(m.b, true, done && m.winner == m.b,
                            done && m.winner != m.b),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ],
    );
  }
}
