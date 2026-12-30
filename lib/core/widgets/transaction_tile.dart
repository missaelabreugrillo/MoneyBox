import 'package:material_ui/material_ui.dart';

import '../../data/database/views.dart';
import '../../domain/models/enums.dart';
import '../constants/catalog.dart';
import '../constants/labels.dart';
import '../theme/context_x.dart';
import '../utils/app_dates.dart';
import '../utils/money.dart';
import 'category_avatar.dart';

enum _TransactionAction { edit, delete }

/// Fila que representa un movimiento (ingreso, gasto o transferencia).
/// Se usa tanto en el panel como en la lista de movimientos.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.view,
    required this.currencyCode,
    this.onTap,
    this.onEdit,
    this.onDelete,
  });

  final TransactionView view;
  final String currencyCode;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final tx = view.tx;
    final accent = switch (tx.type) {
      TransactionType.income => FinanceColors.income,
      TransactionType.expense => FinanceColors.expense,
      TransactionType.transfer => FinanceColors.transfer,
    };

    final IconData icon;
    final Color avatarColor;
    if (view.isTransfer) {
      icon = Icons.swap_horiz_rounded;
      avatarColor = FinanceColors.transfer;
    } else if (view.categoryName != null) {
      icon = iconAt(view.categoryIconIndex ?? 0);
      avatarColor = Color(view.categoryColorValue ?? accent.toARGB32());
    } else {
      icon = tx.type.icon;
      avatarColor = accent;
    }

    final title = view.isTransfer
        ? '${view.accountName} → ${view.toAccountName ?? '?'}'
        : (view.categoryName ??
              (view.isIncome
                  ? 'Ingreso sin categoría'
                  : 'Gasto sin categoría'));

    final note = tx.note.trim();
    final subtitleParts = <String>[
      if (view.isTransfer) 'Transferencia' else view.accountName,
      if (note.isNotEmpty) note,
    ];

    final amount = formatMoney(
      view.isExpense ? -tx.amountCents : tx.amountCents,
      currencyCode: currencyCode,
      showPlus: view.isIncome,
    );

    final hasMenu = onEdit != null || onDelete != null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      hoverColor: context.colors.primary.withValues(alpha: 0.045),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            CategoryAvatar(icon: icon, color: avatarColor, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (tx.recurringRuleId != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Tooltip(
                            message: 'Generado por una regla recurrente',
                            child: Icon(
                              Icons.autorenew_rounded,
                              size: 13,
                              color: context.mutedColor,
                            ),
                          ),
                        ),
                      Flexible(
                        child: Text(
                          subtitleParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: context.mutedColor,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  amount,
                  style: context.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatDate(tx.date),
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.mutedColor,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
            if (hasMenu)
              PopupMenuButton<_TransactionAction>(
                tooltip: 'Opciones',
                padding: EdgeInsets.zero,
                iconSize: 19,
                icon: Icon(Icons.more_vert_rounded, color: context.mutedColor),
                onSelected: (action) {
                  switch (action) {
                    case _TransactionAction.edit:
                      onEdit?.call();
                    case _TransactionAction.delete:
                      onDelete?.call();
                  }
                },
                itemBuilder: (menuContext) => [
                  if (onEdit != null)
                    const PopupMenuItem(
                      value: _TransactionAction.edit,
                      child: _MenuRow(
                        icon: Icons.edit_outlined,
                        label: 'Editar',
                      ),
                    ),
                  if (onDelete != null)
                    PopupMenuItem(
                      value: _TransactionAction.delete,
                      child: _MenuRow(
                        icon: Icons.delete_outline_rounded,
                        label: 'Eliminar',
                        color: menuContext.colors.error,
                      ),
                    ),
                ],
              )
            else
              const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.color});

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
