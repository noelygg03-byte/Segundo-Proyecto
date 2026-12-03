import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Fondo del inicio de sesión con la noria girando.
///
/// La ilustración original lleva la noria pintada; aquí se usa una copia
/// en la que se ha borrado y se dibuja encima una noria animada en el
/// mismo sitio. Las cabinas cuelgan siempre derechas y los toldos que hay
/// delante la siguen tapando.
class FerrisWheelBackground extends StatefulWidget {
  const FerrisWheelBackground({required this.alignment, super.key});

  /// Misma alineación que tendría la imagen con [BoxFit.cover].
  final Alignment alignment;

  static const asset =
      'assets/images/Festival de Barrio en el parque - sin noria.png';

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
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          FerrisWheelBackground.asset,
          fit: BoxFit.cover,
          alignment: widget.alignment,
        ),
        RepaintBoundary(
          child: CustomPaint(
            painter: _FerrisWheelPainter(_spin, widget.alignment),
          ),
        ),
      ],
    );
  }
}

class _FerrisWheelPainter extends CustomPainter {
  _FerrisWheelPainter(this.turn, this.alignment) : super(repaint: turn);

  final Animation<double> turn;
  final Alignment alignment;

  // Medidas en píxeles de la ilustración original (1671 x 941).
  static const _imageSize = Size(1671, 941);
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
    // Reproduce el encuadre de BoxFit.cover para caer encima de la imagen.
    final scale = math.max(
      size.width / _imageSize.width,
      size.height / _imageSize.height,
    );
    final extra = Offset(
      size.width - _imageSize.width * scale,
      size.height - _imageSize.height * scale,
    );
    canvas.save();
    canvas.translate(
      extra.dx * (alignment.x + 1) / 2,
      extra.dy * (alignment.y + 1) / 2,
    );
    canvas.scale(scale);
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
      old.alignment != alignment || old.turn != turn;
}
