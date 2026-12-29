import 'package:material_ui/material_ui.dart';

import '../constants/catalog.dart';
import '../theme/context_x.dart';

/// Selector de color de la paleta de la aplicación.
class ColorPicker extends StatelessWidget {
  const ColorPicker({
    super.key,
    required this.selectedValue,
    required this.onChanged,
  });

  /// Color seleccionado como entero ARGB (el mismo formato que guarda la BD).
  final int selectedValue;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final outline = context.colors.onSurface;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final color in kColorPalette)
          _ColorDot(
            color: color,
            selected: color.toARGB32() == selectedValue,
            outline: outline,
            onTap: () => onChanged(color.toARGB32()),
          ),
      ],
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.selected,
    required this.outline,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final Color outline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Elegir este color',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: selected
                ? Border.all(color: outline, width: 2.5)
                : Border.all(color: Colors.black.withValues(alpha: 0.06)),
          ),
          alignment: Alignment.center,
          child: selected
              ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
              : null,
        ),
      ),
    );
  }
}

/// Selector de icono dentro del catálogo de la aplicación.
class IconPicker extends StatelessWidget {
  const IconPicker({
    super.key,
    required this.selectedIndex,
    required this.colorValue,
    required this.onChanged,
  });

  final int selectedIndex;
  final int colorValue;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final baseColor = Color(colorValue);
    final dark = context.isDark;
    final selectedForeground = dark
        ? Color.lerp(baseColor, Colors.white, 0.55) ?? baseColor
        : baseColor;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < kIconCatalog.length; i++)
          Tooltip(
            message: kIconCatalog[i].label,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onChanged(i),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: i == selectedIndex
                      ? baseColor.withValues(alpha: dark ? 0.26 : 0.14)
                      : context.subtleFill,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: i == selectedIndex ? baseColor : context.borderColor,
                    width: i == selectedIndex ? 1.6 : 1,
                  ),
                ),
                child: Icon(
                  kIconCatalog[i].icon,
                  size: 20,
                  color: i == selectedIndex
                      ? selectedForeground
                      : context.mutedColor,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
