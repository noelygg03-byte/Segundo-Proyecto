import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';

class FestivalNavItem {
  const FestivalNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// Barra de navegación flotante con aspecto de cristal esmerilado.
///
/// Un indicador verde se desliza hasta el destino activo; el icono pasa de
/// contorno a relleno con un pequeño rebote. Con [direction] vertical se usa
/// como rail lateral en pantallas grandes.
class FestivalNavBar extends StatelessWidget {
  const FestivalNavBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.direction = Axis.horizontal,
    this.onProfile,
    this.profileName = '',
    this.profileImageUrl,
    super.key,
  });

  final List<FestivalNavItem> items;

  /// Destino activo; null si ninguno lo está.
  final int? selectedIndex;
  final ValueChanged<int> onSelected;
  final Axis direction;

  /// Si se da, la barra horizontal termina con el perfil (foto o inicial),
  /// como Instagram. No es un destino: abre «Mi perfil».
  final VoidCallback? onProfile;
  final String profileName;
  final String? profileImageUrl;

  bool get _hasProfile => _horizontal && onProfile != null;

  static const barHeight = 68.0;

  /// En el móvil la barra es más fina, como la de Instagram.
  static const phoneBarHeight = 50.0;
  static const railWidth = 88.0;
  static const railSlot = 72.0;
  static const _inset = 6.0;

  static bool _isPhone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 600;

  static double barHeightOf(BuildContext context) =>
      _isPhone(context) ? phoneBarHeight : barHeight;

  /// Espacio que la barra ocupa sobre el contenido (barra + margen).
  static double overlapOf(BuildContext context) =>
      barHeightOf(context) + 12 + MediaQuery.paddingOf(context).bottom + 12;

  bool get _horizontal => direction == Axis.horizontal;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final phone = _horizontal && _isPhone(context);
    final height = phone ? phoneBarHeight : barHeight;
    final radius = phone ? 22.0 : 28.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: AppColors.greenDeep.withValues(alpha: 0.16),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.84),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: _horizontal
                  ? SizedBox(
                      height: height,
                      child: LayoutBuilder(
                        builder: (context, c) => _content(
                          c.maxWidth / (items.length + (_hasProfile ? 1 : 0)),
                          reduceMotion,
                          height,
                          phone,
                        ),
                      ),
                    )
                  : SizedBox(
                      width: railWidth,
                      height: railSlot * items.length + _inset * 2,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: _inset),
                        child: _content(
                          railSlot,
                          reduceMotion,
                          barHeight,
                          false,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(double slot, bool reduceMotion, double height, bool phone) {
    final index = selectedIndex;
    final inset = phone ? 4.0 : _inset;
    return Stack(
      children: [
        if (index != null)
          AnimatedPositioned(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 460),
            // Curva con un leve rebote final, como un muelle.
            curve: const Cubic(0.3, 1.32, 0.6, 1),
            left: _horizontal ? slot * index + inset : inset,
            top: _horizontal ? inset : slot * index + 2,
            width: _horizontal ? slot - inset * 2 : railWidth - inset * 2,
            height: _horizontal ? height - inset * 2 : slot - 4,
            child: _Indicator(radius: phone ? 18 : 22),
          ),
        Flex(
          direction: direction,
          children: [
            for (var i = 0; i < items.length; i++)
              SizedBox(
                width: _horizontal ? slot : railWidth,
                height: _horizontal ? height : slot,
                child: _NavButton(
                  item: items[i],
                  selected: i == index,
                  compact: phone,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelected(i);
                  },
                ),
              ),
            if (_hasProfile)
              SizedBox(
                width: slot,
                height: height,
                child: _ProfileButton(
                  name: profileName,
                  imageUrl: profileImageUrl,
                  size: phone ? 28 : 30,
                  onTap: onProfile!,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Último hueco de la barra: la foto de perfil (o la inicial) en un
/// círculo, que abre «Mi perfil».
class _ProfileButton extends StatelessWidget {
  const _ProfileButton({
    required this.name,
    required this.imageUrl,
    required this.size,
    required this.onTap,
  });

  final String name;
  final String? imageUrl;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : String.fromCharCode(trimmed.runes.first).toUpperCase();
    return Tooltip(
      message: 'Mi perfil',
      child: Semantics(
        button: true,
        label: 'Mi perfil',
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          containedInkWell: true,
          highlightShape: BoxShape.rectangle,
          borderRadius: BorderRadius.circular(22),
          splashColor: AppColors.mint.withValues(alpha: 0.5),
          child: Center(
            child: Container(
              width: size,
              height: size,
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.inkSoft, width: 1.5),
              ),
              child: CircleAvatar(
                backgroundColor: const Color(0xFFE7F2DF),
                foregroundImage: imageUrl == null
                    ? null
                    : NetworkImage(imageUrl!),
                // Si la foto falla, queda la inicial debajo.
                onForegroundImageError: imageUrl == null ? null : (_, _) {},
                child: Text(
                  initial,
                  style: TextStyle(
                    color: AppColors.greenDeep,
                    fontSize: size * 0.42,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Indicator extends StatelessWidget {
  const _Indicator({required this.radius});

  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.greenLight, AppColors.green],
      ),
      boxShadow: [
        BoxShadow(
          color: AppColors.green.withValues(alpha: 0.35),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    // Banderita amarilla colgando del borde superior.
    child: const Align(
      alignment: Alignment.topCenter,
      child: CustomPaint(size: Size(10, 7), painter: _PennantPainter()),
    ),
  );
}

class _PennantPainter extends CustomPainter {
  const _PennantPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = AppColors.flagYellow);
  }

  @override
  bool shouldRepaint(covariant _PennantPainter oldDelegate) => false;
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final FestivalNavItem item;
  final bool selected;
  final VoidCallback onTap;

  /// Versión fina de la barra en el móvil: solo iconos, como Instagram (el
  /// nombre sale al mantener pulsado y lo leen los lectores de pantalla).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : AppColors.inkSoft;
    final button = Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(22),
        splashColor: AppColors.mint.withValues(alpha: 0.5),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.08 : 1,
              duration: AppMotion.medium,
              curve: Curves.easeOutBack,
              child: AnimatedSwitcher(
                duration: AppMotion.medium,
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: Tween<double>(begin: 0.6, end: 1).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutBack,
                    ),
                  ),
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: Icon(
                  selected ? item.activeIcon : item.icon,
                  key: ValueKey(selected),
                  size: compact ? 25 : 24,
                  color: color,
                ),
              ),
            ),
            if (!compact) ...[
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: AppMotion.medium,
                style: TextStyle(
                  fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                  fontSize: 11.5,
                  height: 1.1,
                  letterSpacing: 0.1,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: color,
                ),
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return compact ? Tooltip(message: item.label, child: button) : button;
  }
}
