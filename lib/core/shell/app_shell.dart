import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/services/recurring_processor.dart';
import '../../features/profile/profile_dialog.dart';
import '../theme/context_x.dart';
import '../widgets/admin_avatar.dart';
import '../widgets/app_logo.dart';
import '../widgets/feedback.dart';
import '../widgets/motion.dart';
import '../widgets/surface_card.dart';

class _NavEntry {
  const _NavEntry(this.path, this.label, this.icon);

  final String path;
  final String label;
  final IconData icon;
}

const List<_NavEntry> _navEntries = [
  _NavEntry('/', 'Panel', Icons.space_dashboard_rounded),
  _NavEntry('/transactions', 'Movimientos', Icons.receipt_long_rounded),
  _NavEntry('/accounts', 'Cuentas', Icons.account_balance_wallet_rounded),
  _NavEntry('/categories', 'Categorías', Icons.category_rounded),
  _NavEntry('/budgets', 'Presupuestos', Icons.pie_chart_rounded),
  _NavEntry('/goals', 'Metas de ahorro', Icons.savings_rounded),
  _NavEntry('/recurring', 'Recurrentes', Icons.event_repeat_rounded),
  _NavEntry('/reports', 'Informes', Icons.bar_chart_rounded),
  _NavEntry('/settings', 'Ajustes', Icons.settings_rounded),
];

/// Estructura principal de la aplicación: barra lateral de navegación fija a
/// la izquierda y la página activa a la derecha.
///
/// También se encarga de generar los movimientos de las reglas recurrentes
/// vencidas cada 15 minutos mientras la aplicación está abierta.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  Timer? _recurringTimer;

  @override
  void initState() {
    super.initState();
    _recurringTimer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => _processRecurring(),
    );
  }

  @override
  void dispose() {
    _recurringTimer?.cancel();
    super.dispose();
  }

  Future<void> _processRecurring() async {
    try {
      await RecurringProcessor(ref.read(databaseProvider))
          .processDue(DateTime.now());
    } catch (error) {
      debugPrint('No se pudieron procesar las reglas recurrentes: $error');
    }
  }

  bool _isSelected(String path) {
    if (path == '/') return widget.location == '/';
    return widget.location == path || widget.location.startsWith('$path/');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          _Sidebar(location: widget.location, isSelected: _isSelected),
          VerticalDivider(width: 1, thickness: 1, color: context.borderColor),
          Expanded(child: widget.child),
        ],
      ),
    );
  }
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.location, required this.isSelected});

  final String location;
  final bool Function(String path) isSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final dark = context.isDark;
    final total = ref.watch(totalBalanceProvider);
    final currencyCode = ref.watch(appSettingsProvider).currencyCode;
    final base = context.cardColor;
    final tinted = Color.alphaBlend(
      colors.primary.withValues(alpha: dark ? 0.09 : 0.045),
      base,
    );

    return Container(
      width: 240,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tinted, base],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                const AppLogo(size: 38),
                const SizedBox(width: 10),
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
                          fontSize: 18,
                          letterSpacing: -0.4,
                        ),
                      ),
                      Text(
                        'Finanzas personales',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: context.mutedColor,
                          fontSize: 10.5,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // La lista ocupa el espacio libre y se vuelve desplazable si la
          // ventana es demasiado baja para mostrar todas las secciones.
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (var i = 0; i < _navEntries.length; i++)
                  FadeSlideIn(
                    key: ValueKey('nav_${_navEntries[i].path}'),
                    delay: Duration(milliseconds: 18 * i),
                    duration: AppMotion.medium,
                    offset: const Offset(-0.06, 0),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _NavItem(
                        entry: _navEntries[i],
                        selected: isSelected(_navEntries[i].path),
                        onTap: () => _go(context, _navEntries[i].path),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const _AdminProfileCard(),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colors.primary.withValues(alpha: dark ? 0.24 : 0.12),
                  colors.primary.withValues(alpha: dark ? 0.10 : 0.04),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colors.primary.withValues(alpha: dark ? 0.35 : 0.18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(
                          alpha: dark ? 0.28 : 0.14,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 14,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'Saldo total',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.mutedColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: total.hasValue
                      ? AnimatedMoneyText(
                          cents: total.requireValue,
                          currencyCode: currencyCode,
                          style: context.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 20,
                            letterSpacing: -0.4,
                            color: total.requireValue < 0
                                ? colors.error
                                : colors.onSurface,
                          ),
                        )
                      : Text(
                          '—',
                          style: context.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 20,
                          ),
                        ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Cuentas activas',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.mutedColor,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'MoneyBox 1.0.2 · Datos locales',
            textAlign: TextAlign.center,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.mutedColor.withValues(alpha: 0.8),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  void _go(BuildContext context, String path) {
    if (location == path) return;
    context.go(path);
  }
}

/// Tarjeta del administrador en la barra lateral: muestra su foto y nombre,
/// abre el perfil al pulsarla y permite bloquear la sesión si hay PIN.
class _AdminProfileCard extends ConsumerWidget {
  const _AdminProfileCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(adminProfileProvider).value;
    final name = profile?.name ?? 'Administrador';
    final hasPin = profile?.pinHash != null && profile?.pinSalt != null;

    return SurfaceCard(
      hoverable: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => _editProfile(context, ref, profile),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 6, 9),
            child: Row(
              children: [
                AdminAvatar(name: name, photo: profile?.photo, size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodyMedium?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasPin ? 'PIN activado' : 'Editar perfil',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: context.mutedColor,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (hasPin)
                  IconButton(
                    tooltip: 'Bloquear sesión',
                    onPressed: () =>
                        ref.read(sessionUnlockedProvider.notifier).lock(),
                    icon: const Icon(Icons.lock_outline_rounded, size: 18),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editProfile(
    BuildContext context,
    WidgetRef ref,
    AdminProfile? profile,
  ) async {
    final saved = await showProfileDialog(context, profile: profile);
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Perfil actualizado.');
    }
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.entry,
    required this.selected,
    required this.onTap,
  });

  final _NavEntry entry;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = context.isDark;
    final selected = widget.selected;
    final reduceMotion = reduceMotionOf(context);
    final duration = reduceMotion ? Duration.zero : AppMotion.fast;
    final foreground = selected
        ? colors.primary
        : (_hovered ? colors.onSurface : context.mutedColor);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(11),
          hoverColor: Colors.transparent,
          splashColor: colors.primary.withValues(alpha: 0.08),
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOut,
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            transform: Matrix4.translationValues(
              selected || _hovered ? 2 : 0,
              0,
              0,
            ),
            decoration: BoxDecoration(
              gradient: selected
                  ? LinearGradient(
                      colors: [
                        colors.primary.withValues(alpha: dark ? 0.26 : 0.13),
                        colors.primary.withValues(alpha: dark ? 0.09 : 0.04),
                      ],
                    )
                  : null,
              color: !selected && _hovered
                  ? colors.primary.withValues(alpha: dark ? 0.10 : 0.055)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: selected
                    ? colors.primary.withValues(alpha: dark ? 0.40 : 0.22)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                AnimatedScale(
                  scale: selected ? 1.06 : (_hovered ? 1.10 : 1.0),
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  curve: AppMotion.emphasized,
                  child: Icon(widget.entry.icon, size: 20, color: foreground),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: AnimatedDefaultTextStyle(
                    duration: duration,
                    curve: Curves.easeOut,
                    style:
                        context.textTheme.bodyMedium?.copyWith(
                          fontSize: 13.5,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: selected ? colors.primary : colors.onSurface,
                        ) ??
                        const TextStyle(),
                    child: Text(
                      widget.entry.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : AppMotion.medium,
                  curve: Curves.easeOut,
                  width: selected ? 6 : 0,
                  height: selected ? 6 : 0,
                  margin: EdgeInsets.only(left: selected ? 6 : 0),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
