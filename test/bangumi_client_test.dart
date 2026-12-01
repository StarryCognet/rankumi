import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/sources/bangumi_web_session.dart';

void main() {
  test('解析用户主页：昵称、头像、签名、各状态数量与统计', () {
    const html = '''
<div class="headerAvatar"><a href="/user/1285881" class="avatar">
<span class="avatarNeue" style="background-image:url('//lain.bgm.tv/pic/user/c/001/1285881.jpg')"></span>
</a></div>
<div class="inner">
  <div class="name"><a href="/user/1285881">StarryCognet</a> <small class="grey">@1285881</small></div>
</div>
<div class="bio"> 看过的番，终有一谱。 </div>
<div class="network_service"><span class="tip">2026-9-30 加入</span></div>
<div id="anime" class="section">
  <div class="horizontalOptions clearit"><ul>
    <li class="title"><h2><a href="/anime/list/1285881">动画</a></h2></li>
    <li><a href="/anime/list/1285881/do"><span class="type">在看</span> <span class="num">12</span></a></li>
    <li><a href="/anime/list/1285881/collect"><span class="type">看过</span> <span class="num">555</span></a></li>
    <li><a href="/anime/list/1285881/wish"><span class="type">想看</span> <span class="num">195</span></a></li>
    <li><a href="/anime/list/1285881/on_hold"><span class="type">搁置</span> <span class="num">39</span></a></li>
    <li><a href="/anime/list/1285881/dropped"><span class="type">抛弃</span> <span class="num">25</span></a></li>
  </ul></div>
</div>
<div id="userStatsContainers">
  <div id="userStats_all" class="userStatsBlock">
    <div class="gridStats">
      <div class="item"><span class="num">873</span><span class="desc">收藏</span></div>
      <div class="item green"><span class="num">592</span><span class="desc">完成</span></div>
      <div class="item blue"><span class="num">67.8%</span><span class="desc">完成率</span></div>
      <div class="item orange"><span class="num">7.98</span><span class="desc">平均分</span></div>
      <div class="item purple"><span class="num">1.21</span><span class="desc">标准差</span></div>
      <div class="item sky"><span class="num">331</span><span class="desc">评分数</span></div>
    </div>
  </div>
</div>
''';

    final profile = BangumiWebSession().parseProfilePage(
      html,
      fallbackUsername: 'fallback',
    );

    expect(profile.nickname, 'StarryCognet');
    expect(profile.username, '1285881');
    expect(profile.avatar, 'https://lain.bgm.tv/pic/user/c/001/1285881.jpg');
    expect(profile.bio, '看过的番，终有一谱。');
    expect(profile.joinedAt, '2026-9-30 加入');
    expect(profile.countsByType['anime']?[BangumiWebStatus.doing], 12);
    expect(profile.countsByType['anime']?[BangumiWebStatus.collect], 555);
    expect(profile.all.collected, 873);
    expect(profile.all.completed, 592);
    expect(profile.all.completionRate, '67.8%');
    expect(profile.all.averageScore, 7.98);
    expect(profile.all.rated, 331);
  });

  test('解析时间线：动作、条目 id、封面、时间', () {
    const html = '''
<div id="timeline">
  <h4 class="Header">今天</h4>
  <ul>
    <li id="tml_1" class="clearit tml_item" data-item-user="1285881">
      <span class="info_full clearit">想看
        <a href="https://bgm.tv/subject/216371" data-subject-name-cn="莉兹与青鸟" class="l">リズと青い鳥</a>
        <div class="card"><div class="container">
          <a href="https://bgm.tv/subject/216371"><span class="cover"><img src="//lain.bgm.tv/r/200/pic/cover/l/x.jpg" /></span></a>
          <div class="inner"><p class="title"><a href="https://bgm.tv/subject/216371">莉兹与青鸟</a></p></div>
        </div></div>
        <div class="post_actions date"><span title="2026-11-21 16:32" class="titleTip">10天2小时前</span> · mobile</div>
      </span>
    </li>
  </ul>
</div>
''';

    final items = BangumiWebSession().parseTimelinePage(html, isSelf: true);

    expect(items, hasLength(1));
    final item = items.single;
    expect(item.id, '1');
    expect(item.date, '今天');
    expect(item.time, '10天2小时前');
    expect(item.source, 'mobile');
    expect(item.subjectId, 216371);
    expect(item.subjectTitle, '莉兹与青鸟');
    expect(item.imageUrl, 'https://lain.bgm.tv/r/200/pic/cover/l/x.jpg');
    expect(item.action, contains('想看'));
    // 不能把卡片里的简介/评分一起塞进动作文案。
    expect(item.action, isNot(contains('2018年4月21日')));
    expect(item.action, isNot(contains('8.6')));
  });

  test('解析收藏页总页数', () {
    const edgeHtml =
        '<div id="multipage"><span class="p_edge">( 1 / 20 )</span></div>';
    expect(BangumiWebSession().parsePageTotal(edgeHtml), 20);

    const listHtml =
        '<div id="multipage"><a class="p">1</a><a class="p_cur">2</a><a class="p">7</a></div>';
    expect(BangumiWebSession().parsePageTotal(listHtml), 7);

    expect(BangumiWebSession().parsePageTotal('<div></div>'), 1);
  });
}
