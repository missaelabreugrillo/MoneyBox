import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/context_x.dart';
import '../../core/widgets/admin_avatar.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/motion.dart';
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
        final locked = hasPin && !unlocked;
        final reduceMotion = reduceMotionOf(context);

        // Transición suave entre la pantalla de bloqueo y la aplicación.
        return AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : AppMotion.slow,
          switchInCurve: AppMotion.curve,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            final curved = animation.drive(CurveTween(curve: AppMotion.curve));
            return FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.985, end: 1).animate(curved),
                child: child,
              ),
            );
          },
          child: locked
              ? KeyedSubtree(
                  key: const ValueKey('lock_screen'),
                  // [AccessGate] vive por encima del Navigator de la
                  // aplicación, así que la pantalla de bloqueo necesita su
                  // propio Navigator para tener un Overlay (lo exigen los
                  // campos de texto) y soporte de foco/atajos. Mientras está
                  // bloqueada, la aplicación ni siquiera se construye.
                  child: Navigator(
                    onGenerateRoute: (_) => PageRouteBuilder<void>(
                      transitionDuration: Duration.zero,
                      reverseTransitionDuration: Duration.zero,
                      pageBuilder: (_, _, _) => LockScreen(profile: profile!),
                    ),
                  ),
                )
              : KeyedSubtree(key: const ValueKey('unlocked_app'), child: child),
        );
      },
    );
  }
}

class _GateSplash extends StatelessWidget {
  const _GateSplash();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final reduceMotion = reduceMotionOf(context);
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _LockBackdrop(),
          Center(
            child: FadeSlideIn(
              duration: AppMotion.slow,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppLogo(size: 60),
                  const SizedBox(height: 18),
                  Text(
                    'MoneyBox',
                    style: context.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 21,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: 132,
                    height: 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 900),
                        curve: AppMotion.curve,
                        builder: (context, value, _) => LinearProgressIndicator(
                          value: value * 0.92,
                          minHeight: 4,
                          backgroundColor: colors.primary.withValues(
                            alpha: 0.16,
                          ),
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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

class _LockScreenState extends ConsumerState<LockScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String? _error;
  bool _checking = false;
  Timer? _verifyTimer;

  late final AnimationController _shakeController;
  late final Animation<double> _shake;

  /// Pequeña pausa para que se vea la sexta casilla iluminada antes de
  /// comprobar el PIN.
  static const Duration _autoVerifyDelay = Duration(milliseconds: 140);

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );
    _shake = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -10), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -10, end: 9), weight: 1.4),
      TweenSequenceItem(tween: Tween(begin: 9, end: -7), weight: 1.3),
      TweenSequenceItem(tween: Tween(begin: -7, end: 5), weight: 1.1),
      TweenSequenceItem(tween: Tween(begin: 5, end: -2), weight: 0.9),
      TweenSequenceItem(tween: Tween(begin: -2, end: 0), weight: 0.7),
    ]).animate(_shakeController);
  }

  @override
  void dispose() {
    _verifyTimer?.cancel();
    _shakeController.dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onPinChanged(String value) {
    _verifyTimer?.cancel();
    if (_error != null) {
      _shakeController.reset();
    }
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
    if (!reduceMotionOf(context)) {
      _shakeController.forward(from: 0);
    }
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
    final pin = _controller.text;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _LockBackdrop(),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide =
                    constraints.maxWidth >= 960 && constraints.maxHeight >= 580;
                return Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: wide ? 44 : 24,
                      vertical: wide ? 32 : 28,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 1060 : 430),
                      child: wide
                          ? _buildWideLayout(context, pin)
                          : _buildCompactLayout(context, pin),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWideLayout(BuildContext context, String pin) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Expanded(
          child: FadeSlideIn(
            duration: Duration(milliseconds: 520),
            offset: Offset(-0.035, 0.025),
            child: _BrandPanel(),
          ),
        ),
        const SizedBox(width: 44),
        SizedBox(
          width: 424,
          child: FadeSlideIn(
            delay: const Duration(milliseconds: 110),
            duration: const Duration(milliseconds: 540),
            offset: const Offset(0.03, 0.04),
            child: _buildLoginCard(context, pin, compact: false),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactLayout(BuildContext context, String pin) {
    return FadeSlideIn(
      delay: const Duration(milliseconds: 70),
      duration: const Duration(milliseconds: 520),
      offset: const Offset(0, 0.035),
      child: _buildLoginCard(context, pin, compact: true),
    );
  }

  Widget _buildLoginCard(
    BuildContext context,
    String pin, {
    required bool compact,
  }) {
    final colors = context.colors;
    final dark = context.isDark;
    final hasError = _error != null;
    final cardGradient = dark
        ? const [Color(0xFF162A28), Color(0xFF0F2020)]
        : const [Colors.white, Color(0xFFF7FCFB)];
    final borderColor = hasError
        ? colors.error.withValues(alpha: 0.5)
        : colors.primary.withValues(alpha: dark ? 0.26 : 0.14);
    final reduceMotion = reduceMotionOf(context);

    final statusLabel = hasError
        ? 'Acceso denegado'
        : (_checking ? 'Comprobando PIN' : 'Sesión bloqueada');
    final statusIcon = hasError
        ? Icons.gpp_bad_rounded
        : (_checking ? Icons.sync_rounded : Icons.lock_rounded);
    final statusColor = hasError ? colors.error : colors.primary;

    return AnimatedContainer(
      duration: reduceMotion ? Duration.zero : AppMotion.medium,
      curve: AppMotion.curve,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: (hasError ? colors.error : Colors.black).withValues(
              alpha: hasError ? (dark ? 0.28 : 0.14) : (dark ? 0.46 : 0.13),
            ),
            blurRadius: 46,
            offset: const Offset(0, 22),
          ),
          BoxShadow(
            color: colors.primary.withValues(alpha: dark ? 0.16 : 0.09),
            blurRadius: 60,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: AnimatedContainer(
          duration: reduceMotion ? Duration.zero : AppMotion.medium,
          curve: AppMotion.curve,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: cardGradient,
            ),
            border: Border.all(color: borderColor, width: hasError ? 1.6 : 1.2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: reduceMotion ? Duration.zero : AppMotion.medium,
                curve: AppMotion.curve,
                height: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: hasError
                        ? [colors.error, colors.error.withValues(alpha: 0.45)]
                        : [
                            colors.primary,
                            Color.lerp(colors.primary, Colors.cyan, 0.35) ??
                                colors.primary,
                          ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 26 : 32,
                  22,
                  compact ? 26 : 32,
                  24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (compact) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const AppLogo(size: 32),
                          const SizedBox(width: 9),
                          Text(
                            'MoneyBox',
                            style: context.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    Center(
                      child: _StatusPill(
                        label: statusLabel,
                        icon: statusIcon,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: FadeSlideIn(
                        delay: const Duration(milliseconds: 170),
                        duration: const Duration(milliseconds: 420),
                        offset: const Offset(0, 0.05),
                        child: _AvatarBadge(profile: widget.profile),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 230),
                      offset: const Offset(0, 0.04),
                      child: Text(
                        'Hola, ${widget.profile.name}',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 23,
                          letterSpacing: -0.35,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 270),
                      offset: const Offset(0, 0.04),
                      child: Text(
                        'Escribe tu PIN de 6 dígitos para acceder a MoneyBox.',
                        textAlign: TextAlign.center,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: context.mutedColor,
                          fontSize: 13.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 310),
                      offset: const Offset(0, 0.04),
                      child: AnimatedBuilder(
                        animation: _shake,
                        builder: (context, child) => Transform.translate(
                          offset: Offset(_shake.value, 0),
                          child: child,
                        ),
                        child: _buildPinBoxes(context, pin),
                      ),
                    ),
                    AnimatedSize(
                      duration: reduceMotion ? Duration.zero : AppMotion.medium,
                      curve: AppMotion.curve,
                      alignment: Alignment.topCenter,
                      child: _error != null
                          ? Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: _LockError(message: _error!),
                            )
                          : _checking
                          ? const Padding(
                              padding: EdgeInsets.only(top: 14),
                              child: _CheckingBadge(),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                    const SizedBox(height: 18),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 360),
                      offset: const Offset(0, 0.03),
                      child: const _PrivacyFooter(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Seis casillas del PIN y, por encima, un campo de texto invisible que
  /// recibe la escritura del teclado (también pegar o borrar).
  Widget _buildPinBoxes(BuildContext context, String pin) {
    const gap = 8.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final boxWidth =
            ((constraints.maxWidth - gap * (PinHasher.pinLength - 1)) /
                    PinHasher.pinLength)
                .clamp(36.0, 46.0)
                .toDouble();
        final boxHeight = (boxWidth * 1.26).clamp(48.0, 58.0).toDouble();
        return SizedBox(
          height: boxHeight,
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
                          height: boxHeight,
                          filled: i < pin.length,
                          next: i == pin.length && !_checking,
                          hasError: _error != null,
                          checking: _checking && i < pin.length,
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
      },
    );
  }
}

/// Fondo ambiental de la pantalla de bloqueo: degradado, retícula de puntos,
/// anillos y halos de color que aparecen con un movimiento muy leve.
class _LockBackdrop extends StatefulWidget {
  const _LockBackdrop();

  @override
  State<_LockBackdrop> createState() => _LockBackdropState();
}

class _LockBackdropState extends State<_LockBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _reveal;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );
    _reveal = _controller.drive(CurveTween(curve: Curves.easeOutCubic));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotionOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = context.isDark;
    final background = dark
        ? const [Color(0xFF061513), Color(0xFF0A1D1B), Color(0xFF0D1825)]
        : const [Color(0xFFE4F4F1), Color(0xFFF3F7FB), Color(0xFFE9F0F9)];
    final patternColor = dark ? Colors.white : const Color(0xFF0F766E);
    final patternOpacity = dark ? 0.055 : 0.07;

    return AnimatedBuilder(
      animation: _reveal,
      builder: (context, _) {
        final t = _reveal.value;
        return Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: background,
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _LockPatternPainter(
                  color: patternColor,
                  opacity: patternOpacity,
                  progress: t,
                ),
              ),
            ),
            Positioned(
              top: -190 + (1 - t) * 40,
              right: -150 + (1 - t) * 60,
              child: _GlowOrb(
                size: 560,
                color: colors.primary,
                opacity: (dark ? 0.22 : 0.17) * t,
              ),
            ),
            Positioned(
              bottom: -240 + (1 - t) * 30,
              left: -180 - (1 - t) * 40,
              child: _GlowOrb(
                size: 640,
                color: colors.tertiary,
                opacity: (dark ? 0.16 : 0.12) * t,
              ),
            ),
            Align(
              alignment: const Alignment(0.05, -0.1),
              child: Transform.scale(
                scale: 0.9 + 0.1 * t,
                child: _GlowOrb(
                  size: 420,
                  color: const Color(0xFF38BDF8),
                  opacity: (dark ? 0.07 : 0.055) * t,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({
    required this.size,
    required this.color,
    required this.opacity,
  });

  final double size;
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: opacity),
              color.withValues(alpha: opacity * 0.35),
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

class _LockPatternPainter extends CustomPainter {
  const _LockPatternPainter({
    required this.color,
    required this.opacity,
    required this.progress,
  });

  final Color color;
  final double opacity;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final dotPaint = Paint()
      ..color = color.withValues(alpha: opacity * progress);
    const step = 44.0;
    for (double x = step / 2; x < size.width; x += step) {
      for (double y = step / 2; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.05, dotPaint);
      }
    }

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = color.withValues(alpha: opacity * 1.35 * progress);
    final topRight = Offset(size.width * 0.9, size.height * 0.07);
    canvas.drawCircle(topRight, 215, ringPaint);
    canvas.drawCircle(topRight, 285, ringPaint);
    canvas.drawCircle(
      Offset(size.width * 0.04, size.height * 0.96),
      245,
      ringPaint,
    );
  }

  @override
  bool shouldRepaint(_LockPatternPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.opacity != opacity;
  }
}

/// Panel de marca que acompaña a la tarjeta de acceso en ventanas anchas.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = context.isDark;
    final panelGradient = dark
        ? [
            const Color(0xFF102724).withValues(alpha: 0.9),
            const Color(0xFF0B1D1B).withValues(alpha: 0.74),
          ]
        : [
            Colors.white.withValues(alpha: 0.84),
            const Color(0xFFF4FCFA).withValues(alpha: 0.62),
          ];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.28 : 0.08),
            blurRadius: 38,
            offset: const Offset(0, 18),
          ),
          BoxShadow(
            color: colors.primary.withValues(alpha: dark ? 0.10 : 0.06),
            blurRadius: 54,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: panelGradient,
            ),
            border: Border.all(
              color: colors.primary.withValues(alpha: dark ? 0.28 : 0.16),
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -76,
                top: -86,
                child: IgnorePointer(
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colors.primary.withValues(
                          alpha: dark ? 0.18 : 0.12,
                        ),
                        width: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -18,
                top: -28,
                child: IgnorePointer(
                  child: Container(
                    width: 124,
                    height: 124,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.primary.withValues(
                        alpha: dark ? 0.07 : 0.05,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 30, 32, 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const AppLogo(size: 40),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'MoneyBox',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 19,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              Text(
                                'Finanzas personales',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: context.mutedColor,
                                  fontSize: 11,
                                  letterSpacing: 0.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(
                          alpha: dark ? 0.16 : 0.09,
                        ),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: colors.primary.withValues(
                            alpha: dark ? 0.34 : 0.20,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_user_rounded,
                            size: 14,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Acceso protegido',
                            style: context.textTheme.bodySmall?.copyWith(
                              color: colors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text.rich(
                      TextSpan(
                        style: context.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 34,
                          height: 1.12,
                          letterSpacing: -0.9,
                          color: colors.onSurface,
                        ),
                        children: [
                          const TextSpan(text: 'Tu dinero, en orden.\n'),
                          TextSpan(
                            text: 'Tu privacidad, intacta.',
                            style: TextStyle(color: colors.primary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Controla cuentas, presupuestos y metas de ahorro con una experiencia rápida, elegante y completamente local.',
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: context.mutedColor,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 26),
                    const _FeatureItem(
                      icon: Icons.lock_rounded,
                      title: 'PIN de 6 dígitos',
                      subtitle: 'Solo tú puedes desbloquear MoneyBox.',
                    ),
                    const SizedBox(height: 14),
                    const _FeatureItem(
                      icon: Icons.cloud_off_rounded,
                      title: '100% local',
                      subtitle:
                          'Sin cuentas en la nube ni conexiones externas.',
                    ),
                    const SizedBox(height: 14),
                    const _FeatureItem(
                      icon: Icons.insights_rounded,
                      title: 'Tus finanzas, siempre a mano',
                      subtitle:
                          'Cuentas, presupuestos y metas en un solo lugar.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  const _FeatureItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = context.isDark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colors.primary.withValues(alpha: dark ? 0.28 : 0.15),
                colors.primary.withValues(alpha: dark ? 0.14 : 0.06),
              ],
            ),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: colors.primary.withValues(alpha: dark ? 0.32 : 0.16),
            ),
          ),
          child: Icon(icon, size: 18, color: colors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: context.textTheme.bodyMedium?.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.mutedColor,
                  fontSize: 12.2,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final reduceMotion = reduceMotionOf(context);
    return AnimatedContainer(
      duration: reduceMotion ? Duration.zero : AppMotion.medium,
      curve: AppMotion.curve,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: dark ? 0.34 : 0.20)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          AnimatedSwitcher(
            duration: reduceMotion ? Duration.zero : AppMotion.fast,
            child: Text(
              label,
              key: ValueKey(label),
              style: context.textTheme.bodySmall?.copyWith(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Avatar del administrador con un anillo degradado y una insignia de bloqueo.
class _AvatarBadge extends StatelessWidget {
  const _AvatarBadge({required this.profile});

  final AdminProfile profile;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = context.isDark;
    final cardTone = dark ? const Color(0xFF132422) : Colors.white;
    final accent =
        Color.lerp(colors.primary, Colors.cyan, 0.32) ?? colors.primary;
    return SizedBox(
      width: 112,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  colors.primary.withValues(alpha: dark ? 0.30 : 0.22),
                  colors.primary.withValues(alpha: 0),
                ],
              ),
            ),
          ),
          Container(
            width: 96,
            height: 96,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [colors.primary, accent],
              ),
              boxShadow: [
                BoxShadow(
                  color: colors.primary.withValues(alpha: dark ? 0.34 : 0.26),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cardTone,
              ),
              child: ClipOval(
                child: AdminAvatar(
                  name: profile.name,
                  photo: profile.photo,
                  size: 78,
                ),
              ),
            ),
          ),
          Positioned(
            right: 10,
            bottom: 8,
            child: Container(
              width: 29,
              height: 29,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [colors.primary, accent],
                ),
                border: Border.all(color: cardTone, width: 2.4),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.35 : 0.16),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Icon(
                Icons.lock_rounded,
                size: 13,
                color: colors.onPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LockError extends StatelessWidget {
  const _LockError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final error = context.colors.error;
    return FadeSlideIn(
      key: ValueKey(message),
      duration: AppMotion.medium,
      offset: const Offset(0, -0.18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: error.withValues(alpha: 0.28)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline_rounded, size: 17, color: error),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: error,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckingBadge extends StatelessWidget {
  const _CheckingBadge();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return FadeSlideIn(
      key: const ValueKey('checking'),
      duration: AppMotion.fast,
      offset: const Offset(0, -0.15),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: context.subtleFill,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: context.borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _FiniteSpinner(color: colors.primary),
              const SizedBox(width: 8),
              Text(
                'Comprobando…',
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.mutedColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Indicador de progreso finito: gira una vuelta y se detiene, sin bucles
/// infinitos que puedan bloquear `pumpAndSettle` en las pruebas.
class _FiniteSpinner extends StatelessWidget {
  const _FiniteSpinner({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: reduceMotionOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 520),
      curve: AppMotion.curve,
      builder: (context, value, _) => Transform.rotate(
        angle: value * math.pi * 2,
        child: SizedBox(
          width: 15,
          height: 15,
          child: CircularProgressIndicator(
            value: 0.72,
            strokeWidth: 2,
            color: color,
            backgroundColor: color.withValues(alpha: 0.18),
          ),
        ),
      ),
    );
  }
}

class _PrivacyFooter extends StatelessWidget {
  const _PrivacyFooter();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(color: context.borderColor.withValues(alpha: 0.7)),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: colors.primary.withValues(
                  alpha: context.isDark ? 0.18 : 0.10,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.shield_outlined,
                size: 14,
                color: colors.primary,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Tus datos siguen guardados solo en este equipo.',
                textAlign: TextAlign.center,
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.mutedColor,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Una casilla del PIN: vacía, iluminada con un asterisco cuando tiene dígito
/// o marcada en rojo si el PIN introducido no era correcto.
class _PinBox extends StatelessWidget {
  const _PinBox({
    super.key,
    required this.width,
    required this.height,
    required this.filled,
    required this.next,
    required this.hasError,
    required this.checking,
  });

  final double width;
  final double height;
  final bool filled;
  final bool next;
  final bool hasError;
  final bool checking;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = context.isDark;

    final Color borderColor;
    final List<Color> fill;
    final List<BoxShadow>? shadows;
    if (hasError) {
      borderColor = colors.error.withValues(alpha: 0.9);
      fill = [
        colors.error.withValues(alpha: dark ? 0.20 : 0.10),
        colors.error.withValues(alpha: dark ? 0.10 : 0.045),
      ];
      shadows = [
        BoxShadow(
          color: colors.error.withValues(alpha: dark ? 0.22 : 0.14),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ];
    } else if (filled) {
      borderColor = colors.primary;
      fill = [
        colors.primary.withValues(alpha: dark ? 0.34 : 0.16),
        colors.primary.withValues(alpha: dark ? 0.16 : 0.07),
      ];
      shadows = [
        BoxShadow(
          color: colors.primary.withValues(alpha: checking ? 0.30 : 0.22),
          blurRadius: checking ? 16 : 12,
          offset: const Offset(0, 3),
        ),
      ];
    } else if (next) {
      borderColor = colors.primary.withValues(alpha: 0.62);
      fill = [
        colors.primary.withValues(alpha: dark ? 0.12 : 0.06),
        colors.primary.withValues(alpha: dark ? 0.06 : 0.025),
      ];
      shadows = [
        BoxShadow(
          color: colors.primary.withValues(alpha: dark ? 0.16 : 0.10),
          blurRadius: 12,
          offset: const Offset(0, 3),
        ),
      ];
    } else {
      borderColor = context.borderColor;
      fill = [context.subtleFill, context.subtleFill];
      shadows = null;
    }

    return AnimatedContainer(
      duration: AppMotion.fast,
      curve: AppMotion.curve,
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: fill,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor,
          width: filled || next || hasError ? 1.8 : 1.2,
        ),
        boxShadow: shadows,
      ),
      child: AnimatedScale(
        scale: filled ? 1 : 0.45,
        duration: AppMotion.fast,
        curve: AppMotion.emphasized,
        child: AnimatedOpacity(
          opacity: filled ? 1 : 0,
          duration: AppMotion.fast,
          curve: Curves.easeOut,
          child: Text(
            filled ? '*' : '',
            style: TextStyle(
              fontSize: height * 0.56,
              height: 1,
              fontWeight: FontWeight.w800,
              color: hasError ? colors.error : colors.primary,
            ),
          ),
        ),
      ),
    );
  }
}
