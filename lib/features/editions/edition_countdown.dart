import 'dart:async';

import 'package:flutter/material.dart';

import '../../shared/design/tokens.dart';
import '../../shared/widgets/bunting.dart';

enum FairPhase { upcoming, running, finished }

/// Fechas de la feria: empieza el día de inicio a las 00:00 y termina al
/// acabar el día de fin.
class FairSchedule {
  FairSchedule._(this.start, this.end);

  factory FairSchedule.of(Map<String, dynamic> edition) {
    final start = DateTime.parse(edition['start_date'] as String);
    final end = DateTime.parse(edition['end_date'] as String);
    return FairSchedule._(
      DateTime(start.year, start.month, start.day),
      DateTime(end.year, end.month, end.day).add(const Duration(days: 1)),
    );
  }

  /// null si la edición no tiene fechas válidas.
  static FairSchedule? tryOf(Map<String, dynamic> edition) {
    try {
      return FairSchedule.of(edition);
    } catch (_) {
      return null;
    }
  }

  final DateTime start;
  final DateTime end;

  FairPhase phaseAt(DateTime now) => now.isBefore(start)
      ? FairPhase.upcoming
      : now.isBefore(end)
      ? FairPhase.running
      : FairPhase.finished;

  int get totalDays => end.difference(start).inDays;

  /// Día de feria (1, 2, …) en que cae [now].
  int dayNumber(DateTime now) => now.difference(start).inDays + 1;

  /// Texto corto para las tarjetas de la lista de ediciones.
  String? shortLabel(DateTime now) {
    switch (phaseAt(now)) {
      case FairPhase.upcoming:
        final today = DateTime(now.year, now.month, now.day);
        final days = start.difference(today).inDays;
        return days <= 1 ? '¡Empieza mañana!' : 'Faltan $days días';
      case FairPhase.running:
        return 'En marcha · día ${dayNumber(now)}';
      case FairPhase.finished:
        return null;
    }
  }
}

/// Tarjeta con la cuenta atrás hasta la feria (días, horas, minutos y
/// segundos). Durante la feria muestra en qué día va; al terminar no se
/// muestra.
class EditionCountdownCard extends StatefulWidget {
  const EditionCountdownCard({required this.edition, super.key});

  final Map<String, dynamic> edition;

  @override
  State<EditionCountdownCard> createState() => _EditionCountdownCardState();
}

class _EditionCountdownCardState extends State<EditionCountdownCard> {
  DateTime _now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() => _now = DateTime.now()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final schedule = FairSchedule.tryOf(widget.edition);
    if (schedule == null) return const SizedBox.shrink();
    final phase = schedule.phaseAt(_now);
    if (phase == FairPhase.finished) return const SizedBox.shrink();
    // Una edición archivada ya está cerrada: no tiene cuenta atrás.
    if (widget.edition['archived_at'] != null) return const SizedBox.shrink();
    // En el móvil, la tarjeta va algo más compacta.
    final phone = MediaQuery.sizeOf(context).width < 600;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(phone ? 18 : 24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          // Acento cálido: resalta sobre el fondo de noche.
          colors: [Color(0xFFB8452A), AppColors.terracotta, AppColors.mustard],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.terracotta.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Las banderitas no paran de mecerse (salvo con animaciones
          // reducidas, que AnimatedBunting ya respeta).
          Positioned(
            top: -2,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: AnimatedBunting(
                flagCount: 13,
                height: phone ? 20 : 30,
                sag: 0.5,
              ),
            ),
          ),
          Padding(
            padding: phone
                ? const EdgeInsets.fromLTRB(12, 22, 12, 11)
                : const EdgeInsets.fromLTRB(18, 34, 18, 18),
            child: phase == FairPhase.upcoming
                ? _upcoming(schedule, phone)
                : _running(schedule, phone),
          ),
        ],
      ),
    );
  }

  Widget _upcoming(FairSchedule schedule, bool phone) {
    final left = schedule.start.difference(_now);
    final title = widget.edition['title'] as String? ?? 'el festival';
    return Semantics(
      label:
          'Faltan ${left.inDays} días, ${left.inHours % 24} horas y '
          '${left.inMinutes % 60} minutos para $title',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Eyebrow('CUENTA ATRÁS'),
          SizedBox(height: phone ? 2 : 4),
          Text(
            'Para que empiece $title',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: phone ? 14 : 17,
              height: 1.2,
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: phone ? 8 : 14),
          Row(
            children: [
              _TimeTile(value: left.inDays, label: 'días', pad: false),
              SizedBox(width: phone ? 5 : 8),
              _TimeTile(value: left.inHours % 24, label: 'horas'),
              SizedBox(width: phone ? 5 : 8),
              _TimeTile(value: left.inMinutes % 60, label: 'min'),
              SizedBox(width: phone ? 5 : 8),
              _TimeTile(value: left.inSeconds % 60, label: 'seg'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _running(FairSchedule schedule, bool phone) {
    final day = schedule.dayNumber(_now);
    final total = schedule.totalDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow('HOY'),
        const SizedBox(height: 4),
        Text(
          '¡${widget.edition['title'] as String? ?? 'El festival'} está en marcha!',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: phone ? 17 : 20,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Día $day de $total',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: phone ? 9 : 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: day / total,
            minHeight: phone ? 6 : 8,
            color: AppColors.flagYellow,
            backgroundColor: Colors.white.withValues(alpha: 0.2),
          ),
        ),
      ],
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      color: Colors.white.withValues(alpha: 0.75),
      fontSize: MediaQuery.sizeOf(context).width < 600 ? 10.5 : 11.5,
      letterSpacing: 1.4,
      fontWeight: FontWeight.w800,
    ),
  );
}

/// Casilla de la cuenta atrás; el número entra desde arriba al cambiar.
class _TimeTile extends StatelessWidget {
  const _TimeTile({required this.value, required this.label, this.pad = true});

  final int value;
  final String label;
  final bool pad;

  @override
  Widget build(BuildContext context) {
    final text = pad ? value.toString().padLeft(2, '0') : '$value';
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(vertical: phone ? 4 : 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(phone ? 11 : 16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Column(
          children: [
            ClipRect(
              child: AnimatedSwitcher(
                duration: AppMotion.medium,
                transitionBuilder: (child, animation) {
                  final entering = child.key == ValueKey(text);
                  final offset = Tween<Offset>(
                    begin: Offset(0, entering ? -0.6 : 0.6),
                    end: Offset.zero,
                  ).animate(animation);
                  return SlideTransition(
                    position: offset,
                    child: FadeTransition(opacity: animation, child: child),
                  );
                },
                child: Text(
                  text,
                  key: ValueKey(text),
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: phone ? 18 : 26,
                    height: 1.1,
                    fontWeight: FontWeight.w900,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: phone ? 9.5 : 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
