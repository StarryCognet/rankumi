import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/sources/bangumi_web_session.dart';

void main() {
  final html = '''
<!doctype html><html><body>
<ul id="browserItemList">
  <li id="item_557818" class="item odd clearit">
    <a href="/subject/557818" class="subjectCover cover ll coverPortrait">
      <span class="image"><img src="//lain.bgm.tv/r/400/pic/cover/l/00/40/557818_R3xCC.jpg" class="cover" /></span>
    </a>
    <div class="inner">
      <h3><a href="/subject/557818" class="l">小羊肖恩3：怪兽来袭</a> <small class="grey">Shaun the Sheep: The Beast of Mossy Bottom</small></h3>
      <p class="info tip">1话 / 2026年9月18日 / Steve Cox</p>
      <p class="collectInfo"><span class="starstop-s"><span class="starlight stars6"></span></span><span class="tip_j">2026-10-31</span></p>
    </div>
  </li>
  <li id="item_610494" class="item even clearit">
    <a href="/subject/610494" class="subjectCover"><img src="http://lain.bgm.tv/x.jpg" class="cover" /></a>
    <div class="inner">
      <h3><a href="/subject/610494" class="l">剧场版 吉伊卡哇</a></h3>
      <p class="info tip">1话 / 2026年7月24日</p>
      <p class="collectInfo"><span class="starstop-s"><span class="starlight stars0"></span></span></p>
    </div>
  </li>
</ul>
</body></html>
''';

  test('收藏页 HTML 解析出 id/标题/封面/评分/日期', () {
    final session = BangumiWebSession();
    final items = session.parseCollectionPage(html);

    expect(items.length, 2);

    final first = items.first;
    expect(first.bangumiId, 557818);
    expect(first.displayTitle, '小羊肖恩3：怪兽来袭');
    expect(first.subtitle, 'Shaun the Sheep: The Beast of Mossy Bottom');
    expect(first.coverUrl, startsWith('https://lain.bgm.tv/'));
    expect(first.collectionRate, 6);
    expect(first.eps, 1);
    expect(first.date, '2026年9月18日');
    expect(first.url, 'https://bgm.tv/subject/557818');

    final second = items[1];
    expect(second.bangumiId, 610494);
    expect(second.collectionRate, isNull);
    expect(second.coverUrl, startsWith('https://lain.bgm.tv/'));
  });

  test('没有 browserItemList 时返回空列表', () {
    final session = BangumiWebSession();
    expect(session.parseCollectionPage('<html><body></body></html>'), isEmpty);
  });
}
