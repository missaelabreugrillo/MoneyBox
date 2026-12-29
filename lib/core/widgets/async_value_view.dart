import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/context_x.dart';

/// Muestra [builder] cuando el [AsyncValue] ya tiene datos, un indicador de
/// carga mientras espera y un mensaje de error si algo falla.
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({
    super.key,
    required this.value,
    required this.builder,
    this.loading,
  });

  final AsyncValue<T> value;
  final Widget Function(BuildContext context, T data) builder;
  final Widget? loading;

  @override
  Widget build(BuildContext context) {
    if (value.hasError) {
      return ErrorView(message: value.error.toString());
    }
    if (value.hasValue) {
      return builder(context, value.requireValue);
    }
    return loading ??
        const Center(
          child: Padding(
            padding: EdgeInsets.all(48),
            child: CircularProgressIndicator(),
          ),
        );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.compact = false});

  final String message;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.error_outline_rounded, size: compact ? 24 : 40, color: context.colors.error),
        SizedBox(height: compact ? 6 : 12),
        Text(
          'Algo ha salido mal',
          style: context.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          message,
          textAlign: TextAlign.center,
          style: context.textTheme.bodyMedium?.copyWith(color: context.mutedColor),
        ),
      ],
    );
    if (compact) return content;
    return Center(child: Padding(padding: const EdgeInsets.all(32), child: content));
  }
}
