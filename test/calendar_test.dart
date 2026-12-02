import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rankumi/core/http_json.dart';
import 'package:rankumi/data/sources/bangumi_api.dart';

Map<String, dynamic> _item(int id, String name, double score) => {
  'id': id,
  'name': name,
  'name_cn': name,
  'air_date': '2026-12-02',
  'images': {
    'large': 'https://lain.bgm.tv/pic/cover/l/$id.jpg',
    'common': 'https://lain.bgm.tv/pic/cover/c/$id.jpg',
  },
  'rating': {'score': score, 'total': 100},
};

void main() {
  test('getCalendar 只取当天条目，并按评分从高到低', () async {
    final payload = [
      {
        'weekday': {'id': 3},
        'items': [_item(1, '低分番', 6.2), _item(2, '高分番', 9.1)],
      },
      {
        'weekday': {'id': 4},
        'items': [_item(3, '别的日子', 8.0)],
      },
    ];
    final client = MockClient((request) async {
      expect(request.url.path, '/calendar');
      return http.Response(
        jsonEncode(payload),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final api = BangumiApi(http: JsonHttp(client: client));

    final items = await api.getCalendar(weekday: 3);

    expect(items.map((item) => item.displayTitle), ['高分番', '低分番']);
    expect(items.first.bangumiScore, 9.1);
    expect(items.first.bangumiId, 2);
    expect(items.every((item) => item.source == 'bangumi'), isTrue);
  });

  test('没有匹配的星期时退回全部条目', () async {
    final payload = [
      {
        'weekday': {'id': 1},
        'items': [_item(1, '周一番', 7.0)],
      },
    ];
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode(payload),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    final api = BangumiApi(http: JsonHttp(client: client));

    final items = await api.getCalendar(weekday: 6);

    expect(items.map((item) => item.displayTitle), ['周一番']);
  });
}
