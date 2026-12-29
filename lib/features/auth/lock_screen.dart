import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/context_x.dart';
import '../../core/widgets/admin_avatar.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/form_dialog.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/services/pin_hasher.dart';

/// Decide si se muestra la aplicación o la pantalla de bloqueo.
///
/// - Mientras se lee el perfil se muestra una pantalla de carga (así nunca se
///   alcanza a ver la aplicación antes de pedir el PIN).
/// - Si el administrador tiene PIN y la sesión aún no está desbloqueada, se
///   muestra [LockScreen].
/// - En cualquier otro caso (sin PIN, o ya desbloqueada) se muestra [child].
class AccessGate extends ConsumerWidget {
  const AccessGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(adminProfileProvider);
    final unlocked = ref.watch(sessionUnlockedProvider);

    return profileAsync.when(
      loading: () => const _GateSplash(),
      // Si por algún motivo no se puede leer el perfil, no dejamos la
      // aplicación inaccesible: se muestra directamente.
      error: (error, stackTrace) => child,
      data: (profile) {
        final hasPin = profile?.pinHash != null && profile?.pinSalt != null;
        if (hasPin && !unlocked) {
          // [AccessGate] vive por encima del Navigator de la aplicación, así
          // que la pantalla de bloqueo necesita su propio Navigator para
          // tener un Overlay (lo exigen los campos de texto) y soporte de
          // foco/atajos. Mientras está bloqueada, la aplicación ni siquiera
          // se construye.
          return Navigator(
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
              pageBuilder: (_, _, _) => LockScreen(profile: profile!),
            ),
          );
        }
        return child;
      },
    );
  }
}

class _GateSplash extends StatelessWidget {
  const _GateSplash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.6,
            color: context.colors.primary,
          ),
        ),
      ),
    );
  }
}

/// Pantalla de bloqueo: pide el PIN de 6 dígitos del administrador.
///
/// No hay botón de desbloqueo: el PIN se escribe en seis casillas que se van
/// marcando con un asterisco y, al completar las seis, se comprueba solo.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, required this.profile});

  final AdminProfile profile;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String? _error;
  bool _checking = false;
  Timer? _verifyTimer;

  /// Pequeña pausa para que se vea la sexta casilla iluminada antes de
  /// comprobar el PIN.
  static const Duration _autoVerifyDelay = Duration(milliseconds: 140);

  @override
  void dispose() {
    _verifyTimer?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onPinChanged(String value) {
    _verifyTimer?.cancel();
    setState(() {
      if (_error != null) _error = null;
    });
    if (value.length == PinHasher.pinLength) {
      _verifyTimer = Timer(_autoVerifyDelay, _verify);
    }
  }

  Future<void> _verify() async {
    if (_checking) return;
    final pin = _controller.text;
    if (!PinHasher.isValidFormat(pin)) {
      setState(() => _error = 'El PIN debe tener exactamente 6 dígitos.');
      _focusNode.requestFocus();
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final valid = await ref.read(databaseProvider).adminDao.verifyPin(pin);
    if (!mounted) return;
    if (valid) {
      ref.read(sessionUnlockedProvider.notifier).unlock();
      return;
    }
    _controller.clear();
    setState(() {
      _checking = false;
      _error = 'PIN incorrecto. Inténtalo de nuevo.';
    });
    // El campo se deshabilita mientras se comprueba el PIN; hasta que no se
    // reconstruye no se puede volver a enfocar, así que lo pedimos al terminar
    // el frame para que el usuario pueda escribir directamente otro intento.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final pin = _controller.text;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [const Color(0xFF0B1F1D), colors.surface]
                : [const Color(0xFFE3F3F0), const Color(0xFFF4F6F9)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(32, 34, 32, 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: AppLogo(size: 44)),
                      const SizedBox(height: 20),
                      Center(
                        child: AdminAvatar(
                          name: widget.profile.name,
                          photo: widget.profile.photo,
                          size: 92,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Hola, ${widget.profile.name}',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 22,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Escribe tu PIN de 6 dígitos para acceder a MoneyBox.',
                        textAlign: TextAlign.center,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: context.mutedColor,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 24),
                      _buildPinBoxes(context, pin),
                      if (_error != null) DialogErrorText(_error!),
                      if (_checking)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colors.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Comprobando…',
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: context.mutedColor,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            size: 15,
                            color: context.mutedColor,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Tus datos siguen guardados solo en este equipo.',
                              style: context.textTheme.bodySmall?.copyWith(
                                color: context.mutedColor,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Seis casillas del PIN y, por encima, un campo de texto invisible que
  /// recibe la escritura del teclado (también pegar o borrar).
  Widget _buildPinBoxes(BuildContext context, String pin) {
    const gap = 8.0;
    const boxWidth = 46.0;
    return SizedBox(
      height: 60,
      child: Stack(
        children: [
          Positioned.fill(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < PinHasher.pinLength; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      right: i == PinHasher.pinLength - 1 ? 0 : gap,
                    ),
                    child: _PinBox(
                      key: ValueKey('pin_box_$i'),
                      width: boxWidth,
                      filled: i < pin.length,
                      next: i == pin.length && !_checking,
                      hasError: _error != null,
                    ),
                  ),
              ],
            ),
          ),
          Positioned.fill(
            child: Semantics(
              label: 'PIN de acceso de 6 dígitos',
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  autofocus: true,
                  enabled: !_checking,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: PinHasher.pinLength,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(PinHasher.pinLength),
                  ],
                  decoration: const InputDecoration(
                    counterText: '',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: _onPinChanged,
                  onSubmitted: (_) {
                    _verifyTimer?.cancel();
                    _verify();
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Una casilla del PIN: vacía, iluminada con un asterisco cuando tiene dígito
/// o marcada en rojo si el PIN introducido no era correcto.
class _PinBox extends StatelessWidget {
  const _PinBox({
    super.key,
    required this.width,
    required this.filled,
    required this.next,
    required this.hasError,
  });

  final double width;
  final bool filled;
  final bool next;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final Color borderColor;
    final Color fillColor;
    if (hasError) {
      borderColor = colors.error;
      fillColor = colors.error.withValues(alpha: 0.08);
    } else if (filled) {
      borderColor = colors.primary;
      fillColor = colors.primary.withValues(alpha: context.isDark ? 0.28 : 0.10);
    } else if (next) {
      borderColor = colors.primary.withValues(alpha: 0.6);
      fillColor = context.subtleFill;
    } else {
      borderColor = context.borderColor;
      fillColor = context.subtleFill;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      width: width,
      height: 58,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: borderColor,
          width: filled || next || hasError ? 1.8 : 1.2,
        ),
        boxShadow: filled && !hasError
            ? [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.18),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: AnimatedScale(
        scale: filled ? 1 : 0.5,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: Text(
          filled ? '*' : '',
          style: TextStyle(
            fontSize: 30,
            height: 1.15,
            fontWeight: FontWeight.w800,
            color: hasError ? colors.error : colors.primary,
          ),
        ),
      ),
    );
  }
}
