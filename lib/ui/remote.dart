// Télécommande (box Android, Android TV) et clavier : un cadre lumineux
// montre l'élément choisi, les flèches passent d'un élément à l'autre
// (raccourcis par défaut de Flutter : flèches, OK / Entrée = activer,
// Retour = page précédente).
//
// Le cadre n'apparaît qu'en mode « touches » (FocusHighlightMode.traditional :
// dès qu'une touche est pressée) ; au toucher il disparaît.

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Zone qu'on touche du doigt ET qu'on choisit à la télécommande
/// (remplace un GestureDetector(onTap:) : il ne prend pas le focus).
class Tappable extends StatelessWidget {
  final VoidCallback? onTap;
  final Widget child;
  final HitTestBehavior? behavior;
  final bool autofocus;
  const Tappable(
      {super.key,
      required this.onTap,
      required this.child,
      this.behavior,
      this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    return FocusableActionDetector(
      enabled: tap != null,
      autofocus: autofocus,
      mouseCursor:
          tap == null ? MouseCursor.defer : SystemMouseCursors.click,
      actions: {
        if (tap != null)
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            tap();
            return null;
          }),
      },
      child: GestureDetector(behavior: behavior, onTap: tap, child: child),
    );
  }
}

/// Écran posé par-dessus (vidéo, victoire, intro) : OK, Entrée, Retour ou
/// Échap le fait passer comme un toucher.
class SkipKeys extends StatelessWidget {
  final VoidCallback onSkip;
  final Widget child;
  const SkipKeys({super.key, required this.onSkip, required this.child});

  static final _keys = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
    LogicalKeyboardKey.escape,
    LogicalKeyboardKey.goBack,
  };

  @override
  Widget build(BuildContext context) => Focus(
        autofocus: true,
        canRequestFocus: true,
        skipTraversal: true,
        onKeyEvent: (node, e) {
          if (e is KeyDownEvent && _keys.contains(e.logicalKey)) {
            onSkip();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: child,
      );
}

/// Cadre lumineux autour de l'élément choisi au clavier / à la télécommande,
/// posé une fois au-dessus de toute l'appli (MaterialApp.builder).
class FocusRingLayer extends StatefulWidget {
  final Widget child;
  const FocusRingLayer({super.key, required this.child});

  /// Désactivé dans les tests de rendu qui ne s'en servent pas.
  static bool enabled = true;

  @override
  State<FocusRingLayer> createState() => _FocusRingLayerState();
}

class _FocusRingLayerState extends State<FocusRingLayer>
    with SingleTickerProviderStateMixin {
  final _key = GlobalKey();
  late final Ticker _ticker = createTicker(_onTick);
  Duration _until = Duration.zero;
  Duration _now = Duration.zero;
  Rect? _rect;

  bool get _keys =>
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_poke);
    FocusManager.instance.addHighlightModeListener(_mode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_poke);
    FocusManager.instance.removeHighlightModeListener(_mode);
    _ticker.dispose();
    super.dispose();
  }

  void _mode(FocusHighlightMode m) => _poke();

  /// Recalcule la place du cadre pendant un moment (défilement, page qui
  /// arrive) puis s'arrête.
  void _poke() {
    if (!mounted || !FocusRingLayer.enabled) return;
    _until = _now + const Duration(milliseconds: 700);
    if (!_ticker.isActive) _ticker.start();
    _measure();
  }

  void _onTick(Duration t) {
    _now = t;
    _measure();
    if (t > _until) {
      _ticker.stop();
      _now = Duration.zero;
      _until = Duration.zero;
    }
  }

  void _measure() {
    Rect? r;
    final node = FocusManager.instance.primaryFocus;
    final layer = _key.currentContext?.findRenderObject();
    if (_keys && node != null && node is! FocusScopeNode && layer is RenderBox) {
      final ro = node.context?.findRenderObject();
      if (ro is RenderBox && ro.attached && ro.hasSize) {
        final tl = ro.localToGlobal(Offset.zero, ancestor: layer);
        final box = tl & ro.size;
        final screen = Offset.zero & layer.size;
        // Pas de cadre autour d'un écran entier (vidéo, victoire…)
        if (box.width * box.height < screen.width * screen.height * 0.8) {
          r = box.intersect(screen.inflate(-1));
          if (r.width <= 0 || r.height <= 0) r = null;
        }
      }
    }
    if (r != _rect) setState(() => _rect = r);
  }

  @override
  Widget build(BuildContext context) {
    final r = _rect;
    return NotificationListener<ScrollNotification>(
      onNotification: (_) {
        _poke();
        return false;
      },
      child: Stack(
        key: _key,
        children: [
          widget.child,
          if (r != null)
            Positioned.fromRect(
              rect: r.inflate(3),
              child: IgnorePointer(
                key: const Key('focus-ring'),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Tv.gold, width: 3),
                    boxShadow: [
                      BoxShadow(
                          color: Tv.gold.withValues(alpha: .55),
                          blurRadius: Perf.lite ? 0 : 12),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
