import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Fondo del inicio de sesión con la noria girando.
///
/// La ilustración original lleva la noria pintada; aquí se usa una copia
/// en la que se ha borrado y se dibuja encima una noria animada en el
/// mismo sitio. Las cabinas cuelgan siempre derechas y los toldos que hay
/// delante la siguen tapando.
///
/// La ilustración se ve siempre con su altura completa (nunca se cortan
/// los puestos ni el logo). En pantallas estrechas (móvil) se recortan los
/// lados; en pantallas más anchas que la imagen, los huecos laterales se
/// rellenan con un reflejo de los bordes, que continúa árboles y toldos.
class FerrisWheelBackground extends StatefulWidget {
  const FerrisWheelBackground({super.key});

  static const asset =
      'assets/images/Festival de Barrio en el parque - sin noria.png';

  /// Tamaño en píxeles de la ilustración.
  static const imageSize = Size(1671, 941);

  /// Píxeles de la ilustración que se pueden recortar en pantallas anchas
  /// sin perder nada importante: un poco de cielo por encima del banderín
  /// del logo y el camino de tierra bajo los puestos.
  static const _spareTop = 10.0;
  static const _spareBottom = 60.0;

  /// Dónde se dibuja la ilustración dentro de [viewport], centrada en
  /// horizontal. Llena la altura; si la pantalla es más ancha, se amplía
  /// un poco recortando solo cielo y camino, y lo que aún falte a los
  /// lados lo cubre el reflejo.
  static Rect imageRectFor(Size viewport) {
    final cover = math.max(
      viewport.width / imageSize.width,
      viewport.height / imageSize.height,
    );
    final maxZoom =
        viewport.height / (imageSize.height - _spareTop - _spareBottom);
    final scale = math.min(cover, maxZoom);
    final width = imageSize.width * scale;
    final height = imageSize.height * scale;
    final extra = height - viewport.height;
    return Rect.fromLTWH(
      (viewport.width - width) / 2,
      -extra * _spareTop / (_spareTop + _spareBottom),
      width,
      height,
    );
  }

  @override
  State<FerrisWheelBackground> createState() => _FerrisWheelBackgroundState();
}

class _FerrisWheelBackgroundState extends State<FerrisWheelBackground>
    with SingleTickerProviderStateMixin {
  /// Una vuelta completa cada 40 segundos: tranquila, de fondo.
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rect = FerrisWheelBackground.imageRectFor(constraints.biggest);
        Widget picture({bool mirrored = false}) => Transform.flip(
          flipX: mirrored,
          child: Image.asset(
            FerrisWheelBackground.asset,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
          ),
        );
        return ClipRect(
          child: Stack(
            children: [
              // Reflejos a los lados, solo si la pantalla es más ancha
              // que la ilustración.
              if (rect.left > 0) ...[
                Positioned.fromRect(
                  rect: rect.shift(Offset(-rect.width, 0)),
                  child: picture(mirrored: true),
                ),
                Positioned.fromRect(
                  rect: rect.shift(Offset(rect.width, 0)),
                  child: picture(mirrored: true),
                ),
              ],
              Positioned.fromRect(rect: rect, child: picture()),
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _FerrisWheelPainter(_spin, rect)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FerrisWheelPainter extends CustomPainter {
  _FerrisWheelPainter(this.turn, this.imageRect) : super(repaint: turn);

  final Animation<double> turn;

  /// Dónde está la ilustración en pantalla.
  final Rect imageRect;

  // Medidas en píxeles de la ilustración original.
  static const _imageSize = FerrisWheelBackground.imageSize;
  static const _hub = Offset(1300, 578);
  static const _radius = 102.0;
  static const _cabins = 12;
  static const _legs = [Offset(1247, 703), Offset(1353, 703)];

  static const _rimColor = Color(0xFFFE8607);
  static const _spokeColor = Color(0xFFF6990E);
  static const _cabinColor = Color(0xFFFBA31C);
  static const _cabinRoof = Color(0xFFF58A0A);
  static const _window = Color(0xFFFFD584);

  /// Zona tapada por los dos toldos que están delante de la noria.
  static Path _tents() {
    final right = Path()
      ..moveTo(1323, 684.6)
      ..lineTo(1800, 415)
      ..lineTo(1800, 1000)
      ..lineTo(1323, 1000)
      ..close();
    final left = Path()
      ..moveTo(1221, 686.5)
      ..lineTo(1221 + 400, 686.5 + 320)
      ..lineTo(1221 - 400, 686.5 + 320)
      ..close();
    return Path.combine(PathOperation.union, right, left);
  }

  static final Path _visible = Path.combine(
    PathOperation.difference,
    Path()..addRect(Offset.zero & _imageSize),
    _tents(),
  );

  @override
  void paint(Canvas canvas, Size size) {
    // Mismo encuadre que la ilustración, para caer justo encima.
    canvas.save();
    canvas.translate(imageRect.left, imageRect.top);
    canvas.scale(imageRect.width / _imageSize.width);
    canvas.clipPath(_visible);

    final legPaint = Paint()
      ..color = _spokeColor
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;
    for (final leg in _legs) {
      canvas.drawLine(_hub, leg, legPaint);
    }

    final angle = turn.value * 2 * math.pi;
    final spokePaint = Paint()
      ..color = _spokeColor
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    final pivots = <Offset>[];
    for (var i = 0; i < _cabins; i++) {
      final a = angle - math.pi / 2 + i * 2 * math.pi / _cabins;
      final p = _hub + Offset(math.cos(a), math.sin(a)) * _radius;
      pivots.add(p);
      canvas.drawLine(_hub, p, spokePaint);
    }
    canvas.drawCircle(
      _hub,
      _radius,
      Paint()
        ..color = _rimColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.8,
    );
    canvas.drawCircle(_hub, 15, Paint()..color = _rimColor);
    canvas.drawCircle(_hub, 6, Paint()..color = const Color(0xFFF07A05));

    for (final p in pivots) {
      _cabin(canvas, p);
    }
    canvas.restore();
  }

  /// Cabina colgada de [pivot]: siempre derecha, gire lo que gire la rueda.
  void _cabin(Canvas canvas, Offset pivot) {
    final body = RRect.fromRectAndCorners(
      Rect.fromLTWH(pivot.dx - 11, pivot.dy - 3, 22, 20),
      topLeft: const Radius.circular(3),
      topRight: const Radius.circular(3),
      bottomLeft: const Radius.circular(7),
      bottomRight: const Radius.circular(7),
    );
    canvas.drawRRect(body, Paint()..color = _cabinColor);
    final roof = RRect.fromRectAndRadius(
      Rect.fromLTWH(pivot.dx - 13, pivot.dy - 8, 26, 7),
      const Radius.circular(4),
    );
    canvas.drawRRect(roof, Paint()..color = _cabinRoof);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pivot.dx - 7.5, pivot.dy + 2, 15, 7),
        const Radius.circular(1.5),
      ),
      Paint()..color = _window,
    );
  }

  @override
  bool shouldRepaint(_FerrisWheelPainter old) =>
      old.imageRect != imageRect || old.turn != turn;
}
