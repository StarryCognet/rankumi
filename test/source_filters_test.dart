import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/sources/bangumi_api.dart';
import 'package:rankumi/data/sources/bilibili_api.dart';

void main() {
  test('Bangumi 搜索筛选只带需要字段', () {
    const all = BangumiSearchOptions(
      type: 4,
      sort: 'score',
      yearFrom: 2020,
      yearTo: 2022,
      minRating: 8,
      tags: ['科幻', '日常'],
    );
    expect(all.toFilter(), {
      'type': [4],
      'tag': ['科幻', '日常'],
      'air_date': ['>=2020-01-01', '<2023-01-01'],
      'rating': ['>=8.0'],
    });

    const plain = BangumiSearchOptions();
    expect(plain.toFilter(), {
      'type': [2],
    });
    expect(plain.cacheKey, contains('match'));
  });

  test('B 站索引默认筛选取每个分组的第一个值', () {
    const schema = BilibiliIndexSchema(
      filters: [
        BilibiliFilterGroup(
          field: 'area',
          name: '地区',
          values: [
            BilibiliFilterOption('-1', '全部'),
            BilibiliFilterOption('2', '日本'),
          ],
        ),
        BilibiliFilterGroup(
          field: 'year',
          name: '年份',
          values: [
            BilibiliFilterOption('-1', '全部'),
            BilibiliFilterOption('[2022,2023)', '2022'),
          ],
        ),
      ],
      sorts: [],
    );
    expect(schema.defaultSelection, {'area': '-1', 'year': '-1'});
    expect(schema.filters.last.optionOf('[2022,2023)')?.name, '2022');
    expect(schema.filters.last.optionOf('2022'), isNull);
  });
}
