import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../shared/design/tokens.dart';
import '../shared/widgets/bunting.dart';
import '../shared/widgets/festival_logo.dart';

/// Muestra la splash animada y, al terminar, pasa a [child] con un fundido.
class SplashGate extends StatefulWidget {
  const SplashGate({required this.child, super.key});

  final Widget child;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _done = false;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: AppMotion.slow,
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeIn,
    child: _done
        ? KeyedSubtree(key: const ValueKey('app'), child: widget.child)
        : SplashPage(
            key: const ValueKey('splash'),
            onFinished: () => setState(() => _done = true),
          ),
  );
}

class SplashPage extends StatefulWidget {
  const SplashPage({required this.onFinished, super.key});

  final VoidCallback onFinished;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with TickerProviderStateMixin {
  static const _background =
      'assets/images/Festival de Barrio en el parque.png';

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2300),
  );
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  late final Animation<double> _frontBunting = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0, 0.6),
  );
  late final Animation<double> _backBunting = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.1, 0.7),
  );
  late final Animation<double> _backgroundFade = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0, 0.7, curve: Curves.easeOut),
  );
  late final Animation<double> _logoFade = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.22, 0.42, curve: Curves.easeOut),
  );
  late final Animation<double> _logoScale = Tween<double>(begin: 0.55, end: 1)
      .animate(
        CurvedAnimation(
          parent: _intro,
          curve: const Interval(0.22, 0.6, curve: Curves.easeOutBack),
        ),
      );
  late final Animation<double> _title = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.45, 0.78, curve: AppMotion.emphasized),
  );
  late final Animation<double> _tagline = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.58, 0.9, curve: AppMotion.emphasized),
  );

  bool _started = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _intro.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        Future<void>.delayed(const Duration(milliseconds: 350), _finish);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    precacheImage(const AssetImage(_background), context);
    if (MediaQuery.disableAnimationsOf(context)) {
      // Respeta "reducir movimiento": sin animaciones y más breve.
      _intro.value = 1;
    } else {
      _wave.repeat();
      _intro.forward();
    }
  }

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;
    widget.onFinished();
  }

  @override
  void dispose() {
    _intro.dispose();
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 600;
    final logoSize = compact ? 124.0 : 150.0;

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Fondo ilustrado (el mismo que el inicio de sesión, para que
            // el paso de una pantalla a otra sea continuo).
            FadeTransition(
              opacity: _backgroundFade,
              child: Image.asset(
                _background,
                fit: BoxFit.cover,
                alignment: Alignment.bottomCenter,
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.cream,
                    AppColors.cream,
                    Color(0xB3FFFCF4),
                    Color(0x00FFFCF4),
                  ],
                  stops: [0, 0.48, 0.74, 1],
                ),
              ),
            ),

            // Halo verde detrás del logo.
            Align(
              alignment: const Alignment(0, -0.14),
              child: FadeTransition(
                opacity: _logoFade,
                child: Container(
                  width: logoSize * 2.6,
                  height: logoSize * 2.6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.mint.withValues(alpha: 0.85),
                        AppColors.mint.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Dos guirnaldas a distinta profundidad.
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 26),
                      child: AnimatedBunting(
                        reveal: _backBunting,
                        flagCount: compact ? 12 : 20,
                        height: 64,
                        sag: 0.7,
                        opacity: 0.45,
                        phase: 2,
                      ),
                    ),
                    AnimatedBunting(
                      reveal: _frontBunting,
                      flagCount: compact ? 8 : 14,
                      height: compact ? 96 : 110,
                    ),
                  ],
                ),
              ),
            ),

            // Logo, título y lema. Si la ventana es muy baja (o se está
            // redimensionando) se reduce en vez de salirse; mientras quepa,
            // se ve a su tamaño normal.
            Align(
              alignment: const Alignment(0, -0.12),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: math.max(0, width - 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FadeTransition(
                        opacity: _logoFade,
                        child: ScaleTransition(
                          scale: _logoScale,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.greenDeep.withValues(
                                    alpha: 0.32,
                                  ),
                                  blurRadius: 32,
                                  offset: const Offset(0, 14),
                                ),
                              ],
                            ),
                            child: FestivalLogo(size: logoSize, wave: _wave),
                          ),
                        ),
                      ),
                      const SizedBox(height: 26),
                      _Rise(
                        animation: _title,
                        child: Text.rich(
                          const TextSpan(
                            children: [
                              TextSpan(
                                text: 'Festival ',
                                style: TextStyle(color: AppColors.green),
                              ),
                              TextSpan(text: 'de Barrio'),
                            ],
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: compact ? 32 : 40,
                            height: 1.05,
                            letterSpacing: -0.6,
                            fontWeight: FontWeight.w900,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _Rise(
                        animation: _tagline,
                        child: Text(
                          'Organiza la feria con tu equipo',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: compact ? 15 : 17,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aparece subiendo unos píxeles mientras gana opacidad.
class _Rise extends AnimatedWidget {
  const _Rise({required Animation<double> animation, required this.child})
    : super(listenable: animation);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final v = (listenable as Animation<double>).value;
    return Opacity(
      opacity: v.clamp(0.0, 1.0),
      child: Transform.translate(offset: Offset(0, (1 - v) * 18), child: child),
    );
  }
}
