import 'package:flutter/material.dart';

enum SkeletonLeading { circle, thumbnail, none }

/// Lista de tarjetas "esqueleto" con un brillo que las recorre, para
/// mostrar mientras se cargan los datos. Imita la forma de las tarjetas
/// reales para que el cambio al contenido no dé saltos.
class SkeletonList extends StatefulWidget {
  const SkeletonList({
    this.count = 4,
    this.leading = SkeletonLeading.circle,
    this.thumbnailSize = const Size(64, 64),
    this.trailing = true,
    super.key,
  });

  final int count;
  final SkeletonLeading leading;
  final Size thumbnailSize;

  /// Muestra un hueco a la derecha (importe, menú…).
  final bool trailing;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  // Anchos variados para que no parezca una plantilla repetida.
  static const _titleWidths = [0.62, 0.48, 0.7, 0.55, 0.66];
  static const _subtitleWidths = [0.4, 0.56, 0.34, 0.46, 0.38];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _shimmer.stop();
    } else if (!_shimmer.isAnimating) {
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando…',
    liveRegion: true,
    container: true,
    child: ExcludeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < widget.count; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _card(i),
            ),
        ],
      ),
    ),
  );

  Widget _card(int i) {
    final thumb = widget.thumbnailSize;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7EAE5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: _Shimmer(
          animation: _shimmer,
          child: Row(
            children: [
              switch (widget.leading) {
                SkeletonLeading.circle => const Bone(
                  width: 44,
                  height: 44,
                  circle: true,
                ),
                SkeletonLeading.thumbnail => Bone(
                  width: thumb.width,
                  height: thumb.height,
                  radius: 14,
                ),
                SkeletonLeading.none => const SizedBox.shrink(),
              },
              if (widget.leading != SkeletonLeading.none)
                const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FractionallySizedBox(
                      widthFactor: _titleWidths[i % _titleWidths.length],
                      child: const Bone(height: 14),
                    ),
                    const SizedBox(height: 9),
                    FractionallySizedBox(
                      widthFactor: _subtitleWidths[i % _subtitleWidths.length],
                      child: const Bone(height: 11),
                    ),
                  ],
                ),
              ),
              if (widget.trailing) ...[
                const SizedBox(width: 12),
                const Bone(width: 52, height: 14),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pieza gris de un esqueleto.
class Bone extends StatelessWidget {
  const Bone({
    this.width,
    this.height = 12,
    this.radius = 8,
    this.circle = false,
    super.key,
  });

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: const Color(0xFFE3EAE0),
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle ? null : BorderRadius.circular(radius),
    ),
  );
}

/// Pasa una franja de luz por encima de las piezas de su hijo.
class _Shimmer extends AnimatedWidget {
  const _Shimmer({required Animation<double> animation, required this.child})
    : super(listenable: animation);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = (listenable as Animation<double>).value;
    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (bounds) => LinearGradient(
        begin: const Alignment(-1, -0.4),
        end: const Alignment(1, 0.4),
        colors: const [Color(0xFFE3EAE0), Color(0xFFF6FAF4), Color(0xFFE3EAE0)],
        stops: const [0.35, 0.5, 0.65],
        transform: _SlideGradient(t),
      ).createShader(bounds),
      child: child,
    );
  }
}

class _SlideGradient extends GradientTransform {
  const _SlideGradient(this.t);

  final double t;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (t * 2 - 1), 0, 0);
}
