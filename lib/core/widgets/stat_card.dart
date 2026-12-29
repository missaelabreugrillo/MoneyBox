import 'package:material_ui/material_ui.dart';

import '../theme/context_x.dart';
import 'surface_card.dart';

/// Tarjeta con un indicador grande: título, valor, icono y un detalle
/// opcional (por ejemplo, la variación respecto al mes anterior).
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.subtitle,
    this.subtitleIcon,
    this.subtitleColor,
    this.valueColor,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String? subtitle;
  final IconData? subtitleIcon;
  final Color? subtitleColor;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final accent = dark ? Color.lerp(color, Colors.white, 0.35) ?? color : color;
    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: dark ? 0.22 : 0.11),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: accent),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.mutedColor,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: context.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 23,
                letterSpacing: -0.4,
                color: valueColor ?? context.colors.onSurface,
              ),
            ),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  if (subtitleIcon != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(
                        subtitleIcon,
                        size: 14,
                        color: subtitleColor ?? context.mutedColor,
                      ),
                    ),
                  Expanded(
                    child: Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: subtitleColor ?? context.mutedColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
