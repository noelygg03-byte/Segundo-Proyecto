import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import 'bunting.dart';

/// Estado vacío (o de error) con una pequeña ilustración dibujada: una
/// mancha de color, una guirnalda que cae, una tarjeta flotante con el
/// icono y unos destellos. Con [problem] usa colores apagados.
class EmptyState extends StatefulWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    this.message,
    this.problem = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? message;
  final bool problem;

  @override
  State<EmptyState> createState() => _EmptyStateState();
}

class _EmptyStateState extends State<EmptyState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final Animation<double> _card = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.15, 0.7, curve: Curves.easeOutBack),
  );
  late final Animation<double> _sparkles = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.5, 1, curve: Curves.easeOut),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final problem = widget.problem;
    final accent = problem ? AppColors.flagRed : AppColors.green;
    // En el móvil, tarjeta más discreta: ilustración más pequeña y menos
    // relleno, para que no ocupe media pantalla.
    final phone = MediaQuery.sizeOf(context).width < 600;
    const scale = 0.6;
    return Container(
      width: double.infinity,
      padding: phone
          ? const EdgeInsets.fromLTRB(16, 12, 16, 14)
          : const EdgeInsets.fromLTRB(20, 18, 20, 22),
      decoration: BoxDecoration(
        color: AppColors.cream.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(phone ? 18 : 22),
        border: Border.all(color: const Color(0xFFECE5D8)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: SizedBox(
              width: phone ? 180 * scale : 180,
              height: phone ? 128 * scale : 128,
              child: FittedBox(
                child: SizedBox(
                  width: 180,
                  height: 128,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        top: 14,
                        child: CustomPaint(
                          painter: _BlobPainter(
                            color: problem
                                ? const Color(0xFFF1E9DC)
                                : AppColors.mint,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: 6,
                        right: 6,
                        child: AnimatedBunting(
                          reveal: _intro,
                          flagCount: 7,
                          height: 34,
                          sag: 0.7,
                          swayCycles: 1,
                          colors: problem
                              ? const [Color(0xFFD9D1C2), Color(0xFFC8BFAE)]
                              : AppColors.festiveFlags,
                        ),
                      ),
                      // Sombra en el suelo.
                      Positioned(
                        bottom: 6,
                        child: Container(
                          width: 70,
                          height: 8,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      // Tarjeta flotante con el icono.
                      Positioned(
                        top: 38,
                        child: ScaleTransition(
                          scale: _card,
                          child: Transform.rotate(
                            angle: -0.1,
                            child: Container(
                              width: 66,
                              height: 66,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.18),
                                    blurRadius: 18,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Icon(widget.icon, size: 32, color: accent),
                            ),
                          ),
                        ),
                      ),
                      if (!problem) ...[
                        _Sparkle(
                          animation: _sparkles,
                          left: 28,
                          top: 52,
                          size: 9,
                          color: AppColors.flagYellow,
                        ),
                        _Sparkle(
                          animation: _sparkles,
                          right: 30,
                          top: 44,
                          size: 7,
                          color: AppColors.flagOrange,
                        ),
                        _Sparkle(
                          animation: _sparkles,
                          right: 44,
                          bottom: 18,
                          size: 5,
                          color: AppColors.flagGreen,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: phone ? 6 : 10),
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.ink,
              fontSize: phone ? 14.5 : 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (widget.message != null && widget.message!.isNotEmpty) ...[
            SizedBox(height: phone ? 2 : 4),
            Text(
              widget.message!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.inkSoft,
                fontSize: phone ? 12 : 13,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Sparkle extends StatelessWidget {
  const _Sparkle({
    required this.animation,
    required this.size,
    required this.color,
    this.left,
    this.right,
    this.top,
    this.bottom,
  });

  final Animation<double> animation;
  final double size;
  final Color color;
  final double? left, right, top, bottom;

  @override
  Widget build(BuildContext context) => Positioned(
    left: left,
    right: right,
    top: top,
    bottom: bottom,
    child: FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: animation,
        child: CustomPaint(
          size: Size.square(size * 2),
          painter: _StarPainter(color),
        ),
      ),
    ),
  );
}

/// Estrella de cuatro puntas.
class _StarPainter extends CustomPainter {
  const _StarPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _StarPainter old) => old.color != color;
}

/// Mancha orgánica de fondo (no un círculo perfecto).
class _BlobPainter extends CustomPainter {
  const _BlobPainter({required this.color});

  final Color color;

  static const _radii = [1.0, 0.9, 1.04, 0.88, 0.98, 0.92, 1.05, 0.9];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final rx = size.width * 0.42;
    final ry = size.height * 0.46;
    final points = [
      for (var i = 0; i < _radii.length; i++)
        Offset(
          c.dx + math.cos(i * 2 * math.pi / _radii.length) * rx * _radii[i],
          c.dy + math.sin(i * 2 * math.pi / _radii.length) * ry * _radii[i],
        ),
    ];
    // Curva suave que pasa por los puntos medios.
    Offset mid(Offset a, Offset b) =>
        Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    final path = Path();
    final start = mid(points.last, points.first);
    path.moveTo(start.dx, start.dy);
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final next = mid(p, points[(i + 1) % points.length]);
      path.quadraticBezierTo(p.dx, p.dy, next.dx, next.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BlobPainter old) => old.color != color;
}
