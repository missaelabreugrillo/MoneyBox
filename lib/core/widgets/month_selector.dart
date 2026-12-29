import 'package:material_ui/material_ui.dart';

import '../theme/context_x.dart';
import '../utils/app_dates.dart';

/// Selector de mes con flechas para ir al mes anterior o al siguiente.
class MonthSelector extends StatelessWidget {
  const MonthSelector({
    super.key,
    required this.month,
    required this.onChanged,
  });

  final MonthKey month;
  final ValueChanged<MonthKey> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: context.subtleFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Mes anterior',
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => onChanged(shiftMonth(month, -1)),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 128),
            child: Text(
              formatMonthYear(month),
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Mes siguiente',
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => onChanged(shiftMonth(month, 1)),
          ),
        ],
      ),
    );
  }
}
