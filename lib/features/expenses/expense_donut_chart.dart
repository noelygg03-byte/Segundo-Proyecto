import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/design/tokens.dart';
import '../../shared/format.dart';

/// Una porción del donut: una categoría (o "Resto", que agrupa las que no
/// caben) con su importe y su color.
class DonutSlice {
  const DonutSlice({
    required this.key,
    required this.label,
    required this.cents,
    required this.color,
  });

  /// Clave de la categoría, o null para "Resto" (no filtrable).
  final String? key;
  final String label;
  final int cents;
  final Color color;
}

/// Reparte [rows] por categoría en, como mucho, cinco porciones con color
/// propio y una gris "Resto".
///
/// El color de cada categoría sale de su puesto en [rankingRows] (todos los
/// gastos), no de los filtrados: así una categoría no cambia de color al
/// filtrar por persona.
List<DonutSlice> donutSlices({
  required List<Map<String, dynamic>> rows,
  required List<Map<String, dynamic>> rankingRows,
  required Map<String, String> labels,
}) {
  Map<String, int> totalsOf(List<Map<String, dynamic>> source) {
    final totals = <String, int>{};
    for (final row in source) {
      final category = row['category'] as String? ?? 'other';
      totals[category] =
          (totals[category] ?? 0) + (row['amount_cents'] as int? ?? 0);
    }
    return totals;
  }

  final ranking = totalsOf(rankingRows).entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final colorOf = <String, Color>{
    for (final (i, entry) in ranking.take(AppColors.chart.length).indexed)
      entry.key: AppColors.chart[i],
  };

  final slices = <DonutSlice>[];
  var rest = 0;
  final totals = totalsOf(rows).entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  for (final entry in totals) {
    final color = colorOf[entry.key];
    if (color == null) {
      rest += entry.value;
    } else {
      slices.add(
        DonutSlice(
          key: entry.key,
          label: labels[entry.key] ?? 'Otros',
          cents: entry.value,
          color: color,
        ),
      );
    }
  }
  if (rest > 0) {
    slices.add(
      DonutSlice(
        key: null,
        label: 'Resto',
        cents: rest,
        color: AppColors.chartOther,
      ),
    );
  }
  return slices;
}

/// Tarjeta resumen de Gastos: donut por categoría con el total en el
/// centro y leyenda con importes. Tocar una categoría (en la leyenda)
/// filtra la lista; tocarla otra vez quita el filtro.
class ExpenseDonutCard extends StatelessWidget {
  const ExpenseDonutCard({
    required this.slices,
    required this.selected,
    required this.onSelect,
    super.key,
  });

  final List<DonutSlice> slices;

  /// Categoría filtrada, o 'all'.
  final String selected;
  final ValueChanged<String> onSelect;

  int get _total => slices.fold(0, (sum, s) => sum + s.cents);

  @override
  Widget build(BuildContext context) {
    final total = _total;
    if (total <= 0) return const SizedBox.shrink();
    // En el móvil, versión compacta: anillo pequeño con la leyenda al lado.
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Container(
      padding: EdgeInsets.all(phone ? 14 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(phone ? 20 : 22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 420;
          final donut = _Donut(
            slices: slices,
            total: total,
            selected: selected,
            // En el ordenador, más contenido para ir con el resto de la página.
            size: phone ? 112 : 132,
            compact: phone,
          );
          final legend = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final slice in slices)
                _LegendRow(
                  slice: slice,
                  share: slice.cents / total,
                  selected: slice.key != null && slice.key == selected,
                  dimmed: selected != 'all' && slice.key != selected,
                  compact: phone,
                  onTap: slice.key == null
                      ? null
                      : () => onSelect(
                          selected == slice.key ? 'all' : slice.key!,
                        ),
                ),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Gastos por categoría',
                      style: TextStyle(
                        color: AppColors.ink,
                        fontSize: phone ? 14.5 : 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (selected != 'all')
                    TextButton.icon(
                      onPressed: () => onSelect('all'),
                      style: phone
                          ? TextButton.styleFrom(
                              minimumSize: const Size(0, 32),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : null,
                      icon: Icon(Icons.close_rounded, size: phone ? 16 : 18),
                      label: const Text('Quitar filtro'),
                    ),
                ],
              ),
              SizedBox(height: phone ? 10 : 12),
              // Leyenda al lado del anillo; en pantallas muy estrechas no
              // cabe y va debajo.
              if (phone && constraints.maxWidth >= 240)
                Row(
                  children: [
                    donut,
                    const SizedBox(width: 14),
                    Expanded(child: legend),
                  ],
                )
              else if (narrow) ...[
                Center(child: donut),
                const SizedBox(height: 14),
                legend,
              ] else
                Row(
                  children: [
                    donut,
                    const SizedBox(width: 24),
                    // La leyenda no se estira hasta el borde: el importe
                    // queda cerca de su categoría.
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: legend,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Donut extends StatelessWidget {
  const _Donut({
    required this.slices,
    required this.total,
    required this.selected,
    required this.size,
    this.compact = false,
  });

  final List<DonutSlice> slices;
  final int total;
  final String selected;
  final double size;
  final bool compact;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'Gráfico de gastos por categoría. Total ${euro(total)}. '
        '${slices.map((s) => '${s.label}: ${euro(s.cents)}').join(', ')}',
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: size,
      // El anillo se dibuja al aparecer.
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: AppMotion.emphasized,
        builder: (context, progress, child) => CustomPaint(
          painter: _DonutPainter(
            slices: slices,
            total: total,
            selected: selected,
            progress: progress,
            stroke: compact ? 14 : 17,
          ),
          child: child,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Total',
                style: TextStyle(
                  color: AppColors.inkSoft,
                  fontSize: compact ? 10.5 : 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              FittedBox(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 24),
                  child: Text(
                    euro(total),
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: compact ? 16 : 18,
                      height: 1.15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.slices,
    required this.total,
    required this.selected,
    required this.progress,
    required this.stroke,
  });

  final List<DonutSlice> slices;
  final int total;
  final String selected;
  final double progress;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2 + 3);
    // Hueco fino (unos 2 px) entre porciones, del color de la tarjeta.
    final gap = slices.length > 1 ? 2.2 / (rect.width / 2) : 0.0;
    var start = -math.pi / 2;
    final sweepTotal = 2 * math.pi * progress;
    for (final slice in slices) {
      final sweep = sweepTotal * slice.cents / total;
      final active = selected == 'all' || slice.key == selected;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = active && selected != 'all' ? stroke + 4 : stroke
        ..color = active ? slice.color : slice.color.withValues(alpha: 0.25);
      final visible = math.max(0.0, sweep - gap);
      if (visible > 0) {
        canvas.drawArc(rect, start + gap / 2, visible, false, paint);
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.progress != progress ||
      old.selected != selected ||
      old.slices != slices ||
      old.total != total ||
      old.stroke != stroke;
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.slice,
    required this.share,
    required this.selected,
    required this.dimmed,
    required this.onTap,
    this.compact = false,
  });

  final DonutSlice slice;
  final double share;
  final bool selected;
  final bool dimmed;
  final VoidCallback? onTap;

  /// En el móvil: nombre arriba e importe y porcentaje debajo, en pequeño,
  /// para que quepa al lado del anillo.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final percent = (share * 100).round();
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: '${slice.label}: ${euro(slice.cents)}, $percent por ciento',
      excludeSemantics: true,
      child: AnimatedOpacity(
        duration: AppMotion.medium,
        opacity: dimmed ? 0.45 : 1,
        child: Material(
          color: selected ? AppColors.field : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: compact
                  ? const EdgeInsets.symmetric(horizontal: 6, vertical: 5)
                  : const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              child: compact
                  ? _compactRow(percent)
                  : Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: slice.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            slice.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          euro(slice.cents),
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(
                          width: 46,
                          child: Text(
                            '$percent %',
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            softWrap: false,
                            style: const TextStyle(
                              color: AppColors.inkSoft,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _compactRow(int percent) => Row(
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: slice.color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              slice.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 1),
            // Importe y porcentaje en un solo texto: si no cabe, se
            // recorta con «…» en vez de salirse.
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: euro(slice.cents)),
                  TextSpan(
                    text: '  ·  $percent %',
                    style: const TextStyle(
                      color: AppColors.inkSoft,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
