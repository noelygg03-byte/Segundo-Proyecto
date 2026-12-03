import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Guirnalda de banderitas colgada de un cordel.
///
/// [reveal] va de 0 a 1: primero se tiende el cordel y después caen las
/// banderitas una a una. Si es null, la guirnalda aparece completa.
/// Las banderitas se balancean suavemente ([swayCycles] veces, o sin fin).
class AnimatedBunting extends StatefulWidget {
  const AnimatedBunting({
    this.reveal,
    this.flagCount = 9,
    this.height = 80,
    this.sag = 0.6,
    this.opacity = 1,
    this.colors = AppColors.festiveFlags,
    this.phase = 0,
    this.swayCycles,
    super.key,
  });

  final Animation<double>? reveal;
  final int flagCount;
  final double height;

  /// Cuánto se descuelga el cordel (0 = recto, 1 = máximo).
  final double sag;
  final double opacity;
  final List<Color> colors;

  /// Desfase del color inicial, para que dos guirnaldas no coincidan.
  final int phase;

  /// Número de balanceos antes de quedarse quietas; null = sin fin.
  final int? swayCycles;

  @override
  State<AnimatedBunting> createState() => _AnimatedBuntingState();
}

class _AnimatedBuntingState extends State<AnimatedBunting>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sway = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );

  bool _swayStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sway.stop();
    } else if (!_swayStarted) {
      // Solo se arranca una vez: abrir el teclado también cambia
      // MediaQuery y no debe reiniciar el balanceo.
      _swayStarted = true;
      _sway.repeat(count: widget.swayCycles);
    }
  }

  @override
  void dispose() {
    _sway.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.height,
    width: double.infinity,
    child: RepaintBoundary(
      child: CustomPaint(
        painter: BuntingPainter(
          reveal: widget.reveal ?? kAlwaysCompleteAnimation,
          sway: _sway,
          flagCount: widget.flagCount,
          sag: widget.sag,
          opacity: widget.opacity,
          colors: widget.colors,
          phase: widget.phase,
        ),
      ),
    ),
  );
}

class BuntingPainter extends CustomPainter {
  BuntingPainter({
    required this.reveal,
    required this.sway,
    required this.flagCount,
    required this.sag,
    required this.opacity,
    required this.colors,
    required this.phase,
  }) : super(repaint: Listenable.merge([reveal, sway]));

  final Animation<double> reveal;
  final Animation<double> sway;
  final int flagCount;
  final double sag;
  final double opacity;
  final List<Color> colors;
  final int phase;

  static const _top = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final r = reveal.value.clamp(0.0, 1.0);
    final spacing = size.width / flagCount;
    final flagW = math.min(spacing * 0.74, size.height * 0.5);
    final flagH = flagW * 1.12;
    final sagPx = math.max(0.0, size.height - flagH - _top - 4) * sag;

    // Curva cuadrática del cordel (sobresale un poco por los lados).
    final p0 = Offset(-6, _top);
    final p1 = Offset(size.width / 2, _top + sagPx * 2);
    final p2 = Offset(size.width + 6, _top);
    Offset point(double t) {
      final u = 1 - t;
      return p0 * (u * u) + p1 * (2 * u * t) + p2 * (t * t);
    }

    Offset tangent(double t) => (p1 - p0) * (2 * (1 - t)) + (p2 - p1) * (2 * t);

    // Banderitas: caen escalonadas con un pequeño rebote.
    for (var i = 0; i < flagCount; i++) {
      final start = 0.22 + 0.5 * i / flagCount;
      final local = ((r - start) / 0.28).clamp(0.0, 1.0);
      if (local == 0) continue;
      final drop = Curves.easeOutBack.transform(local);
      final alpha = Curves.easeOut.transform(local) * opacity;

      final t = (i + 0.5) / flagCount;
      final anchor = point(t);
      final d = tangent(t);
      final swing =
          math.sin(sway.value * 2 * math.pi + i * 0.9) * 0.075 * local;

      canvas.save();
      canvas.translate(anchor.dx, anchor.dy - (1 - drop) * flagH * 1.4);
      canvas.rotate(math.atan2(d.dy, d.dx) + swing);
      _paintFlag(
        canvas,
        flagW,
        flagH,
        colors[(i + phase) % colors.length],
        alpha,
      );
      canvas.restore();
    }

    // Cordel: se dibuja encima para que parezca que las banderitas
    // están cosidas a él.
    final stringT = Curves.easeInOut.transform((r / 0.32).clamp(0.0, 1.0));
    if (stringT > 0) {
      final path = Path()..moveTo(p0.dx, p0.dy);
      const steps = 48;
      for (var s = 1; s <= steps; s++) {
        final o = point(stringT * s / steps);
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.twine.withValues(alpha: opacity)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }
  }

  void _paintFlag(
    Canvas canvas,
    double w,
    double h,
    Color color,
    double alpha,
  ) {
    // Lados ligeramente curvos para que parezca tela y no un triángulo.
    final flag = Path()
      ..moveTo(-w / 2, 0)
      ..lineTo(w / 2, 0)
      ..quadraticBezierTo(w * 0.22, h * 0.52, 0, h)
      ..quadraticBezierTo(-w * 0.22, h * 0.52, -w / 2, 0)
      ..close();
    canvas.drawPath(flag, Paint()..color = color.withValues(alpha: alpha));

    // Pliegue: la mitad derecha un poco más oscura.
    final fold = Path()
      ..moveTo(0, 0)
      ..lineTo(w / 2, 0)
      ..quadraticBezierTo(w * 0.22, h * 0.52, 0, h)
      ..close();
    canvas.drawPath(
      fold,
      Paint()..color = Colors.black.withValues(alpha: 0.08 * alpha),
    );

    // Dobladillo cosido arriba.
    canvas.drawLine(
      Offset(-w * 0.42, 2.6),
      Offset(w * 0.42, 2.6),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.4 * alpha)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant BuntingPainter old) =>
      old.reveal != reveal ||
      old.sway != sway ||
      old.flagCount != flagCount ||
      old.sag != sag ||
      old.opacity != opacity ||
      old.colors != colors ||
      old.phase != phase;
}
