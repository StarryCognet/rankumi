import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/board.dart';
import '../../state/board_controller.dart';
import '../theme.dart';
import 'poster_card.dart';

/// 条目详情底部弹层：改分、移除、打开来源页。
Future<void> showItemSheet(
  BuildContext context,
  BoardController controller,
  BoardItem item,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return ListenableBuilder(
        listenable: controller,
        builder: (sheetContext, _) {
          final current = controller.board.itemByKey(item.ref.key) ?? item;
          final dark = Theme.of(sheetContext).brightness == Brightness.dark;
          return Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
            decoration: BoxDecoration(
              color: dark ? AppColors.inkSurface : AppColors.paperSurface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: dark ? AppColors.inkLine : AppColors.paperLine,
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 96,
                          height: 136,
                          child: current.ref.coverUrl == null
                              ? CoverPlaceholder(
                                  title: current.ref.displayTitle,
                                )
                              : Image.network(
                                  current.ref.coverUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => CoverPlaceholder(
                                    title: current.ref.displayTitle,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              current.ref.displayTitle,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (current.ref.subtitle.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                current.ref.subtitle,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: dark
                                      ? AppColors.textMuted
                                      : Colors.black45,
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 10,
                              runSpacing: 4,
                              children: [
                                if (current.ref.bangumiScore != null)
                                  _Meta(
                                    'Bangumi ${current.ref.bangumiScore!.toStringAsFixed(1)}',
                                  ),
                                if (current.ref.bilibiliScore != null)
                                  _Meta(
                                    'B站 ${current.ref.bilibiliScore!.toStringAsFixed(1)}',
                                  ),
                                if (current.ref.eps != null)
                                  _Meta('${current.ref.eps} 话'),
                                if (current.ref.date != null)
                                  _Meta(current.ref.date!),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (current.ref.url != null)
                                  TextButton.icon(
                                    onPressed: () => launchUrl(
                                      Uri.parse(current.ref.url!),
                                      mode: LaunchMode.externalApplication,
                                    ),
                                    icon: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 15,
                                    ),
                                    label: const Text('打开来源'),
                                  ),
                                TextButton.icon(
                                  onPressed: () {
                                    controller.removeItem(current.ref.key);
                                    Navigator.of(sheetContext).pop();
                                  },
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 15,
                                    color: Colors.redAccent,
                                  ),
                                  label: const Text(
                                    '从谱里移除',
                                    style: TextStyle(color: Colors.redAccent),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    '我的评分',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (var rate = 10; rate >= 1; rate--)
                        _RateChip(
                          label: '$rate',
                          selected: current.effectiveRate == rate,
                          onTap: () => controller.setRate(
                            current.ref.key,
                            current.effectiveRate == rate ? null : rate,
                          ),
                        ),
                      _RateChip(
                        label: '未评',
                        selected: current.effectiveRate == 0,
                        onTap: () => controller.setRate(current.ref.key, null),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _RateChip extends StatelessWidget {
  const _RateChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        width: 38,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? AppColors.coral
              : AppColors.coral.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppColors.coral,
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.textMuted
            : Colors.black54,
      ),
    );
  }
}
