import 'package:material_ui/material_ui.dart';

import '../theme/context_x.dart';
import 'motion.dart';

/// Mensaje amigable para listas vacías, con una acción opcional.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = context.isDark;
    final circle = compact ? 52.0 : 68.0;
    return Center(
      child: FadeSlideIn(
        duration: AppMotion.medium,
        offset: const Offset(0, 0.05),
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: compact ? 20 : 44,
            horizontal: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: circle,
                height: circle,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      colors.primary.withValues(alpha: dark ? 0.26 : 0.14),
                      colors.primary.withValues(alpha: dark ? 0.10 : 0.055),
                    ],
                  ),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: dark ? 0.30 : 0.16),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colors.primary.withValues(
                        alpha: dark ? 0.16 : 0.10,
                      ),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Icon(
                  icon,
                  size: compact ? 25 : 31,
                  color: colors.primary,
                ),
              ),
              SizedBox(height: compact ? 12 : 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: context.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: compact ? 14.5 : 16,
                ),
              ),
              if (message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: context.mutedColor,
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              if (action != null)
                Padding(padding: const EdgeInsets.only(top: 16), child: action),
            ],
          ),
        ),
      ),
    );
  }
}
