import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants.dart';
import '../../../data/update_service.dart';
import '../../../state/app_state.dart';
import '../../dialogs.dart';
import '../../glyphs.dart';
import '../../widgets/update_dialog.dart';
import 'settings_scaffold.dart';

const _repoUrl = 'https://github.com/StarryCognet/rankumi';
const _issuesUrl = 'https://github.com/StarryCognet/rankumi/issues';
const _releasesUrl = 'https://github.com/StarryCognet/rankumi/releases';

/// 关于本项目：版本、项目说明、链接、开源许可和数据隐私。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  Future<void> _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  Future<void> _checkUpdate(BuildContext context) async {
    final app = context.read<AppState>();
    try {
      final info = await app.checkForUpdate(force: true);
      if (!context.mounted) return;
      if (info == null || !info.hasUpdate) {
        await showMessage(
          context,
          title: '已是最新版本',
          message: '当前版本 ${app.appVersion}',
        );
        return;
      }
      await showUpdateDialog(context, state: app, info: info);
    } catch (error) {
      if (!context.mounted) return;
      final open = await showFloatingDialog<bool>(
        context: context,
        child: AlertDialog(
          title: '检查更新失败',
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('稍后再试'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('打开 Release 页面'),
            ),
          ],
          child: Text(
            error is UpdateException
                ? '${error.message}\n\n也可以直接打开 Release 页面手动下载。'
                : '检查更新失败：$error',
          ),
        ),
      );
      if (open == true) await _open(_releasesUrl);
    }
  }

  Future<void> _showLicense(BuildContext context) async {
    await showFloatingDialog<void>(
      context: context,
      child: AlertDialog(
        title: '开源许可',
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('好'),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '番谱使用 Flutter 构建，界面层基于 prism_ui。',
              style: AppTextStyle.footnote.of(context),
            ),
            const SizedBox(height: 10),
            Text(
              'prism_ui 以 GPL-3.0 授权，已 vendor 在 third_party/prism_ui。'
              '本项目整体按 GPL-3.0 分发；源码见 GitHub 仓库。',
              style: AppTextStyle.footnote.of(context),
            ),
            const SizedBox(height: 10),
            Text(
              '其他依赖（Flutter、sqflite、cached_network_image 等）遵循各自的开源许可。',
              style: AppTextStyle.footnote.of(context),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    return SettingsScaffold(
      title: '关于番谱',
      children: [
        Surface(
          color: SurfaceLevel.card.colorOf(scheme),
          shape: AppShape.xl,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.asset(
                    'assets/branding/rankumi.png',
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                    cacheWidth: 192,
                    filterQuality: FilterQuality.high,
                    errorBuilder: (context, error, stack) => Container(
                      width: 64,
                      height: 64,
                      alignment: Alignment.center,
                      color: scheme.primary,
                      child: Text(
                        '谱',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: scheme.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        kAppFullName,
                        style: AppTextStyle.title3.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        kSlogan,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '版本 ${app.appVersion}',
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        generateSection(
          title: '这是什么',
          items: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Text(
                '番谱把 Bangumi 收藏和 B 站追番放进同一张谱，用分级、数字、评分、两两对决'
                '四种方式排名，再导出 PNG 或 JSON。所有数据保存在本机，不上传服务器。',
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant, height: 1.55),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        generateSection(
          title: '链接',
          items: [
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.link),
              title: const Text('GitHub 仓库'),
              subtitle: const Text('源码、更新日志与说明'),
              onPressed: () => _open(_repoUrl),
            ),
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.edit),
              title: const Text('问题反馈 / 建议'),
              subtitle: const Text('遇到问题或有新想法，欢迎提 Issue'),
              onPressed: () => _open(_issuesUrl),
            ),
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.exportArrow),
              title: const Text('全部版本'),
              subtitle: const Text('Windows 与 Android 安装包'),
              onPressed: () => _open(_releasesUrl),
            ),
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.explore),
              title: const Text('Bangumi 主页'),
              subtitle: const Text('番剧资料与收藏数据来源'),
              onPressed: () => _open('https://bgm.tv'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        generateSection(
          title: '更新',
          footer: '启动时会自动检查一次，24 小时内不重复请求。',
          items: [
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.refresh),
              title: const Text('检查更新'),
              subtitle: Text(
                app.checkingUpdate
                    ? '正在检查…'
                    : app.availableUpdate != null
                    ? '发现 ${app.availableUpdate!.latest}'
                    : '当前版本 ${app.appVersion}',
              ),
              onPressed: app.checkingUpdate
                  ? null
                  : () => _checkUpdate(context),
            ),
          ],
        ),
        const SizedBox(height: 16),
        generateSection(
          title: '开源与许可',
          footer: '对外分发时，整个应用需要遵守 GPL-3.0。',
          items: [
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.info),
              title: const Text('查看开源许可'),
              subtitle: const Text('prism_ui · GPL-3.0，以及 Flutter 等依赖'),
              onPressed: () => _showLicense(context),
            ),
          ],
        ),
        const SizedBox(height: 16),
        generateSection(
          title: '数据与隐私',
          items: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Text(
                '谱、评分、短评和设置都保存在本机 SQLite。登录只保存 cookie 或令牌，'
                '不保存密码；备份文件不含登录信息。删除谱会先进回收站，可恢复。',
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant, height: 1.55),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Center(
          child: Text(
            kSlogan,
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
