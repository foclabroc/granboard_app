import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Contenu « cuit » une seule fois en image, puis seulement déplacé,
/// agrandi, tourné ou fondu à chaque image de l'animation.
///
/// Sur une Android TV (petite puce graphique), redessiner à chaque image
/// un bandeau avec dégradés, ombres floues et grands textes saccade ;
/// poser une image déjà prête ne coûte presque rien. Le contenu est
/// redessiné seulement s'il change (photo arrivée…).
///
/// Ce qui déborde du contenu (ombre floue…) doit tenir dans [child] :
/// l'image s'arrête à ses bords (ajouter une marge).
class Baked extends StatefulWidget {
  final Widget child;
  final double opacity;

  /// Décalage en pixels de l'écran (logiques).
  final Offset offset;

  /// Agrandissement et rotation autour du centre.
  final double scale;
  final double angle;
  const Baked({
    super.key,
    required this.child,
    this.opacity = 1,
    this.offset = Offset.zero,
    this.scale = 1,
    this.angle = 0,
  });

  @override
  State<Baked> createState() => _BakedState();
}

class _BakedState extends State<Baked> {
  final _controller = SnapshotController(allowSnapshotting: true);
  late final _painter = _BakedPainter()..set(widget);

  @override
  void didUpdateWidget(Baked old) {
    super.didUpdateWidget(old);
    _painter.set(widget);
  }

  @override
  void dispose() {
    _controller.dispose();
    _painter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
        controller: _controller,
        // Si l'image ne peut pas être faite, dessin normal
        mode: SnapshotMode.permissive,
        painter: _painter,
        child: widget.child,
      );
}

class _BakedPainter extends SnapshotPainter {
  double _opacity = 1, _scale = 1, _angle = 0;
  Offset _offset = Offset.zero;

  void set(Baked w) {
    final o = w.opacity.clamp(0.0, 1.0);
    if (o == _opacity &&
        w.offset == _offset &&
        w.scale == _scale &&
        w.angle == _angle) {
      return;
    }
    _opacity = o;
    _offset = w.offset;
    _scale = w.scale;
    _angle = w.angle;
    notifyListeners();
  }

  void _transform(Canvas c, Offset offset, Size size) {
    final center = offset + size.center(Offset.zero) + _offset;
    c.translate(center.dx, center.dy);
    if (_angle != 0) c.rotate(_angle);
    if (_scale != 1) c.scale(_scale);
    c.translate(-size.width / 2, -size.height / 2);
  }

  @override
  void paintSnapshot(PaintingContext context, Offset offset, Size size,
      ui.Image image, Size sourceSize, double pixelRatio) {
    if (_opacity <= 0) return;
    final c = context.canvas;
    c.save();
    _transform(c, offset, size);
    c.drawImageRect(
      image,
      Offset.zero & sourceSize,
      Offset.zero & size,
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, _opacity)
        ..filterQuality = FilterQuality.low,
    );
    c.restore();
  }

  /// Sans image (mode permissif) : dessin normal, avec un calque pour le
  /// fondu.
  @override
  void paint(PaintingContext context, Offset offset, Size size,
      PaintingContextCallback painter) {
    if (_opacity <= 0) return;
    final m = Matrix4.identity();
    final center = size.center(Offset.zero) + _offset;
    m.translateByDouble(center.dx, center.dy, 0, 1);
    if (_angle != 0) m.rotateZ(_angle);
    if (_scale != 1) m.scaleByDouble(_scale, _scale, 1, 1);
    m.translateByDouble(-size.width / 2, -size.height / 2, 0, 1);
    context.pushTransform(true, offset, m, (ctx, o) {
      if (_opacity >= 1) {
        painter(ctx, o);
      } else {
        ctx.pushOpacity(o, (_opacity * 255).round(), painter);
      }
    });
  }

  @override
  bool shouldRepaint(_BakedPainter old) => old != this;
}
