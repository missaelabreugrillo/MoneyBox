import 'package:material_ui/material_ui.dart';

import '../theme/context_x.dart';
import 'motion.dart';
import 'surface_card.dart';

/// Tarjeta con un indicador grande: título, valor, icono y un detalle
/// opcional (por ejemplo, la variación respecto al mes anterior).
///
/// Si se indica [valueCents] y [currencyCode], el importe se anima desde cero
/// (o desde el valor anterior) cada vez que cambia.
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
    this.valueCents,
    this.currencyCode,
    this.showPlus = false,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String? subtitle;
  final IconData? subtitleIcon;
  final Color? subtitleColor;
  final Color? valueColor;
  final int? valueCents;
  final String? currencyCode;
  final bool showPlus;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final accent = dark
        ? Color.lerp(color, Colors.white, 0.35) ?? color
        : color;
    final valueStyle = context.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w800,
      fontSize: 23,
      letterSpacing: -0.5,
      color: valueColor ?? context.colors.onSurface,
    );
    final cents = valueCents;
    final currency = currencyCode;

    return SurfaceCard(
      hoverable: true,
      padding: const EdgeInsets.all(18),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            top: -36,
            child: IgnorePointer(
              child: Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      color.withValues(alpha: dark ? 0.16 : 0.09),
                      color.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      color.withValues(alpha: dark ? 0.30 : 0.16),
                      color.withValues(alpha: dark ? 0.16 : 0.07),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: color.withValues(alpha: dark ? 0.32 : 0.16),
                  ),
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
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: cents != null && currency != null
                    ? AnimatedMoneyText(
                        cents: cents,
                        currencyCode: currency,
                        showPlus: showPlus,
                        style: valueStyle,
                      )
                    : Text(value, maxLines: 1, style: valueStyle),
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
        ],
      ),
    );
  }
}
