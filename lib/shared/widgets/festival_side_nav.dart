import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import 'festival_nav_bar.dart';

/// Menú lateral del ordenador, al estilo de Instagram: una columna de iconos
/// pegada a la izquierda que, al pasar el ratón por encima, se despliega
/// sobre el contenido y muestra también el nombre de cada destino.
///
/// Debajo de los destinos va el perfil, con la inicial del usuario.
class FestivalSideNav extends StatefulWidget {
  const FestivalSideNav({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.profileName,
    required this.onProfile,
    this.profileImageUrl,
    super.key,
  });

  final List<FestivalNavItem> items;
  final int? selectedIndex;
  final ValueChanged<int> onSelected;

  /// Nombre del usuario, para la inicial del círculo del perfil.
  final String profileName;

  /// Foto de perfil; sin ella se ve la inicial.
  final String? profileImageUrl;
  final VoidCallback onProfile;

  /// Ancho plegado (solo iconos). El contenido reserva este hueco.
  static const collapsedWidth = 76.0;
  static const _expandedWidth = 216.0;
  static const _itemHeight = 52.0;

  @override
  State<FestivalSideNav> createState() => _FestivalSideNavState();
}

class _FestivalSideNavState extends State<FestivalSideNav> {
  bool _open = false;

  void _setOpen(bool value) {
    if (_open != value) setState(() => _open = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220);
    const radius = 26.0;
    final initial = widget.profileName.trim().isEmpty
        ? '?'
        : String.fromCharCode(widget.profileName.trim().runes.first)
              .toUpperCase();

    return MouseRegion(
      onEnter: (_) => _setOpen(true),
      onExit: (_) => _setOpen(false),
      child: FocusTraversalGroup(
        child: Focus(
          // Con el teclado también se despliega al entrar con el tabulador.
          canRequestFocus: false,
          onFocusChange: _setOpen,
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            width: _open
                ? FestivalSideNav._expandedWidth
                : FestivalSideNav.collapsedWidth,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: _open ? 0.28 : 0.16),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < widget.items.length; i++) ...[
                            if (i > 0) const SizedBox(height: 6),
                            _SideItem(
                              open: _open,
                              duration: duration,
                              label: widget.items[i].label,
                              selected: i == widget.selectedIndex,
                              leading: Icon(
                                i == widget.selectedIndex
                                    ? widget.items[i].activeIcon
                                    : widget.items[i].icon,
                                size: 25,
                                color: i == widget.selectedIndex
                                    ? Colors.white
                                    : AppColors.inkSoft,
                              ),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                widget.onSelected(i);
                              },
                            ),
                          ],
                          // El perfil, separado por una línea fina.
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 6,
                            ),
                            child: Divider(
                              height: 1,
                              thickness: 1,
                              color: AppColors.ink.withValues(alpha: 0.08),
                            ),
                          ),
                          _SideItem(
                            open: _open,
                            duration: duration,
                            label: 'Mi perfil',
                            selected: false,
                            leading: CircleAvatar(
                              radius: 15,
                              backgroundColor: const Color(0xFFE7F2DF),
                              foregroundImage: widget.profileImageUrl == null
                                  ? null
                                  : NetworkImage(widget.profileImageUrl!),
                              // Si la foto falla, queda la inicial debajo.
                              onForegroundImageError:
                                  widget.profileImageUrl == null
                                  ? null
                                  : (_, _) {},
                              child: Text(
                                initial,
                                style: const TextStyle(
                                  color: AppColors.greenDeep,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            onTap: widget.onProfile,
                          ),
                        ],
                      ),
                    ),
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

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.open,
    required this.duration,
    required this.label,
    required this.selected,
    required this.leading,
    required this.onTap,
  });

  final bool open;
  final Duration duration;
  final String label;
  final bool selected;
  final Widget leading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: duration,
        height: FestivalSideNav._itemHeight,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: selected
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.greenLight, AppColors.green],
                )
              : null,
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppColors.green.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          hoverColor: selected
              ? Colors.transparent
              : AppColors.mint.withValues(alpha: 0.35),
          splashColor: AppColors.mint.withValues(alpha: 0.5),
          child: Row(
            children: [
              // Icono siempre en el mismo sitio, plegado o desplegado.
              SizedBox(width: 56, child: Center(child: leading)),
              Expanded(
                child: AnimatedOpacity(
                  duration: duration,
                  opacity: open ? 1 : 0,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: TextStyle(
                      color: selected ? Colors.white : AppColors.ink,
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
