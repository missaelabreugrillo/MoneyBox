import 'package:material_ui/material_ui.dart';

import '../theme/context_x.dart';
import 'motion.dart';

/// Marco común de todos los formularios en ventana modal: título, contenido
/// desplazable y fila de botones de acción.
class FormDialog extends StatelessWidget {
  const FormDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    required this.actions,
    this.maxWidth = 470,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: FadeSlideIn(
        duration: AppMotion.medium,
        offset: const Offset(0, 0.025),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: context.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 19,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      subtitle!,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.mutedColor,
                        fontSize: 13,
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.zero,
                    child: child,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 10,
                  runSpacing: 8,
                  children: actions,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Recuadro rojo para mostrar un error de validación dentro de un formulario.
class DialogErrorText extends StatelessWidget {
  const DialogErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final error = context.colors.error;
    return FadeSlideIn(
      duration: AppMotion.fast,
      offset: const Offset(0, -0.2),
      child: Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: error.withValues(alpha: 0.25)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, size: 18, color: error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: error, fontSize: 13, height: 1.3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
