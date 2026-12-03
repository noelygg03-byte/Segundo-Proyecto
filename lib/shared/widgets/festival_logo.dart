import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Logo de la app: una carpa de feria a rayas dentro de una insignia verde,
/// con un banderín en lo alto. Si se pasa [wave], el banderín ondea.
class FestivalLogo extends StatelessWidget {
  const FestivalLogo({this.size = 120, this.wave, super.key});

  final double size;
  final Animation<double>? wave;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Logo de Festival de Barrio',
    image: true,
    child: CustomPaint(
      size: Size.square(size),
      painter: FestivalLogoPainter(wave: wave ?? kAlwaysDismissedAnimation),
    ),
  );
}

class FestivalLogoPainter extends CustomPainter {
  FestivalLogoPainter({required this.wave}) : super(repaint: wave);

  final Animation<double> wave;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final c = Offset(w / 2, w / 2);

    // Insignia con degradado y aro interior.
    final badgeRect = Rect.fromCircle(center: c, radius: w / 2);
    canvas.drawCircle(
      c,
      w / 2,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.45),
          radius: 1.05,
          colors: [AppColors.greenLight, AppColors.green, AppColors.greenDeep],
          stops: [0, 0.55, 1],
        ).createShader(badgeRect),
    );
    canvas.drawCircle(
      c,
      w / 2 - w * 0.045,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.012
        ..color = Colors.white.withValues(alpha: 0.35),
    );

    // Sombra en el suelo.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(c.dx, w * 0.755),
        width: w * 0.64,
        height: w * 0.06,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.2),
    );

    // Cuerpo de la carpa con rayas verticales.
    final body = Rect.fromLTRB(w * 0.28, w * 0.48, w * 0.72, w * 0.75);
    canvas.drawRect(body, Paint()..color = AppColors.paper);
    final stripe = body.width / 6;
    for (var k = 1; k < 6; k += 2) {
      canvas.drawRect(
        Rect.fromLTWH(body.left + k * stripe, body.top, stripe, body.height),
        Paint()..color = AppColors.flagRed.withValues(alpha: 0.85),
      );
    }

    // Puerta en arco.
    final door = Path()
      ..moveTo(c.dx - w * 0.075, w * 0.75)
      ..lineTo(c.dx - w * 0.075, w * 0.625)
      ..quadraticBezierTo(c.dx - w * 0.075, w * 0.56, c.dx, w * 0.555)
      ..quadraticBezierTo(
        c.dx + w * 0.075,
        w * 0.56,
        c.dx + w * 0.075,
        w * 0.625,
      )
      ..lineTo(c.dx + w * 0.075, w * 0.75)
      ..close();
    canvas.drawPath(
      door,
      Paint()..color = AppColors.ink.withValues(alpha: 0.88),
    );

    // Tejado en gajos alternos.
    final apex = Offset(c.dx, w * 0.2);
    final x0 = w * 0.2;
    final x1 = w * 0.8;
    final by = w * 0.5;
    const segments = 6;
    final seg = (x1 - x0) / segments;
    for (var k = 0; k < segments; k++) {
      final wedge = Path()
        ..moveTo(apex.dx, apex.dy)
        ..lineTo(x0 + k * seg, by)
        ..lineTo(x0 + (k + 1) * seg, by)
        ..close();
      canvas.drawPath(
        wedge,
        Paint()..color = k.isEven ? AppColors.flagRed : AppColors.paper,
      );
    }

    // Faldón festoneado bajo el tejado (colores invertidos).
    for (var k = 0; k < segments; k++) {
      final rect = Rect.fromCircle(
        center: Offset(x0 + (k + 0.5) * seg, by),
        radius: seg / 2,
      );
      canvas.drawArc(
        rect,
        0,
        math.pi,
        true,
        Paint()..color = k.isEven ? AppColors.paper : AppColors.flagRed,
      );
    }

    // Mástil y banderín.
    final poleTop = Offset(c.dx, w * 0.09);
    canvas.drawLine(
      apex,
      poleTop,
      Paint()
        ..color = AppColors.paper
        ..strokeWidth = w * 0.016
        ..strokeCap = StrokeCap.round,
    );
    final flutter = math.sin(wave.value * 2 * math.pi) * w * 0.014;
    final pennant = Path()
      ..moveTo(poleTop.dx, poleTop.dy)
      ..quadraticBezierTo(
        poleTop.dx + w * 0.07,
        poleTop.dy + w * 0.005 + flutter,
        poleTop.dx + w * 0.14,
        poleTop.dy + w * 0.035 + flutter * 1.4,
      )
      ..quadraticBezierTo(
        poleTop.dx + w * 0.07,
        poleTop.dy + w * 0.055 + flutter,
        poleTop.dx,
        poleTop.dy + w * 0.07,
      )
      ..close();
    canvas.drawPath(pennant, Paint()..color = AppColors.flagYellow);
    canvas.drawCircle(apex, w * 0.02, Paint()..color = AppColors.flagYellow);
  }

  @override
  bool shouldRepaint(covariant FestivalLogoPainter old) => old.wave != wave;
}
