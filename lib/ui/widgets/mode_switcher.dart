import 'package:flutter/material.dart';

import '../../data/models/board.dart';
import '../theme.dart';

class ModeSwitcher extends StatelessWidget {
  const ModeSwitcher({super.key, required this.mode, required this.onChanged});

  final BoardMode mode;
  final ValueChanged<BoardMode> onChanged;

  static IconData iconOf(BoardMode mode) => switch (mode) {
    BoardMode.tier => Icons.table_rows_rounded,
    BoardMode.rank => Icons.format_list_numbered_rounded,
    BoardMode.score => Icons.star_rounded,
    BoardMode.duel => Icons.compare_arrows_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? AppColors.inkSurfaceAlt : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final value in BoardMode.values)
            _ModeButton(
              mode: value,
              selected: value == mode,
              onTap: () => onChanged(value),
            ),
        ],
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final BoardMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = selected
        ? Colors.white
        : (dark ? AppColors.textMuted : Colors.black54);
    return Tooltip(
      message: mode.description,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.coral : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ModeSwitcher.iconOf(mode), size: 17, color: color),
              const SizedBox(width: 6),
              Text(
                mode.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
