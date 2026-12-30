import 'package:material_ui/material_ui.dart';

import '../utils/money.dart';

/// Duraciones y curvas comunes para las animaciones de la aplicación.
///
/// Todas las animaciones son finitas y suaves: nada de bucles infinitos, para
/// que la interfaz siga siendo ligera y accesible (se respeta
/// `MediaQuery.disableAnimations`).
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration medium = Duration(milliseconds: 260);
  static const Duration slow = Duration(milliseconds: 460);
  static const Curve curve = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeOutBack;
}

/// Indica si el usuario o el sistema han pedido reducir el movimiento.
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Aparece con un fundido y un desplazamiento vertical muy leve.
///
/// [delay] permite escalonar la entrada de varios elementos (por ejemplo, las
/// tarjetas de una fila). El retardo se integra en la propia línea de tiempo
/// del controlador, sin temporizadores pendientes.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 340),
    this.offset = const Offset(0, 0.035),
    this.curve = AppMotion.curve,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final Offset offset;
  final Curve curve;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final total = widget.delay + widget.duration;
    _controller = AnimationController(vsync: this, duration: total);
    final totalMicros = total.inMicroseconds;
    final start = totalMicros == 0
        ? 0.0
        : widget.delay.inMicroseconds / totalMicros;
    _animation = _controller.drive(
      CurveTween(curve: Interval(start, 1, curve: widget.curve)),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotionOf(context) || widget.duration == Duration.zero) {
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
    if (reduceMotionOf(context)) return widget.child;
    return FadeTransition(
      opacity: _animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: widget.offset,
          end: Offset.zero,
        ).animate(_animation),
        child: widget.child,
      ),
    );
  }
}

/// Importe monetario que cuenta desde cero (o desde el valor anterior) hasta
/// el valor actual con una curva suave.
class AnimatedMoneyText extends StatelessWidget {
  const AnimatedMoneyText({
    super.key,
    required this.cents,
    required this.currencyCode,
    this.style,
    this.showPlus = false,
    this.duration = const Duration(milliseconds: 620),
    this.curve = AppMotion.curve,
  });

  final int cents;
  final String currencyCode;
  final TextStyle? style;
  final bool showPlus;
  final Duration duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    if (reduceMotionOf(context)) {
      return Text(
        formatMoney(cents, currencyCode: currencyCode, showPlus: showPlus),
        style: style,
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: cents.toDouble()),
      duration: duration,
      curve: curve,
      builder: (context, value, _) => Text(
        formatMoney(
          value.round(),
          currencyCode: currencyCode,
          showPlus: showPlus,
        ),
        style: style,
      ),
    );
  }
}

/// Barra de progreso determinada cuya longitud se anima al cambiar de valor.
class AnimatedProgressBar extends StatelessWidget {
  const AnimatedProgressBar({
    super.key,
    required this.value,
    this.minHeight = 6,
    this.backgroundColor,
    this.color,
    this.borderRadius = const BorderRadius.all(Radius.circular(4)),
    this.duration = const Duration(milliseconds: 720),
    this.curve = AppMotion.curve,
  });

  final double value;
  final double minHeight;
  final Color? backgroundColor;
  final Color? color;
  final BorderRadiusGeometry borderRadius;
  final Duration duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    Widget bar(double animatedValue) => ClipRRect(
      borderRadius: borderRadius,
      child: LinearProgressIndicator(
        value: animatedValue,
        minHeight: minHeight,
        backgroundColor: backgroundColor,
        color: color,
      ),
    );

    if (reduceMotionOf(context)) return bar(target);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: duration,
      curve: curve,
      builder: (context, animatedValue, _) => bar(animatedValue),
    );
  }
}
