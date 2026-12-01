import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../data/sources/bilibili_api.dart';

/// B 站番剧索引的筛选表单。
class BiliFilterSheet extends StatefulWidget {
  const BiliFilterSheet({
    super.key,
    required this.schema,
    required this.selection,
  });

  final BilibiliIndexSchema schema;
  final Map<String, String> selection;

  @override
  State<BiliFilterSheet> createState() => _BiliFilterSheetState();
}

class _BiliFilterSheetState extends State<BiliFilterSheet> {
  late final Map<String, String> _temp = Map.of(widget.selection);

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  '筛选番剧',
                  style: AppTextStyle.title3.of(context, emphasized: true),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    setState(() {
                      for (final group in widget.schema.filters) {
                        _temp[group.field] = group.values.first.keyword;
                      }
                    });
                  },
                  child: const Text('重置'),
                ),
              ],
            ),
            Text(
              '条件直接交给 B 站官方索引，支持年份区间与风格组合。',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            for (final group in widget.schema.filters) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Text(
                  group.name,
                  style: AppTextStyle.subheadline.of(context, emphasized: true),
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final option in group.values)
                    Chip(
                      label: option.name,
                      selected: (_temp[group.field] ?? '-1') == option.keyword,
                      onPressed: () {
                        setState(() => _temp[group.field] = option.keyword);
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.of(context)
                            .pop(Map<String, String>.of(_temp)),
                    child: const Text('应用筛选'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
