import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rankumi/core/errors.dart';
import 'package:rankumi/core/http_json.dart';
import 'package:rankumi/data/sources/bangumi_api.dart';

BangumiApi _api(MockClient client) =>
    BangumiApi(http: JsonHttp(client: client));

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('解析评分分布、关联条目和短评', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/v0/subjects/1') {
        return _json({
          'id': 1,
          'name': 'Test',
          'name_cn': '测试番',
          'summary': '简介',
          'platform': 'TV',
          'date': '2026-01-01',
          'eps': 12,
          'images': {'large': 'https://lain.bgm.tv/pic/cover/l/1.jpg'},
          'rating': {
            'score': 8.2,
            'rank': 100,
            'total': 30,
            'count': {'10': 10, '9': 20, '1': 0},
          },
          'tags': [
            {'name': '治愈', 'count': 30},
          ],
          'infobox': [
            {'key': '导演', 'value': '某人'},
          ],
        });
      }
      if (request.url.path == '/v0/subjects/1/relations') {
        return _json([
          {
            'id': 2,
            'name': 'Sequel',
            'name_cn': '续集',
            'relation': '续集',
            'images': {'common': 'https://lain.bgm.tv/pic/cover/c/2.jpg'},
          },
        ]);
      }
      if (request.url.path == '/v0/subjects/1/comments') {
        return _json({
          'data': [
            {
              'user': {
                'username': 'sai',
                'nickname': 'Sai',
                'avatar': {'large': 'https://lain.bgm.tv/pic/user/l/sai.jpg'},
              },
              'rate': 9,
              'comment': '很好看',
              'updated_at': '2026-12-01',
            },
          ],
        });
      }
      return http.Response('not found', 404);
    });
    final api = _api(client);

    final detail = await api.getSubjectDetail(1);
    expect(detail, isNotNull);
    expect(detail!.ratingCounts, {10: 10, 9: 20});
    expect(detail.score, 8.2);
    expect(detail.ratingTotal, 30);

    final relations = await api.getRelations(1);
    expect(relations, hasLength(1));
    expect(relations.single.id, 2);
    expect(relations.single.displayTitle, '续集');
    expect(relations.single.relation, '续集');

    final comments = await api.getComments(1);
    expect(comments, hasLength(1));
    expect(comments.single.displayName, 'Sai');
    expect(comments.single.rate, 9);
    expect(comments.single.comment, '很好看');
  });

  test('读取和更新 Bangumi 收藏，需要个人令牌', () async {
    Map<String, dynamic>? posted;
    final client = MockClient((request) async {
      if (request.url.path == '/v0/users/-/collections/1') {
        if (request.method == 'POST') {
          posted = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response('', 202);
        }
        return _json({
          'subject_id': 1,
          'type': 3,
          'rate': 8,
          'ep_status': 5,
          'comment': '',
          'private': false,
        });
      }
      return http.Response('not found', 404);
    });
    final api = _api(client);

    expect(await api.getMyCollection(1), isNull);
    await expectLater(
      api.updateMyCollection(1, type: 3, rate: 8),
      throwsA(isA<AuthException>()),
    );

    api.setToken('test-token');
    final collection = await api.getMyCollection(1);
    expect(collection, isNotNull);
    expect(collection!.type, 3);
    expect(collection.rate, 8);
    expect(collection.epStatus, 5);

    await api.updateMyCollection(
      1,
      type: 3,
      rate: 9,
    );
    expect(posted?['type'], 3);
    expect(posted?['rate'], 9);
    expect(posted?.containsKey('ep_status'), isFalse);
    expect(posted?.containsKey('vol_status'), isFalse);
    expect(posted?.containsKey('private'), isFalse);
    expect(posted?.containsKey('tags'), isFalse);
    expect(posted?.containsKey('comment'), isFalse);
  });

  test('本周高分合并去重后按评分倒序', () async {
    final client = MockClient(
      (_) async => _json([
        {
          'weekday': {'id': 1},
          'items': [
            {'id': 1, 'name': 'A', 'rating': {'score': 7.0}},
            {'id': 2, 'name': 'B', 'rating': {'score': 9.0}},
          ],
        },
        {
          'weekday': {'id': 2},
          'items': [
            {'id': 1, 'name': 'A', 'rating': {'score': 7.0}},
            {'id': 3, 'name': 'C', 'rating': {'score': 8.0}},
          ],
        },
      ]),
    );
    final api = _api(client);

    final items = await api.getCalendarTopRated();

    expect(items.map((item) => item.bangumiId), [2, 3, 1]);
    expect(items.first.bangumiScore, 9.0);
  });
}
