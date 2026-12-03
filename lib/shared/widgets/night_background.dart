import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Fondo "Noche de feria" del interior de la app: verde muy oscuro, dos
/// guirnaldas de bombillas y luces de farolillos desenfocadas.
///
/// Las bombillas parpadean y los farolillos flotan despacio. Todo va en un
/// ciclo cerrado (sin saltos) y se queda quieto si el sistema pide reducir
/// las animaciones.
class NightBackground extends StatefulWidget {
  const NightBackground({super.key});

  @override
  State<NightBackground> createState() => _NightBackgroundState();
}

class _NightBackgroundState extends State<NightBackground>
    with SingleTickerProviderStateMixin {
  // Un ciclo largo: las frecuencias del pintor son múltiplos enteros, así
  // que al volver a 0 todo encaja sin salto.
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _NightPainter(_clock),
      child: const SizedBox.expand(),
    ),
  );
}

class _NightPainter extends CustomPainter {
  _NightPainter(this.clock) : super(repaint: clock);

  final Animation<double> clock;

  static const _lights = [
    AppColors.mustard,
    AppColors.terracotta,
    Color(0xFFFFE3A3),
    Color(0xFFE0577A),
    Color(0xFF7FD1A6),
  ];

  /// Farolillos: posición, tamaño, color y ritmo fijos (siempre iguales).
  static final _bokeh = () {
    final random = math.Random(7);
    return [
      for (var i = 0; i < 34; i++)
        (
          x: random.nextDouble(),
          y: random.nextDouble(),
          radius: 6 + random.nextDouble() * 34,
          alpha: 0.06 + random.nextDouble() * 0.14,
          color: _lights[i % _lights.length],
          phase: random.nextDouble() * 2 * math.pi,
          speed: 1 + random.nextInt(3),
          drift: 8 + random.nextDouble() * 18,
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value * 2 * math.pi;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.nightTop,
            AppColors.nightMid,
            AppColors.nightBottom,
          ],
          stops: [0, 0.55, 1],
        ).createShader(rect),
    );

    // Resplandor cálido, como el del alumbrado a lo lejos; "respira" poco.
    for (final (center, radius, alpha, k) in [
      (Offset(size.width * 0.5, size.height * 0.18), 0.75, 0.16, 1),
      (Offset(size.width * 0.12, size.height * 0.85), 0.5, 0.08, 2),
      (Offset(size.width * 0.9, size.height * 0.7), 0.45, 0.07, 3),
    ]) {
      final r = size.longestSide * radius;
      final a = alpha * (0.8 + 0.2 * math.sin(t * k));
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = ui.Gradient.radial(center, r, [
            AppColors.mustard.withValues(alpha: a),
            AppColors.mustard.withValues(alpha: 0),
          ]),
      );
    }

    // Farolillos desenfocados que flotan en círculos pequeños y laten.
    for (final b in _bokeh) {
      final angle = t * b.speed + b.phase;
      final center = Offset(
        b.x * size.width + math.cos(angle) * b.drift,
        b.y * size.height + math.sin(angle) * b.drift * 0.6,
      );
      final pulse = 0.65 + 0.35 * math.sin(angle * 2);
      canvas.drawCircle(
        center,
        b.radius,
        Paint()
          ..color = b.color.withValues(alpha: b.alpha * pulse)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, b.radius * 0.6),
      );
    }

    // Dos guirnaldas de bombillas cruzando la pantalla.
    _garland(canvas, size, t, y: size.height * 0.34, sag: 46, seed: 1);
    _garland(canvas, size, t, y: size.height * 0.7, sag: 60, seed: 2);
  }

  void _garland(
    Canvas canvas,
    Size size,
    double t, {
    required double y,
    required double sag,
    required int seed,
  }) {
    // El cordel se mece un poco, como con brisa.
    final sway = math.sin(t * 2 + seed) * 6;
    final path = Path()
      ..moveTo(-20, y)
      ..quadraticBezierTo(
        size.width / 2 + sway * 3,
        y + sag * 2 + sway,
        size.width + 20,
        y,
      );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AppColors.twine.withValues(alpha: 0.35),
    );
    final metric = path.computeMetrics().first;
    final count = math.max(8, (size.width / 70).round());
    for (var i = 1; i < count; i++) {
      final at = metric.getTangentForOffset(metric.length * i / count)!;
      final color = _lights[(i + seed) % _lights.length];
      final bulb = at.position + const Offset(0, 5);
      // Parpadeo: cada bombilla a su ritmo, con una "ola" que recorre
      // la guirnalda.
      final wave = math.sin(t * (3 + (i + seed) % 3) - i * 0.8);
      final glow = 0.55 + 0.45 * wave;
      canvas.drawCircle(
        bulb,
        8 + 3 * glow,
        Paint()
          ..color = color.withValues(alpha: 0.12 + 0.2 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      canvas.drawCircle(
        bulb,
        2.6,
        Paint()..color = color.withValues(alpha: 0.5 + 0.45 * glow),
      );
    }
  }

  @override
  bool shouldRepaint(_NightPainter oldDelegate) => oldDelegate.clock != clock;
}

/// Hace que el texto y los iconos sin color propio se vean claros sobre
/// el fondo de noche. Las tarjetas (Material/Card) fijan su propio estilo,
/// así que su contenido no cambia.
class OnNight extends StatelessWidget {
  const OnNight({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
    style: const TextStyle(color: AppColors.onNight),
    child: IconTheme.merge(
      data: const IconThemeData(color: AppColors.onNight),
      child: child,
    ),
  );
}
