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
          'name': 'app-release.apk',
          'browser_download_url': 'https://github.com/StarryCognet/rankumi/releases/download/v0.3.0/app-release.apk',
          'size': 68000000,
        },
        {
          'name': 'rankumi-v0.3.0-windows-x64.zip',
          'browser_download_url': 'https://github.com/StarryCognet/rankumi/releases/download/v0.3.0/rankumi-v0.3.0-windows-x64.zip',
          'size': 15000000,
        },
        {
          'name': 'sha256sums.txt',
          'browser_download_url': 'https://github.com/StarryCognet/rankumi/releases/download/v0.3.0/sha256sums.txt',
          'size': 200,
        },
      ],
    }, current: '0.2.1');

    expect(info.latest, 'v0.3.0');
    expect(info.hasUpdate, isTrue);
    expect(info.apkUrl, endsWith('app-release.apk'));
    expect(info.apkSize, 68000000);
    expect(info.windowsZipUrl, endsWith('.zip'));
    expect(info.windowsZipSize, 15000000);
    expect(info.checksumsUrl, endsWith('sha256sums.txt'));
    expect(info.notes, contains('新界面'));
    expect(info.notes, isNot(contains('##')));
  });

  test('版本比较', () {
    expect(UpdateService.isNewer('v0.3.0', '0.2.1'), isTrue);
    expect(UpdateService.isNewer('v0.2.1', '0.2.1'), isFalse);
    expect(UpdateService.isNewer('v0.2.0', '0.2.1'), isFalse);
    expect(UpdateService.isNewer('v1.0', '0.9.9'), isTrue);
    expect(UpdateService.isNewer('v0.2.10', '0.2.9'), isTrue);
  });
}
