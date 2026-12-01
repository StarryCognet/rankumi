import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../data/sources/bangumi_api.dart';

/// Bangumi 全站搜索的筛选表单。
class BangumiSearchSheet extends StatefulWidget {
  const BangumiSearchSheet({super.key, required this.initial});

  final BangumiSearchOptions initial;

  @override
  State<BangumiSearchSheet> createState() => _BangumiSearchSheetState();
}

class _BangumiSearchSheetState extends State<BangumiSearchSheet> {
  static const _types = {1: '书籍', 2: '动画', 3: '音乐', 4: '游戏', 6: '三次元'};
  static const _sorts = {
    'match': '匹配度',
    'heat': '热度',
    'rank': '排名',
    'score': '评分',
  };
  static const _years = <String, (int, int)?>{
    '全部': null,
    '2026': (2026, 2026),
    '2025': (2025, 2025),
    '2024': (2024, 2024),
    '2023': (2023, 2023),
    '2022': (2022, 2022),
    '2021': (2021, 2021),
    '2020 年代': (2020, 2029),
    '2010 年代': (2010, 2019),
    '2000 年代': (2000, 2009),
    '90 年代': (1990, 1999),
  };
  static const _ratings = <String, double?>{
    '不限': null,
    '≥ 6': 6,
    '≥ 7': 7,
    '≥ 8': 8,
    '≥ 9': 9,
  };

  late int _type = widget.initial.type;
  late String _sort = widget.initial.sort;
  late int? _yearFrom = widget.initial.yearFrom;
  late int? _yearTo = widget.initial.yearTo;
  late double? _rating = widget.initial.minRating;
  late final TextEditingController _tags = TextEditingController(
    text: widget.initial.tags.join('、'),
  );

  @override
  void dispose() {
    _tags.dispose();
    super.dispose();
  }

  String get _yearKey {
    for (final entry in _years.entries) {
      final range = entry.value;
      if (range == null && _yearFrom == null && _yearTo == null) {
        return entry.key;
      }
      if (range != null && range.$1 == _yearFrom && range.$2 == _yearTo) {
        return entry.key;
      }
    }
    return '全部';
  }

  String get _ratingKey {
    for (final entry in _ratings.entries) {
      if (entry.value == _rating) return entry.key;
    }
    return '不限';
  }

  List<String> get _parsedTags => _tags.text
      .split(RegExp(r'[,，、\s]+'))
      .map((tag) => tag.trim())
      .where((tag) => tag.isNotEmpty)
      .take(5)
      .toList();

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
            Text(
              'Bangumi 搜索筛选',
              style: AppTextStyle.title3.of(context, emphasized: true),
            ),
            Text(
              '按条目类型、开播年份、评分和排序查询；搜索词仍走 Bangumi 全站搜索。',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
            _groupTitle(context, '条目类型'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final entry in _types.entries)
                  Chip(
                    label: entry.value,
                    selected: _type == entry.key,
                    onPressed: () => setState(() => _type = entry.key),
                  ),
              ],
            ),
            _groupTitle(context, '排序'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final entry in _sorts.entries)
                  Chip(
                    label: entry.value,
                    selected: _sort == entry.key,
                    onPressed: () => setState(() => _sort = entry.key),
                  ),
              ],
            ),
            _groupTitle(context, '开播年份'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final entry in _years.entries)
                  Chip(
                    label: entry.key,
                    selected: _yearKey == entry.key,
                    onPressed: () {
                      setState(() {
                        _yearFrom = entry.value?.$1;
                        _yearTo = entry.value?.$2;
                      });
                    },
                  ),
              ],
            ),
            _groupTitle(context, '最低评分'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final entry in _ratings.entries)
                  Chip(
                    label: entry.key,
                    selected: _ratingKey == entry.key,
                    onPressed: () => setState(() => _rating = entry.value),
                  ),
              ],
            ),
            _groupTitle(context, '标签（可选）'),
            TextField(
              controller: _tags,
              decoration: const InputDecoration(hintText: '例如 科幻、日常，最多 5 个'),
              onChanged: (_) => setState(() {}),
            ),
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
                    onPressed: () => Navigator.of(context).pop(
                      BangumiSearchOptions(
                        type: _type,
                        sort: _sort,
                        yearFrom: _yearFrom,
                        yearTo: _yearTo,
                        minRating: _rating,
                        tags: _parsedTags,
                      ),
                    ),
                    child: const Text('应用'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(
      text,
      style: AppTextStyle.subheadline.of(context, emphasized: true),
    ),
  );
}
