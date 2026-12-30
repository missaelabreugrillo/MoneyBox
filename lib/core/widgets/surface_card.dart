import 'package:material_ui/material_ui.dart';

import '../theme/context_x.dart';
import 'motion.dart';

/// Contenedor con el aspecto de tarjeta de la aplicación (borde suave,
/// esquinas redondeadas y una sombra muy ligera). Es la base de
/// [SectionCard] y de las tablas.
///
/// Con [hoverable] la tarjeta se eleva ligeramente y resalta su borde al pasar
/// el ratón, para las tarjetas sobre las que se puede pulsar.
class SurfaceCard extends StatefulWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding,
    this.hoverable = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool hoverable;

  @override
  State<SurfaceCard> createState() => _SurfaceCardState();
}

class _SurfaceCardState extends State<SurfaceCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = context.isDark;
    final content = widget.padding == null
        ? widget.child
        : Padding(padding: widget.padding!, child: widget.child);
    final reduceMotion = reduceMotionOf(context);
    final lifted = widget.hoverable && _hovered && !reduceMotion;
    final borderColor = lifted
        ? colors.primary.withValues(alpha: dark ? 0.55 : 0.42)
        : context.borderColor;
    final radius = BorderRadius.circular(18);

    final card = AnimatedContainer(
      duration: reduceMotion ? Duration.zero : AppMotion.fast,
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, lifted ? -2 : 0, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: radius,
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.22 : 0.045),
            blurRadius: lifted ? 20 : 12,
            offset: Offset(0, lifted ? 8 : 4),
          ),
          if (lifted)
            BoxShadow(
              color: colors.primary.withValues(alpha: dark ? 0.16 : 0.10),
              blurRadius: 22,
              offset: const Offset(0, 6),
            ),
        ],
      ),
      child: content,
    );

    if (!widget.hoverable) return card;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: card,
    );
  }
}

/// Tarjeta con título opcional, subtítulo y un widget a la derecha.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final hasHeader = title != null || trailing != null;
    return SurfaceCard(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasHeader)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (title != null)
                          Text(
                            title!,
                            style: context.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 15.5,
                              letterSpacing: -0.1,
                            ),
                          ),
                        if (subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              subtitle!,
                              style: context.textTheme.bodySmall?.copyWith(
                                color: context.mutedColor,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          child,
        ],
      ),
    );
  }
}
