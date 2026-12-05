import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/update_service.dart';

void main() {
  test('解析最新 Release：APK / Windows zip / 校验文件', () {
    final info = UpdateService.parseRelease({
      'tag_name': 'v0.3.0',
      'html_url': 'https://github.com/StarryCognet/rankumi/releases/tag/v0.3.0',
      'body': '## 更新\n- 新界面\n- 网络优化',
      'assets': [
        {
          'name': 'Rankumi-v0.3.0-android.apk',
          'browser_download_url': 'https://github.com/StarryCognet/rankumi/releases/download/v0.3.0/Rankumi-v0.3.0-android.apk',
          'size': 68000000,
        },
        {
          'name': 'Rankumi-v0.3.0-windows-x64-portable.zip',
          'browser_download_url': 'https://github.com/StarryCognet/rankumi/releases/download/v0.3.0/Rankumi-v0.3.0-windows-x64-portable.zip',
          'size': 15000000,
        },
        {
          'name': 'Rankumi-v0.3.0-sha256sums.txt',
          'browser_download_url': 'https://github.com/StarryCognet/rankumi/releases/download/v0.3.0/Rankumi-v0.3.0-sha256sums.txt',
          'size': 200,
        },
      ],
    }, current: '0.2.1');

    expect(info.latest, 'v0.3.0');
    expect(info.hasUpdate, isTrue);
    expect(info.apkUrl, endsWith('Rankumi-v0.3.0-android.apk'));
    expect(info.apkSize, 68000000);
    expect(
      info.windowsZipUrl,
      endsWith('Rankumi-v0.3.0-windows-x64-portable.zip'),
    );
    expect(info.windowsZipSize, 15000000);
    expect(info.checksumsUrl, endsWith('Rankumi-v0.3.0-sha256sums.txt'));
    expect(info.notes, contains('新界面'));
    expect(info.notes, isNot(contains('##')));
  });

  test('Atom feed 解析最新 release（API 限流时的回退）', () {
    const xml = '''
<feed xmlns="http://www.w3.org/2005/Atom">
  <entry>
    <link rel="alternate" type="text/html" href="https://github.com/StarryCognet/rankumi/releases/tag/v0.3.0"/>
    <title>Rankumi · 番谱 v0.3.0</title>
    <content type="html">&lt;h1&gt;Rankumi v0.3.0&lt;/h1&gt;&lt;ul&gt;&lt;li&gt;&lt;strong&gt;新功能&lt;/strong&gt;：应用内更新&lt;/li&gt;&lt;/ul&gt;</content>
  </entry>
  <entry>
    <link rel="alternate" type="text/html" href="https://github.com/StarryCognet/rankumi/releases/tag/v0.2.1"/>
    <title>old</title>
    <content type="html">old</content>
  </entry>
</feed>''';
    final info = UpdateService.parseAtom(xml, current: '0.2.1');
    expect(info.latest, 'v0.3.0');
    expect(info.hasUpdate, isTrue);
    expect(info.releaseUrl, endsWith('/releases/tag/v0.3.0'));
    expect(
      info.apkUrl,
      'https://github.com/StarryCognet/rankumi/releases/download/v0.3.0/Rankumi-v0.3.0-android.apk',
    );
    expect(
      info.windowsZipUrl,
      'https://github.com/StarryCognet/rankumi/releases/download/v0.3.0/Rankumi-v0.3.0-windows-x64-portable.zip',
    );
    expect(info.checksumsUrl, endsWith('/Rankumi-v0.3.0-sha256sums.txt'));
    expect(info.notes, contains('新功能'));
  });

  test('版本比较', () {
    expect(UpdateService.isNewer('v0.3.0', '0.2.1'), isTrue);
    expect(UpdateService.isNewer('v0.2.1', '0.2.1'), isFalse);
    expect(UpdateService.isNewer('v0.2.0', '0.2.1'), isFalse);
    expect(UpdateService.isNewer('v1.0', '0.9.9'), isTrue);
    expect(UpdateService.isNewer('v0.2.10', '0.2.9'), isTrue);
  });
}
