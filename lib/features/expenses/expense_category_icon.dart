import 'package:flutter/material.dart';

/// Etiqueta de la transición Hero del icono de un gasto (lista → detalle).
String expenseHeroTag(Object? expenseId) => 'expense-avatar-$expenseId';

/// Icono de la categoría de un gasto. "Decoración" usa unas banderitas
/// dibujadas; el resto, iconos de Material.
class ExpenseCategoryIcon extends StatelessWidget {
  const ExpenseCategoryIcon(this.category, {super.key});

  final String? category;

  static Color backgroundFor(String? category) => category == 'decoration'
      ? const Color(0xFFFFF1C9)
      : const Color(0xFFD8F6D8);

  @override
  Widget build(BuildContext context) {
    if (category == 'decoration') {
      return const CustomPaint(
        key: ValueKey('decoration-bunting-icon'),
        size: Size(28, 28),
        painter: _DecorationBuntingPainter(),
      );
    }
    final icon = switch (category) {
      'equipment_rental' => Icons.volume_up_rounded,
      'posters' => Icons.campaign_rounded,
      'workshop_supplies' => Icons.shopping_cart_rounded,
      'vendor' => Icons.storefront_outlined,
      'transport' => Icons.directions_bus_outlined,
      'food' => Icons.restaurant_outlined,
      _ => Icons.receipt_long_outlined,
    };
    return Icon(icon, color: const Color(0xFF087F4E));
  }
}

class _DecorationBuntingPainter extends CustomPainter {
  const _DecorationBuntingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stringPaint = Paint()
      ..color = const Color(0xFF9B7740)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final string = Path()
      ..moveTo(2, 6)
      ..quadraticBezierTo(size.width / 2, 11, size.width - 2, 6);
    canvas.drawPath(string, stringPaint);

    final flags = [
      (const Offset(3, 7), 7.0, 10.0, const Color(0xFFF2C94C)),
      (const Offset(10, 9), 8.0, 11.0, const Color(0xFFE99232)),
      (const Offset(18, 7), 7.0, 10.0, const Color(0xFFD95B3D)),
    ];
    for (final (origin, width, height, color) in flags) {
      final flag = Path()
        ..moveTo(origin.dx, origin.dy)
        ..lineTo(origin.dx + width, origin.dy + 1)
        ..lineTo(origin.dx + width / 2, origin.dy + height)
        ..close();
      canvas.drawPath(flag, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _DecorationBuntingPainter oldDelegate) => false;
}
