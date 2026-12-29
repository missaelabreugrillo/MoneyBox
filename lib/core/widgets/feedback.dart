import 'package:material_ui/material_ui.dart';

/// Muestra un aviso breve en la parte inferior de la ventana.
void showAppSnack(BuildContext context, String message, {bool isError = false}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: Duration(seconds: isError ? 5 : 3),
      content: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: isError ? const Color(0xFFFCA5A5) : const Color(0xFF86EFAC),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}

/// Muestra un error. Los [ValidationException] ya traen un texto pensado para
/// el usuario; cualquier otro error se muestra con un prefijo genérico.
void showErrorSnack(BuildContext context, Object error) {
  showAppSnack(context, error.toString(), isError: true);
}
