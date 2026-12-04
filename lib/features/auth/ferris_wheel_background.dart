import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Fondo animado del inicio de sesión.
///
/// Sobre la ilustración se animan:
/// - la noria (la ilustración es una copia en la que se ha borrado y aquí
///   se dibuja girando, con las cabinas siempre derechas);
/// - las dos guirnaldas de banderines, que se mecen con el viento;
/// - el banderín de la carpa del logo, que ondea;
/// - las luces de la carpa, que se encienden en cadena.
///
/// La ilustración se ve siempre con su altura completa (nunca se cortan
/// los puestos ni el logo). En pantallas anchas los laterales se rellenan
/// con un reflejo de los bordes; en pantallas verticales (móvil) se añade
/// abajo una franja con los puestos y la noria, que si no quedarían fuera.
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
  ///
  /// En vertical (móvil) se ve un tramo de [_portraitWindow] píxeles de
  /// ancho centrado en el logo: el logo queda más pequeño y se ven las
  /// guirnaldas a los lados. Por debajo del logo el fondo lo completan el
  /// cielo y la franja de puestos.
  static Rect imageRectFor(Size viewport) {
    if (isPortrait(viewport)) {
      final s = viewport.width / _portraitWindow;
      return Rect.fromLTWH(
        viewport.width / 2 - _logoCenterX * s,
        0,
        imageSize.width * s,
        imageSize.height * s,
      );
    }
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

  /// En pantallas más estrechas que esto (ancho / alto) se añade la
  /// franja de puestos abajo.
  static const portraitAspect = 0.8;

  static bool isPortrait(Size viewport) =>
      viewport.width / viewport.height < portraitAspect;

  /// Ancho de la ilustración que se ve en vertical.
  static const _portraitWindow = 760.0;

  /// Centro horizontal y borde inferior del logo en la ilustración.
  static const _logoCenterX = 835.0;
  static const _logoBottom = 253.0;

  /// Dónde acaba el logo en pantalla (para colocar el formulario debajo).
  static double logoBottomFor(Size viewport) {
    final rect = imageRectFor(viewport);
    return rect.top + _logoBottom * rect.height / imageSize.height;
  }

  @override
  State<FerrisWheelBackground> createState() => _FerrisWheelBackgroundState();
}

class _FerrisWheelBackgroundState extends State<FerrisWheelBackground>
    with SingleTickerProviderStateMixin {
  /// Ciclo de 40 s: una vuelta de la noria. El resto de animaciones dan
  /// un número entero de ciclos en ese tiempo, así que no hay saltos.
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  );

  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    (info, _) => setState(() => _image = info.image),
  );
  ui.Image? _image;
  bool _animate = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate = !MediaQuery.disableAnimationsOf(context);
    if (!_animate) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
    final stream = const AssetImage(FerrisWheelBackground.asset)
        .resolve(createLocalImageConfiguration(context));
    if (stream.key != _stream?.key) {
      _stream?.removeListener(_listener);
      _stream = stream..addListener(_listener);
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Ilustración de un festival en un parque',
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _ScenePainter(image: _image, clock: _clock, animate: _animate),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.image,
    required this.clock,
    required this.animate,
  }) : super(repaint: clock);

  final ui.Image? image;
  final Animation<double> clock;
  final bool animate;

  static const _imageSize = FerrisWheelBackground.imageSize;

  @override
  void paint(Canvas canvas, Size size) {
    final image = this.image;
    if (image == null) {
      // Mientras carga: el mismo cielo que la ilustración.
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, size.height),
            const [Color(0xFF6FDAF7), Color(0xFFFFF8E3)],
          ),
      );
      return;
    }
    final t = clock.value;
    final rect = FerrisWheelBackground.imageRectFor(size);
    final s = rect.width / _imageSize.width;
    final scene = _Scene(image, t, animate);
    final portrait = FerrisWheelBackground.isPortrait(size);

    if (rect.left <= 0) {
      canvas.save();
      canvas.translate(rect.left, rect.top);
      canvas.scale(s);
      // En vertical la noria va en la franja de puestos.
      scene.paint(canvas, wheel: !portrait);
      canvas.restore();
    } else {
      // Pantalla más ancha que la ilustración: el centro (logo y camino)
      // se queda igual y los dos laterales se estiran un poco hasta el
      // borde. Así no hay reflejos ni costuras. Las uniones van en píxeles
      // enteros y sin antialias para que no quede ninguna línea.
      final iw = _imageSize.width;
      final a = (rect.left + _splitLeft * s).roundToDouble();
      final b = (rect.left + _splitRight * s).roundToDouble();
      for (final (from, to, left, right) in [
        (0.0, _splitLeft, 0.0, a),
        (_splitLeft, _splitRight, a, b),
        (_splitRight, iw, b, size.width),
      ]) {
        canvas.save();
        canvas.clipRect(
          Rect.fromLTRB(left, 0, right, size.height),
          doAntiAlias: false,
        );
        final sx = (right - left) / (to - from);
        canvas.translate(left - from * sx, rect.top);
        canvas.scale(sx, s);
        scene.paint(canvas, wheel: false);
        if (to == iw) scene.paintWheel(canvas, unstretch: s / sx);
        canvas.restore();
      }
    }

    if (portrait) {
      scene.paintStallsBand(canvas, size, rect);
    }
  }

  /// Tramo central que nunca se estira (logo y camino); fuera de él hay
  /// cielo, hojas, guirnaldas y puestos, que aguantan bien un estiramiento.
  static const _splitLeft = 660.0;
  static const _splitRight = 1015.0;

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.image != image || old.clock != clock || old.animate != animate;
}

/// Dibuja la ilustración y sus animaciones en coordenadas de la imagen.
class _Scene {
  _Scene(this.image, this.t, this.animate);

  final ui.Image image;

  /// Momento del ciclo de 40 s, de 0 a 1.
  final double t;
  final bool animate;

  static const _imageSize = FerrisWheelBackground.imageSize;

  Paint get _imagePaint => Paint()..filterQuality = FilterQuality.medium;

  Paint get _texture => Paint()
    ..filterQuality = FilterQuality.medium
    ..shader = ImageShader(
      image,
      TileMode.clamp,
      TileMode.clamp,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.medium,
    );

  void paint(Canvas canvas, {required bool wheel}) {
    canvas.drawImage(image, Offset.zero, _imagePaint);
    if (animate) {
      // Las hojas que colgaban bajo las guirnaldas se han quitado de la
      // ilustración, así que se mueven todos los banderines. Las hojas que
      // quedan están por encima del cordel, que no se mueve.
      _garland(canvas, _leftString, 0, from: 0, to: 650);
      _garland(canvas, _rightString, 2.1, from: 1030, to: 1671);
      _logoFlag(canvas);
      _tentLights(canvas);
    }
    if (wheel) _wheel(canvas);
  }

  // ---------------------------------------------------------------------
  // Guirnaldas: la malla de la zona de los banderines se deforma como un
  // péndulo colgado del cordel (el cordel queda quieto y las puntas se
  // mecen), con una ola que recorre la guirnalda.

  /// Puntos del cordel medidos sobre la ilustración.
  static const _leftString = [
    Offset(0, 135.3), Offset(25, 139.9), Offset(50, 143.4), //
    Offset(75, 146.0), Offset(100, 147.5), Offset(125, 148.1),
    Offset(150, 147.8), Offset(175, 146.6), Offset(200, 144.5),
    Offset(225, 141.5), Offset(250, 137.8), Offset(275, 133.2),
    Offset(300, 127.9), Offset(325, 121.9), Offset(350, 115.2),
    Offset(375, 107.8), Offset(400, 99.7), Offset(425, 91.0),
    Offset(450, 81.8), Offset(475, 72.0), Offset(500, 61.6),
    Offset(525, 50.8), Offset(550, 39.5), Offset(575, 27.7),
    Offset(600, 15.5), Offset(625, 3.0), Offset(650, -10.0),
  ];
  static const _rightString = [
    Offset(1025, -3.5), Offset(1050, 8.1), Offset(1075, 19.6), //
    Offset(1100, 30.9), Offset(1125, 41.9), Offset(1150, 52.6),
    Offset(1175, 63.0), Offset(1200, 73.0), Offset(1225, 82.5),
    Offset(1250, 91.6), Offset(1275, 100.2), Offset(1300, 108.2),
    Offset(1325, 115.6), Offset(1350, 122.3), Offset(1375, 128.4),
    Offset(1400, 133.7), Offset(1425, 138.3), Offset(1450, 142.0),
    Offset(1475, 144.9), Offset(1500, 146.8), Offset(1525, 147.9),
    Offset(1550, 147.9), Offset(1575, 146.9), Offset(1600, 144.8),
    Offset(1625, 141.6), Offset(1650, 137.3), Offset(1671, 132.7),
  ];

  static double _stringY(List<Offset> points, double x) {
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      if (x <= b.dx) {
        final k = ((x - a.dx) / (b.dx - a.dx)).clamp(0.0, 1.0);
        return a.dy + (b.dy - a.dy) * k;
      }
    }
    return points.last.dy;
  }

  void _garland(
    Canvas canvas,
    List<Offset> string,
    double phase, {
    required double from,
    required double to,
  }) {
    const rows = <double>[-14, 0, 10, 20, 30, 40, 50, 60, 70, 84];
    const step = 8.0;
    // 12 balanceos por ciclo: uno cada 3,3 s.
    final wind = t * 2 * math.pi * 12 + phase;
    final x0 = math.max(0.0, from);
    final x1 = math.min(_imageSize.width, to);

    Offset point(double x, double v) => Offset(x, _stringY(string, x) + v);
    Offset moved(double x, double v) {
      // Cuánto se mueve según lo lejos que esté del cordel.
      final weight = v <= 0
          ? 0.0
          : v <= 60
          ? v / 60
          : (84 - v) / 24;
      final edge = (math.min(x - x0, x1 - x) / 35).clamp(0.0, 1.0);
      final swing = math.sin(wind - x * 0.018) * weight * edge;
      // Se desliza siguiendo la curva del cordel: así la parte de arriba
      // de cada banderín nunca se separa de él.
      return point(x + 10 * swing, v) + Offset(0, -2.2 * swing.abs());
    }

    final positions = <Offset>[];
    final texture = <Offset>[];
    for (var x = x0; x < x1; x += step) {
      final xr = math.min(x + step, x1);
      for (var r = 1; r < rows.length; r++) {
        final va = rows[r - 1];
        final vb = rows[r];
        final quad = [(x, va), (xr, va), (xr, vb), (x, vb)];
        for (final i in const [0, 1, 2, 0, 2, 3]) {
          final (qx, qv) = quad[i];
          positions.add(moved(qx, qv));
          texture.add(point(qx, qv));
        }
      }
    }
    canvas.drawVertices(
      ui.Vertices(VertexMode.triangles, positions, textureCoordinates: texture),
      BlendMode.srcOver,
      _texture,
    );
  }

  // ---------------------------------------------------------------------
  // Banderín rojo de la carpa del logo: ondea desde el mástil (x = 833).

  void _logoFlag(Canvas canvas) {
    const pole = 833.0;
    const left = 826.0;
    const right = 900.0;
    const top = 4.0;
    const bottom = 52.0;
    const step = 4.0;
    // Un aleteo por segundo.
    final wind = t * 2 * math.pi * 40;

    Offset moved(double x, double y) {
      if (x <= pole) return Offset(x, y);
      final wx =
          math.min((x - pole) / 40, 1.0) * ((right - x) / 22).clamp(0, 1);
      final wy = math.sin(math.pi * (y - top) / (bottom - top));
      final wave = math.sin(wind - (x - pole) * 0.16) * wx * wy;
      return Offset(x - 0.8 * wave.abs(), y + 3.2 * wave);
    }

    final positions = <Offset>[];
    final texture = <Offset>[];
    for (var x = left; x < right; x += step) {
      for (var y = top; y < bottom; y += step) {
        final quad = [
          Offset(x, y),
          Offset(x + step, y),
          Offset(x + step, y + step),
          Offset(x, y + step),
        ];
        for (final i in const [0, 1, 2, 0, 2, 3]) {
          positions.add(moved(quad[i].dx, quad[i].dy));
          texture.add(quad[i]);
        }
      }
    }
    canvas.drawVertices(
      ui.Vertices(VertexMode.triangles, positions, textureCoordinates: texture),
      BlendMode.srcOver,
      _texture,
    );
  }

  // ---------------------------------------------------------------------
  // Luces amarillas alrededor de la carpa: se encienden en cadena.

  static const _lights = [
    Offset(729, 86),
    Offset(748, 73),
    Offset(766, 62),
    Offset(786, 51),
    Offset(807, 44),
    Offset(862, 49),
    Offset(883, 53),
    Offset(903, 63),
    Offset(922, 74),
    Offset(940, 87),
  ];

  void _tentLights(Canvas canvas) {
    // 16 recorridos por ciclo: uno cada 2,5 s.
    final chase = t * 2 * math.pi * 16;
    for (var i = 0; i < _lights.length; i++) {
      final b = math.pow(0.5 + 0.5 * math.sin(chase - i * 0.7), 3).toDouble();
      final p = _lights[i];
      canvas.drawCircle(
        p,
        9,
        Paint()
          ..color = const Color(0xFFFFE27A).withValues(alpha: 0.55 * b)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawCircle(
        p,
        2.6,
        Paint()..color = Colors.white.withValues(alpha: 0.7 * b),
      );
    }
  }

  // ---------------------------------------------------------------------
  // Noria.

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

  /// [unstretch] deshace un estiramiento horizontal del lienzo alrededor
  /// del eje, para que la noria siga redonda. Los toldos que la tapan sí
  /// se recortan estirados, igual que la ilustración.
  void paintWheel(Canvas canvas, {double unstretch = 1}) =>
      _wheel(canvas, unstretch: unstretch);

  void _wheel(Canvas canvas, {double unstretch = 1}) {
    canvas.save();
    canvas.clipPath(_visible);
    if (unstretch != 1) {
      canvas.translate(_hub.dx, 0);
      canvas.scale(unstretch, 1);
      canvas.translate(-_hub.dx, 0);
    }

    final legPaint = Paint()
      ..color = _spokeColor
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;
    for (final leg in _legs) {
      canvas.drawLine(_hub, leg, legPaint);
    }

    final angle = t * 2 * math.pi;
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

  // ---------------------------------------------------------------------
  // Franja de puestos para pantallas verticales: junta los puestos de la
  // izquierda con los de la derecha (y la noria), fundidos por el centro,
  // y la coloca abajo a todo el ancho.

  // La franja empieza en el cielo, justo por encima de las copas de los
  // árboles (y = 380) y por debajo de las nubes (y = 345). Abajo
  // se recortan los arbustos del borde (de 885 a 941).
  static const _bandTop = 355.0;
  static const _bandBottom = 885.0;
  // Izquierda: carpa grande y puesto pequeño. Derecha: puesto pequeño,
  // noria y carpa grande. Se juntan por una zona de árboles y hierba.
  static const _leftPiece = Rect.fromLTRB(0, _bandTop, 680, _bandBottom);
  static const _rightPiece = Rect.fromLTRB(1060, _bandTop, 1671, _bandBottom);
  static const _overlap = 60.0;

  /// Fila de la ilustración (cielo, por debajo del logo) que se prolonga
  /// hacia abajo hasta la franja.
  static const _skyRow = 560.0;

  void paintStallsBand(Canvas canvas, Size size, Rect imageRect) {
    // El trozo derecho empieza donde acaba el izquierdo, menos el fundido.
    final shift = _leftPiece.right - _overlap - _rightPiece.left;
    final bandWidth = _rightPiece.right + shift;
    final scale = size.width / bandWidth;
    final bandHeight = _leftPiece.height * scale;
    final bandRect = Rect.fromLTWH(
      0,
      (size.height - bandHeight).roundToDouble(),
      size.width,
      bandHeight,
    );

    // Entre el logo y la franja solo hay cielo: la fila [_skyRow] de la
    // ilustración se alarga hacia abajo (así no aparecen los árboles del
    // centro de la ilustración por encima de los de la franja) y se funde
    // con la primera fila de la franja.
    final s = imageRect.height / _imageSize.height;
    final skyTop = (imageRect.top + _skyRow * s).floorToDouble();
    if (bandRect.top > skyTop) {
      final gap = Rect.fromLTRB(0, skyTop, size.width, bandRect.top);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, _skyRow, _imageSize.width, 1),
        Rect.fromLTRB(imageRect.left, skyTop, imageRect.right, bandRect.top),
        _imagePaint,
      );
      canvas.saveLayer(gap, Paint());
      _pieces(
        canvas,
        srcTop: _bandTop,
        srcBottom: _bandTop + 1,
        dest: gap,
        shift: shift,
        wheel: false,
      );
      canvas.drawRect(
        gap,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(gap.topLeft, gap.bottomLeft, const [
            Color(0x00000000),
            Color(0xFF000000),
          ]),
      );
      canvas.restore();
    }

    _pieces(
      canvas,
      srcTop: _bandTop,
      srcBottom: _bandBottom,
      dest: bandRect,
      shift: shift,
      wheel: true,
    );
  }

  /// Dibuja las filas [srcTop]–[srcBottom] de los dos trozos, juntos y
  /// fundidos, dentro de [dest] (a todo el ancho).
  void _pieces(
    Canvas canvas, {
    required double srcTop,
    required double srcBottom,
    required Rect dest,
    required double shift,
    required bool wheel,
  }) {
    final left = Rect.fromLTRB(
      _leftPiece.left,
      srcTop,
      _leftPiece.right,
      srcBottom,
    );
    final right = Rect.fromLTRB(
      _rightPiece.left,
      srcTop,
      _rightPiece.right,
      srcBottom,
    );
    final sx = dest.width / (_rightPiece.right + shift);
    final sy = dest.height / (srcBottom - srcTop);

    canvas.saveLayer(dest, Paint());
    canvas.save();
    canvas.translate(dest.left, dest.top);
    canvas.scale(sx, sy);
    canvas.translate(0, -srcTop);

    canvas.drawImageRect(image, left, left, _imagePaint);

    final rightDest = right.shift(Offset(shift, 0));
    canvas.saveLayer(rightDest, Paint());
    canvas.save();
    canvas.translate(shift, 0);
    canvas.drawImageRect(image, right, right, _imagePaint);
    if (wheel) _wheel(canvas);
    canvas.restore();
    // Fundido horizontal con el trozo izquierdo.
    canvas.drawRect(
      rightDest,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          Offset(rightDest.left, 0),
          Offset(rightDest.left + _overlap, 0),
          const [Color(0x00000000), Color(0xFF000000)],
        ),
    );
    canvas.restore();
    canvas.restore();
    canvas.restore();
  }
}
