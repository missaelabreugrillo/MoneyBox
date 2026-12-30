import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/catalog.dart';
import '../../core/constants/labels.dart';
import '../../core/theme/context_x.dart';
import '../../core/utils/app_dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/async_value_view.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/services/recurring_processor.dart';
import 'recurring_dialog.dart';

enum _RuleAction { edit, delete }

/// Página de reglas recurrentes (ingresos y gastos periódicos).
class RecurringPage extends ConsumerWidget {
  const RecurringPage({super.key});

  String _resultMessage(int generated) {
    if (generated <= 0) return 'Regla recurrente guardada.';
    if (generated == 1) {
      return 'Regla guardada. Se generó 1 movimiento.';
    }
    return 'Regla guardada. Se generaron $generated movimientos.';
  }

  Future<void> _newRule(BuildContext context, WidgetRef ref) async {
    final generated = await showRecurringDialog(context);
    if (generated != null && context.mounted) {
      showAppSnack(context, _resultMessage(generated));
    }
  }

  Future<void> _editRule(
    BuildContext context,
    WidgetRef ref,
    RecurringRule rule,
  ) async {
    final generated = await showRecurringDialog(context, editing: rule);
    if (generated != null && context.mounted) {
      showAppSnack(context, _resultMessage(generated));
    }
  }

  Future<void> _toggleRule(
    BuildContext context,
    WidgetRef ref,
    RecurringRule rule,
  ) async {
    try {
      final db = ref.read(databaseProvider);
      await db.recurringDao.setActive(rule.id, !rule.isActive);
      var generated = 0;
      if (!rule.isActive) {
        // Al reactivarla, generamos los movimientos que estén pendientes.
        generated = await RecurringProcessor(db).processDue(DateTime.now());
      }
      if (context.mounted) {
        if (!rule.isActive) {
          showAppSnack(
            context,
            generated == 0
                ? 'Regla reactivada.'
                : (generated == 1
                      ? 'Regla reactivada. Se generó 1 movimiento pendiente.'
                      : 'Regla reactivada. Se generaron $generated movimientos pendientes.'),
          );
        } else {
          showAppSnack(
            context,
            'Regla pausada. No se generarán más movimientos.',
          );
        }
      }
    } catch (error) {
      if (context.mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteRule(
    BuildContext context,
    WidgetRef ref,
    RecurringRule rule,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Eliminar regla recurrente?',
      message:
          'Se eliminará la regla "${rule.description}". Los movimientos que ya se hayan generado se conservarán en tu historial.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (confirmed != true) return;
    try {
      await ref.read(databaseProvider).recurringDao.deleteRule(rule.id);
      if (context.mounted) showAppSnack(context, 'Regla recurrente eliminada.');
    } catch (error) {
      if (context.mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rulesAsync = ref.watch(recurringRulesProvider);
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final currencyCode = ref.watch(appSettingsProvider).currencyCode;

    final categoriesById = {
      for (final category in categories) category.id: category,
    };
    final accountsById = {for (final account in accounts) account.id: account};

    return PageScaffold(
      title: 'Recurrentes',
      subtitle: 'Ingresos y gastos que se repiten automáticamente.',
      actions: [
        FilledButton.icon(
          onPressed: () => _newRule(context, ref),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Nueva regla'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(
                alpha: context.isDark ? 0.14 : 0.07,
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: context.colors.primary.withValues(alpha: 0.22),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: context.colors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Las reglas activas crean su movimiento automáticamente al llegar la fecha. Se comprueban al abrir la aplicación y cada 15 minutos mientras está abierta.',
                    style: context.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      height: 1.4,
                      color: context.colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: AsyncValueView<List<RecurringRule>>(
              value: rulesAsync,
              builder: (context, rules) {
                if (rules.isEmpty) {
                  return SurfaceCard(
                    child: EmptyState(
                      icon: Icons.event_repeat_rounded,
                      title: 'Aún no tienes reglas recurrentes',
                      message: 'Automatiza tu salario, el alquiler, los servicios o tus suscripciones. Se registrarán solos en la fecha indicada.',
                      action: FilledButton.icon(
                        onPressed: () => _newRule(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Crear regla recurrente'),
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 28),
                  itemCount: rules.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final rule = rules[index];
                    return FadeSlideIn(
                      key: ValueKey('rule_${rule.id}'),
                      delay: Duration(
                        milliseconds: 40 * (index < 8 ? index : 8),
                      ),
                      child: _RuleCard(
                        rule: rule,
                        category: categoriesById[rule.categoryId],
                        account: accountsById[rule.accountId],
                        currencyCode: currencyCode,
                        onToggle: () => _toggleRule(context, ref, rule),
                        onAction: (action) {
                          switch (action) {
                            case _RuleAction.edit:
                              _editRule(context, ref, rule);
                            case _RuleAction.delete:
                              _deleteRule(context, ref, rule);
                          }
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({
    required this.rule,
    required this.category,
    required this.account,
    required this.currencyCode,
    required this.onToggle,
    required this.onAction,
  });

  final RecurringRule rule;
  final Category? category;
  final Account? account;
  final String currencyCode;
  final VoidCallback onToggle;
  final ValueChanged<_RuleAction> onAction;

  @override
  Widget build(BuildContext context) {
    final isIncome = rule.type == TransactionType.income;
    final accent = isIncome ? const Color(0xFF16A34A) : const Color(0xFFDC2626);
    final category = this.category;

    final details = <String>[
      rule.type.label,
      account?.name ?? 'Cuenta no disponible',
      if (category != null) category.name,
    ];

    return AnimatedOpacity(
      duration: AppMotion.medium,
      curve: Curves.easeOut,
      opacity: rule.isActive ? 1 : 0.68,
      child: SurfaceCard(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
          child: Row(
            children: [
              if (category != null)
                CategoryAvatar(
                  icon: iconAt(category.iconIndex),
                  color: Color(category.colorValue),
                  size: 42,
                )
              else
                CategoryAvatar(icon: rule.type.icon, color: accent, size: 42),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            rule.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (!rule.isActive) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: context.subtleFill,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: context.borderColor),
                            ),
                            child: Text(
                              'Pausada',
                              style: context.textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: context.mutedColor,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      details.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.mutedColor,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.event_repeat_rounded,
                          size: 13,
                          color: context.mutedColor,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${rule.frequency.everyLabel} · Próximo: ${formatDate(rule.nextDate)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
              const SizedBox(width: 12),
              Text(
                formatMoney(
                  isIncome ? rule.amountCents : -rule.amountCents,
                  currencyCode: currencyCode,
                  showPlus: isIncome,
                ),
                style: context.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: accent,
                ),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: rule.isActive ? 'Pausar regla' : 'Activar regla',
                child: Switch(
                  value: rule.isActive,
                  onChanged: (_) => onToggle(),
                ),
              ),
              PopupMenuButton<_RuleAction>(
                tooltip: 'Opciones',
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: context.mutedColor,
                  size: 20,
                ),
                onSelected: onAction,
                itemBuilder: (menuContext) => [
                  const PopupMenuItem(
                    value: _RuleAction.edit,
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('Editar regla', style: TextStyle(fontSize: 13.5)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: _RuleAction.delete,
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: menuContext.colors.error,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Eliminar',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: menuContext.colors.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
