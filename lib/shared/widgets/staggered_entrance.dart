import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Hace aparecer a su hijo subiendo unos píxeles mientras gana opacidad,
/// con un retraso proporcional a [index] para que los elementos de una
/// lista entren en cascada.
///
/// Solo anima al montarse; los elementos muy abajo en la lista (que se
/// montan al hacer scroll) aparecen sin retraso.
class StaggeredEntrance extends StatefulWidget {
  const StaggeredEntrance({
    required this.index,
    required this.child,
    this.offset = 18,
    super.key,
  });

  final int index;
  final Widget child;

  /// Distancia vertical desde la que sube el elemento.
  final double offset;

  static const _step = 55;
  static const _duration = 420;
  static const _maxDelayed = 8;
  static const _maxAnimated = 14;

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final int _delay =
      math.min(widget.index, StaggeredEntrance._maxDelayed) *
      StaggeredEntrance._step;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _delay + StaggeredEntrance._duration),
  );

  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      _delay / (_delay + StaggeredEntrance._duration),
      1,
      curve: AppMotion.emphasized,
    ),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context) ||
        widget.index > StaggeredEntrance._maxAnimated) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _progress,
    child: AnimatedBuilder(
      animation: _progress,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, (1 - _progress.value) * widget.offset),
        child: child,
      ),
      child: widget.child,
    ),
  );
}
