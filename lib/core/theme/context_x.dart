import 'package:material_ui/material_ui.dart';

/// Atajos para acceder a los colores y estilos del tema desde cualquier widget.
extension BuildContextX on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;

  ColorScheme get colorScheme => Theme.of(this).colorScheme;

  TextTheme get textTheme => Theme.of(this).textTheme;

  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// Color de fondo de las tarjetas.
  Color get cardColor => Theme.of(this).cardTheme.color ?? colors.surfaceContainerLowest;

  /// Color de bordes y separadores.
  Color get borderColor => isDark
      ? colors.outlineVariant.withValues(alpha: 0.35)
      : const Color(0xFFE2E8F0);

  /// Color para textos secundarios.
  Color get mutedColor => colors.onSurfaceVariant;

  /// Fondo para campos de formulario y bloques hundidos.
  Color get subtleFill => isDark
      ? colors.surfaceContainerHighest.withValues(alpha: 0.4)
      : const Color(0xFFF8FAFC);
}
