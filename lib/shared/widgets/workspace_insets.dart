import 'package:flutter/widgets.dart';

/// Espacio que las pestañas de una edición deben reservar arriba (cabecera
/// superpuesta) y abajo (barra de navegación flotante).
///
/// Fuera del espacio de trabajo no hay [WorkspaceInsets] y ambos valen 0,
/// así que las pestañas se ven igual que antes cuando se usan solas.
class WorkspaceInsets extends InheritedWidget {
  const WorkspaceInsets({
    required super.child,
    this.top = 0,
    this.bottom = 0,
    super.key,
  });

  final double top;
  final double bottom;

  static WorkspaceInsets? _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkspaceInsets>();

  static double topOf(BuildContext context) => _of(context)?.top ?? 0;
  static double bottomOf(BuildContext context) => _of(context)?.bottom ?? 0;

  /// True cuando la pestaña está dentro del espacio de trabajo con cabecera.
  static bool hasHeader(BuildContext context) => topOf(context) > 0;

  @override
  bool updateShouldNotify(WorkspaceInsets oldWidget) =>
      oldWidget.top != top || oldWidget.bottom != bottom;
}
