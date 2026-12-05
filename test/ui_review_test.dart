import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:rankumi/core/errors.dart';
import 'package:rankumi/data/models/anime_ref.dart';
import 'package:rankumi/data/models/bangumi_client.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/data/sources/bangumi_api.dart';
import 'package:rankumi/state/app_state.dart';
import 'package:rankumi/state/board_controller.dart';
import 'package:rankumi/ui/modes/tier_view.dart';
import 'package:rankumi/ui/pages/bangumi/subject_detail_page.dart';
import 'package:rankumi/ui/pages/home_page.dart';
import 'package:rankumi/ui/theme.dart';

import 'helpers/test_env.dart';

Widget _host(Widget home) => PrismApp(
  theme: buildPrismTheme(Brightness.light),
  darkTheme: buildPrismTheme(Brightness.dark),
  locale: const Locale('zh', 'CN'),
  supportedLocales: const [Locale('zh', 'CN')],
  localizationsDelegates: const [RankumiLocalizations.delegate],
  builder: (context, child) =>
      ViewScope(size: const Size(360, 800), isMobile: true, child: child!),
  home: home,
);

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _OfflineBangumiApi extends BangumiApi {
  int requests = 0;

  @override
  Future<List<AnimeRef>> getCalendar({int? weekday}) async {
    requests++;
    throw ApiException('离线测试');
  }

  @override
  Future<List<AnimeRef>> getCalendarTopRated() async {
    requests++;
    throw ApiException('离线测试');
  }
}

class _EmptyBangumiApi extends BangumiApi {
  @override
  Future<List<AnimeRef>> getCalendar({int? weekday}) async => const [];

  @override
  Future<List<AnimeRef>> getCalendarTopRated() async => const [];
}

class _SubjectApi extends BangumiApi {
  _SubjectApi(this.episodes);

  final Completer<List<BangumiEpisode>> episodes;
  int episodeRequests = 0;

  @override
  Future<BangumiSubjectDetail?> getSubjectDetail(int subjectId) async =>
      const BangumiSubjectDetail(
        id: 1,
        name: 'Test Subject',
        nameCn: '测试主体',
        summary: '主体内容应先出现。',
      );

  @override
  Future<List<BangumiEpisode>> getEpisodes(int subjectId) {
    episodeRequests++;
    if (episodeRequests == 1) return episodes.future;
    return Future.value([
      const BangumiEpisode(
        id: 2,
        type: 0,
        sort: 1,
        name: 'Episode 1',
        nameCn: '第一话',
      ),
    ]);
  }

  @override
  Future<List<BangumiCharacter>> getCharacters(int subjectId) async => const [];

  @override
  Future<List<BangumiStaff>> getStaff(int subjectId) async => const [];

  @override
  Future<List<BangumiRelation>> getRelations(int subjectId) async => const [];

  @override
  Future<List<BangumiComment>> getComments(
    int subjectId, {
    int limit = 20,
  }) async => const [];
}

double _contrast(Color foreground, Color background) {
  final a = foreground.computeLuminance();
  final b = background.computeLuminance();
  final high = a > b ? a : b;
  final low = a > b ? b : a;
  return (high + 0.05) / (low + 0.05);
}

void main() {
  testWidgets('首页恢复今日新番与高分榜，离线时显示说明并可重试', (tester) async {
    _usePhoneSize(tester);
    final api = _OfflineBangumiApi();
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv(bangumi: api);
    });
    addTearDown(env.close);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: env.app,
        child: _host(const HomeTab()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Bangumi 高分'),
      find.byType(Scrollable).first,
      const Offset(0, -280),
    );

    expect(find.text('今日新番'), findsOneWidget);
    expect(find.text('Bangumi 高分'), findsOneWidget);
    expect(find.textContaining('Bangumi 榜单暂时无法加载'), findsNWidgets(2));
    final beforeRetry = api.requests;
    await tester.tap(find.text('重试').first);
    await tester.pumpAndSettle();
    expect(api.requests, greaterThan(beforeRetry));
    expect(find.textContaining('联网后可以刷新 Bangumi 榜单。'), findsNothing);
  });

  testWidgets('首页多谱列表只构建视口附近的谱卡', (tester) async {
    _usePhoneSize(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv(bangumi: _EmptyBangumiApi());
    });
    addTearDown(env.close);
    env.app.boards = [
      for (var index = 0; index < 120; index++) Board(title: '谱 $index'),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: env.app,
        child: _host(const HomeTab()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('谱 1'), findsOneWidget);
    expect(find.text('谱 119'), findsNothing);
  });

  testWidgets('详情主体先呈现，附属接口失败有独立重试', (tester) async {
    _usePhoneSize(tester);
    final episodes = Completer<List<BangumiEpisode>>();
    final api = _SubjectApi(episodes);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv(bangumi: api);
    });
    addTearDown(env.close);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: env.app,
        child: _host(const SubjectDetailPage(subjectId: 1)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('测试主体'), findsWidgets);
    expect(find.text('主体内容应先出现。'), findsOneWidget);
    expect(find.text('章节'), findsOneWidget);
    expect(find.text('正在加载…'), findsOneWidget);

    episodes.completeError(ApiException('章节暂时不可用'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('章节加载失败'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(api.episodeRequests, 2);
    expect(find.text('第一话'), findsOneWidget);
    expect(find.textContaining('章节加载失败'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('空档位保持紧凑且仍有可用拖放区域', (tester) async {
    _usePhoneSize(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv(bangumi: _EmptyBangumiApi());
    });
    addTearDown(env.close);
    final controller = BoardController(
      board: Board(title: '空谱'),
      app: env.app,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: env.app,
        child: _host(TierView(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    final dropZone = find.ancestor(
      of: find.text('拖到这里').first,
      matching: find.byType(DragTarget<String>),
    );
    expect(tester.getSize(dropZone).height, inInclusiveRange(64, 80));
    expect(tester.takeException(), isNull);
  });

  test('语义颜色对比达标且保留全部主题预设', () {
    expect(kThemePresets, hasLength(6));
    for (final preset in kThemePresets) {
      for (final brightness in Brightness.values) {
        final scheme = buildPrismTheme(
          brightness,
          style: preset.style.name,
          seed: preset.seed.toARGB32(),
        ).colorScheme;
        expect(
          _contrast(scheme.onSurface, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(scheme.onSurfaceVariant, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(scheme.onSecondary, scheme.secondary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(scheme.onTertiary, scheme.tertiary),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
  });
}
