/// Error de validación con un mensaje pensado para mostrarse al usuario.
class ValidationException implements Exception {
  const ValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Se lanza al intentar borrar una cuenta que tiene movimientos o reglas.
class AccountInUseException extends ValidationException {
  const AccountInUseException()
      : super(
          'No se puede eliminar la cuenta porque tiene movimientos o pagos '
          'recurrentes asociados. Puedes desactivarla para ocultarla.',
        );
}
