import 'package:material_ui/material_ui.dart';

import '../constants/catalog.dart';

/// Icono dentro de un cuadrado redondeado con el color de una categoría,
/// cuenta o meta.
class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({
    super.key,
    required this.icon,
    required this.color,
    this.size = 40,
    this.iconSize,
  });

  /// Construye el avatar a partir del índice de icono y el color guardados en
  /// la base de datos.
  CategoryAvatar.fromIndex({
    super.key,
    required int iconIndex,
    required int colorValue,
    this.size = 40,
    this.iconSize,
  })  : icon = iconAt(iconIndex),
        color = Color(colorValue);

  final IconData icon;
  final Color color;
  final double size;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final foreground = dark
        ? Color.lerp(color, Colors.white, 0.45) ?? color
        : color;
    final background = color.withValues(alpha: dark ? 0.24 : 0.12);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize ?? size * 0.52, color: foreground),
    );
  }
}
