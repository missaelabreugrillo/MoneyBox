import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/labels.dart';
import '../../core/theme/context_x.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/async_value_view.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/stat_card.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/finance_models.dart';
import 'account_dialog.dart';

enum _AccountAction { edit, toggleActive, delete }

/// Página de cuentas: patrimonio, activos, deudas y listado de cuentas.
class AccountsPage extends ConsumerWidget {
  const AccountsPage({super.key});

  Future<void> _openDialog(
    BuildContext context,
    WidgetRef ref, {
    Account? editing,
  }) async {
    final saved = await showAccountDialog(context, editing: editing);
    if (saved == true && context.mounted) {
      showAppSnack(
        context,
        editing == null
            ? 'Cuenta creada correctamente.'
            : 'Cuenta actualizada.',
      );
    }
  }

  Future<void> _toggleActive(
    BuildContext context,
    WidgetRef ref,
    Account account,
  ) async {
    try {
      await ref
          .read(databaseProvider)
          .accountsDao
          .setActive(account.id, !account.isActive);
      if (context.mounted) {
        showAppSnack(
          context,
          account.isActive
              ? 'Cuenta desactivada. No se incluirá en los totales.'
              : 'Cuenta reactivada.',
        );
      }
    } catch (error) {
      if (context.mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Account account,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Eliminar cuenta?',
      message:
          'Se eliminará la cuenta "${account.name}". Solo es posible si no tiene movimientos ni reglas recurrentes asociadas; en ese caso puedes desactivarla.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (confirmed != true) return;
    try {
      await ref.read(databaseProvider).accountsDao.deleteAccount(account.id);
      if (context.mounted) showAppSnack(context, 'Cuenta eliminada.');
    } catch (error) {
      if (context.mounted) showErrorSnack(context, error);
    }
  }

  void _handleAction(
    BuildContext context,
    WidgetRef ref,
    Account account,
    _AccountAction action,
  ) {
    switch (action) {
      case _AccountAction.edit:
        _openDialog(context, ref, editing: account);
      case _AccountAction.toggleActive:
        _toggleActive(context, ref, account);
      case _AccountAction.delete:
        _delete(context, ref, account);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(accountsWithBalanceProvider);
    final currencyCode = ref.watch(appSettingsProvider).currencyCode;

    return PageScaffold(
      title: 'Cuentas',
      subtitle: 'Administra tus cuentas y consulta sus saldos actualizados.',
      actions: [
        FilledButton.icon(
          onPressed: () => _openDialog(context, ref),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Nueva cuenta'),
        ),
      ],
      child: AsyncValueView<List<AccountWithBalance>>(
        value: accountsAsync,
        builder: (context, all) {
          final active = [
            for (final item in all)
              if (item.account.isActive) item,
          ];
          final inactive = [
            for (final item in all)
              if (!item.account.isActive) item,
          ];
          final total = active.fold<int>(
            0,
            (sum, item) => sum + item.balanceCents,
          );
          final assets = active
              .where((item) => item.balanceCents > 0)
              .fold<int>(0, (sum, item) => sum + item.balanceCents);
          final debts = active
              .where((item) => item.balanceCents < 0)
              .fold<int>(0, (sum, item) => sum + item.balanceCents);

          return SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: FadeSlideIn(
                        child: StatCard(
                          title: 'Patrimonio neto',
                          value: formatMoney(total, currencyCode: currencyCode),
                          valueCents: total,
                          currencyCode: currencyCode,
                          valueColor: total < 0 ? context.colors.error : null,
                          icon: Icons.account_balance_wallet_rounded,
                          color: context.colors.primary,
                          subtitle:
                              '${active.length} ${active.length == 1 ? 'cuenta activa' : 'cuentas activas'}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: FadeSlideIn(
                        delay: const Duration(milliseconds: 60),
                        child: StatCard(
                          title: 'Saldo a favor',
                          value: formatMoney(
                            assets,
                            currencyCode: currencyCode,
                          ),
                          valueCents: assets,
                          currencyCode: currencyCode,
                          icon: Icons.trending_up_rounded,
                          color: const Color(0xFF16A34A),
                          subtitle: 'Suma de los saldos positivos',
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: FadeSlideIn(
                        delay: const Duration(milliseconds: 120),
                        child: StatCard(
                          title: 'Deudas',
                          value: formatMoney(
                            -debts,
                            currencyCode: currencyCode,
                          ),
                          valueCents: -debts,
                          currencyCode: currencyCode,
                          icon: Icons.credit_card_rounded,
                          color: const Color(0xFFDC2626),
                          subtitle: 'Tarjetas y saldos negativos',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                if (active.isEmpty)
                  SurfaceCard(
                    child: EmptyState(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'No tienes cuentas activas',
                      message: 'Crea una cuenta (efectivo, banco, tarjeta...) para empezar a registrar movimientos.',
                      action: FilledButton.icon(
                        onPressed: () => _openDialog(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Crear cuenta'),
                      ),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 840 ? 3 : 2;
                      const spacing = 16.0;
                      final cardWidth =
                          (constraints.maxWidth - spacing * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (var i = 0; i < active.length; i++)
                            SizedBox(
                              width: cardWidth,
                              child: FadeSlideIn(
                                key: ValueKey(
                                  'account_${active[i].account.id}',
                                ),
                                delay: Duration(
                                  milliseconds: 40 * (i < 8 ? i : 8),
                                ),
                                child: _AccountCard(
                                  item: active[i],
                                  currencyCode: currencyCode,
                                  onTap: () => _openDialog(
                                    context,
                                    ref,
                                    editing: active[i].account,
                                  ),
                                  onAction: (action) => _handleAction(
                                    context,
                                    ref,
                                    active[i].account,
                                    action,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                if (inactive.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cuentas desactivadas',
                              style: context.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'No cuentan para el patrimonio ni aparecen al registrar movimientos. Puedes reactivarlas cuando quieras.',
                              style: context.textTheme.bodySmall?.copyWith(
                                color: context.mutedColor,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 840 ? 3 : 2;
                      const spacing = 16.0;
                      final cardWidth =
                          (constraints.maxWidth - spacing * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (final item in inactive)
                            SizedBox(
                              width: cardWidth,
                              child: Opacity(
                                opacity: 0.78,
                                child: _AccountCard(
                                  item: item,
                                  currencyCode: currencyCode,
                                  onTap: () => _openDialog(
                                    context,
                                    ref,
                                    editing: item.account,
                                  ),
                                  onAction: (action) => _handleAction(
                                    context,
                                    ref,
                                    item.account,
                                    action,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.item,
    required this.currencyCode,
    required this.onTap,
    required this.onAction,
  });

  final AccountWithBalance item;
  final String currencyCode;
  final VoidCallback onTap;
  final ValueChanged<_AccountAction> onAction;

  @override
  Widget build(BuildContext context) {
    final account = item.account;
    final balance = item.balanceCents;
    final colors = context.colors;
    final balanceColor = balance < 0 ? colors.error : colors.onSurface;

    return SurfaceCard(
      hoverable: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 8, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CategoryAvatar(
                    icon: account.type.icon,
                    color: Color(account.colorValue),
                    size: 42,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            account.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            account.isActive
                                ? account.type.label
                                : '${account.type.label} · Desactivada',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.bodySmall?.copyWith(
                              color: context.mutedColor,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  PopupMenuButton<_AccountAction>(
                    tooltip: 'Opciones',
                    icon: Icon(
                      Icons.more_vert_rounded,
                      color: context.mutedColor,
                      size: 20,
                    ),
                    onSelected: onAction,
                    itemBuilder: (menuContext) => [
                      const PopupMenuItem(
                        value: _AccountAction.edit,
                        child: _AccountMenuRow(
                          icon: Icons.edit_outlined,
                          label: 'Editar',
                        ),
                      ),
                      PopupMenuItem(
                        value: _AccountAction.toggleActive,
                        child: _AccountMenuRow(
                          icon: account.isActive
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          label: account.isActive ? 'Desactivar' : 'Reactivar',
                        ),
                      ),
                      PopupMenuItem(
                        value: _AccountAction.delete,
                        child: _AccountMenuRow(
                          icon: Icons.delete_outline_rounded,
                          label: 'Eliminar',
                          color: menuContext.colors.error,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      balance < 0 ? 'Saldo actual (deuda)' : 'Saldo actual',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.mutedColor,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: AnimatedMoneyText(
                        cents: balance,
                        currencyCode: currencyCode,
                        style: context.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 24,
                          letterSpacing: -0.5,
                          color: balanceColor,
                        ),
                      ),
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

class _AccountMenuRow extends StatelessWidget {
  const _AccountMenuRow({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.colors.onSurface;
    return Row(
      children: [
        Icon(icon, size: 18, color: tint),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: tint, fontSize: 13.5)),
      ],
    );
  }
}
