import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../core/platform.dart';
import '../../core/system_proxy.dart';
import '../../data/app_database.dart';
import '../../data/cover_cache.dart';
import '../../data/sources/bangumi_web_session.dart';
import '../../state/app_state.dart';
import '../dialogs.dart';
import '../export/export_service.dart';
import '../glyphs.dart';
import '../theme.dart';
import '../widgets/bili_login_dialog.dart';
import '../widgets/update_dialog.dart';
import 'all_items_page.dart';
import 'stats_page.dart';
import 'trash_page.dart';

/// 设置与登录：邮箱密码优先，个人令牌兜底；另有用户名导入、主题、关于。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: AppBar(
          leading: IconButton(
            icon: const GlyphIcon(Glyphs.chevronBack),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('账号与设置'),
        ),
      ),
      body: const SettingsTab(),
    );
  }
}

/// 「设置」Tab：由 AppShell 直接承载，不含自己的 AppBar。
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key});

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _username = TextEditingController();
  final _proxy = TextEditingController();

  bool _busy = false;
  bool _diagnosing = false;
  String? _error;
  String? _dbPath;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _username.text = app.webSession.username ?? app.username ?? '';
    _proxy.text = app.proxyRules;
    _loadDbPath();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _username.dispose();
    _proxy.dispose();
    super.dispose();
  }

  Future<void> _loadDbPath() async {
    final path = await AppDatabase.databasePath();
    if (mounted) setState(() => _dbPath = path);
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = '操作失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = '先填 Bangumi 邮箱和密码。');
      return;
    }
    final app = context.read<AppState>();
    String? captcha;
    await _run(() async {
      while (true) {
        try {
          await app.loginWithPassword(
            email: email,
            password: password,
            captcha: captcha,
          );
          break;
        } on BangumiCaptchaRequired catch (error) {
          if (!mounted) return;
          final code = await showCaptchaDialog(context, error.imageBytes);
          if (code == null || code.isEmpty) {
            throw AuthException('已取消验证码输入。');
          }
          captcha = code;
        }
      }
      _password.clear();
    });
    if (mounted && _error == null) {
      _username.text = context.read<AppState>().webSession.username ?? email;
    }
  }

  Future<void> _loginWithToken() async {
    final token = await showFormSheet<String>(
      context: context,
      builder: (sheetContext) => const _TokenSheet(),
    );
    if (token == null || token.isEmpty || !mounted) return;
    final app = context.read<AppState>();
    await _run(() => app.loginWithToken(token));
  }

  Future<void> _saveUsername() async {
    final app = context.read<AppState>();
    await app.setUsername(_username.text.trim());
    if (mounted) setState(() => _error = null);
  }

  Future<void> _checkUpdate() async {
    final app = context.read<AppState>();
    try {
      final info = await app.checkForUpdate(force: true);
      if (!mounted) return;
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
      if (!mounted) return;
      await showMessage(context, title: '检查更新失败', message: '$error');
    }
  }

  Future<void> _clearCoverCache() async {
    try {
      await rankumiCacheManager.emptyCache();
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      if (!mounted) return;
      await showMessage(
        context,
        title: '已清理封面缓存',
        message: '内存和磁盘中的封面图已释放，下次浏览会重新下载。',
      );
    } catch (error) {
      if (!mounted) return;
      await showMessage(context, title: '清理失败', message: '$error');
    }
  }

  Future<void> _saveProxy() async {
    final app = context.read<AppState>();
    await _run(() => app.setProxyRules(_proxy.text));
    if (!mounted || _error != null) return;
    await showMessage(
      context,
      title: '代理已应用',
      message: _proxy.text.trim().isEmpty
          ? '已恢复跟随系统代理。'
          : '后续请求会走 ${_proxy.text.trim()}，不用重启 App。',
    );
  }

  Future<void> _clearProxy() async {
    _proxy.clear();
    final app = context.read<AppState>();
    await app.setProxyRules('');
    if (!mounted) return;
    await showMessage(context, title: '已恢复跟随系统代理', message: '代理设置已清空。');
  }

  Future<void> _runDiagnostics() async {
    if (_diagnosing) return;
    setState(() => _diagnosing = true);
    try {
      final app = context.read<AppState>();
      final results = await app.diagnoseNetwork();
      if (!mounted) return;
      await showFloatingDialog<void>(
        context: context,
        child: AlertDialog(
          title: '连接诊断',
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
                SystemProxy.isOverridden
                    ? '手动代理：${SystemProxy.rules}'
                    : '跟随系统代理：${SystemProxy.detectedRules ?? '未检测到'}',
                style: AppTextStyle.caption1.of(context).copyWith(
                  color: context.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              for (final result in results)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      GlyphIcon(
                        result.ok ? Glyphs.check : Glyphs.close,
                        size: 16,
                        color: result.ok
                            ? const Color(0xFF34C759)
                            : context.colorScheme.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(result.name)),
                      Text(
                        result.ok ? result.detail : '失败',
                        style: AppTextStyle.caption1.of(context).copyWith(
                          color: context.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = '诊断失败：$error');
    } finally {
      if (mounted) setState(() => _diagnosing = false);
    }
  }

  Future<void> _exportBackup() async {
    final app = context.read<AppState>();
    try {
      final json = app.exportBackup();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(RegExp(r'[:.]'), '-')
          .substring(0, 16);
      final path = await ExportService.saveJson(json, 'rankumi-backup-$stamp');
      if (!mounted) return;
      if (isDesktop) {
        if (path == null) return;
        await showMessage(context, title: '备份已导出', message: path);
      } else {
        await showMessage(
          context,
          title: '备份已生成',
          message: '已打开分享面板，请选择保存位置。',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = '导出备份失败：$error');
    }
  }

  Future<void> _importBackup() async {
    try {
      final text = await ExportService.pickJsonText();
      if (text == null || !mounted) return;
      final confirmed = await confirmDialog(
        context,
        title: '从备份恢复？',
        message: '会导入备份里的所有谱，同 id 的谱会另存为副本；主题和用户名也会一并恢复。',
        confirm: '导入',
      );
      if (!confirmed || !mounted) return;
      final app = context.read<AppState>();
      final count = await app.importBackup(text);
      if (!mounted) return;
      await showMessage(
        context,
        title: '导入完成',
        message: '已导入 $count 张谱。',
      );
    } catch (error) {
      if (mounted) setState(() => _error = '导入备份失败：$error');
    }
  }

  Future<void> _openTrash() async {
    await BaseNavigator.push<void>(context, const TrashPage());
    if (mounted) setState(() {});
  }

  Future<void> _loginBili() async {
    final app = context.read<AppState>();
    try {
      final ok = await showBiliLoginDialog(context, app: app);
      if (ok && mounted) setState(() => _error = null);
    } catch (error) {
      if (mounted) setState(() => _error = '扫码登录失败：$error');
    }
  }

  Future<void> _logoutBili() async {
    final confirmed = await confirmDialog(
      context,
      title: '退出 B 站登录？',
      message: '只会清除本机的 cookie，不会影响 B 站账号。',
      confirm: '退出登录',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await context.read<AppState>().logoutBili();
    if (mounted) setState(() {});
  }

  Future<void> _logout() async {
    final confirmed = await confirmDialog(
      context,
      title: '退出 Bangumi 登录？',
      message: '只会清除本机的 cookie/令牌，不会影响账号本身。',
      confirm: '退出登录',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await context.read<AppState>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        context.contentTopPadding + 8,
        16,
        context.bottomInset + 32,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Surface(
                  color: SurfaceLevel.card.colorOf(scheme),
                  shape: AppShape.xl,
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: scheme.primary.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: GlyphIcon(
                                app.isLoggedIn
                                    ? Glyphs.check
                                    : AppGlyphs.person,
                                size: 22,
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    app.displayUser,
                                    style: AppTextStyle.headline.of(context),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    app.isLoggedIn
                                        ? '已登录，可以导入私密收藏'
                                        : '未登录也能用；登录只是为了更方便导入自己的收藏',
                                    style: AppTextStyle.caption1
                                        .of(context)
                                        .copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            if (app.isLoggedIn)
                              TextButton(
                                onPressed: _busy ? null : _logout,
                                child: Text(
                                  '退出',
                                  style: TextStyle(color: scheme.error),
                                ),
                              ),
                          ],
                        ),
                        if (_busy) ...[
                          const SizedBox(height: 12),
                          const LinearProgressIndicator(),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Surface(
                            color: scheme.error.withValues(alpha: 0.10),
                            shape: AppShape.sm,
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                _error!,
                                style: AppTextStyle.footnote
                                    .of(context)
                                    .copyWith(color: scheme.error),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                generateSection(
                  title: '我的内容',
                  items: [
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.grid),
                      title: const Text('全部番剧'),
                      subtitle: const Text('跨谱聚合，看每部番分别在哪些谱里'),
                      onPressed: () => BaseNavigator.push<void>(
                        context,
                        const AllItemsPage(),
                      ),
                    ),
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.compare),
                      title: const Text('数据洞察'),
                      subtitle: const Text('评分分布、口味分歧、最高分'),
                      onPressed: () => BaseNavigator.push<void>(
                        context,
                        const StatsPage(),
                      ),
                    ),
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.trash),
                      title: Text('回收站（${app.trashedBoards.length}）'),
                      subtitle: const Text('删除的谱会先放在这里'),
                      onPressed: _openTrash,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (!app.isLoggedIn)
                  generateSection(
                    title: '邮箱密码登录',
                    footer: '密码只用于这次登录，不会保存在本机；登录后只保存 cookie。',
                    items: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                        child: TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            hintText: 'Bangumi 邮箱',
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                        child: SecretTextFormField(
                          controller: _password,
                          decoration: const InputDecoration(hintText: '密码'),
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _login(),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: Row(
                          children: [
                            FilledButton(
                              onPressed: _busy ? null : _login,
                              child: const Text('登录 Bangumi'),
                            ),
                            const SizedBox(width: 10),
                            TextButton(
                              onPressed: _busy ? null : _loginWithToken,
                              child: const Text('用个人令牌'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                if (app.isLoggedIn)
                  generateSection(
                    title: '账号',
                    items: [
                      DecorationListItem(
                        leading: const GlyphIcon(AppGlyphs.lock),
                        title: const Text('登录状态'),
                        subtitle: Text(
                          app.webSession.isLoggedIn
                              ? '邮箱密码登录（cookie 会话）'
                              : '个人令牌',
                        ),
                        onPressed: () {},
                      ),
                      DecorationListItem(
                        leading: const GlyphIcon(AppGlyphs.refresh),
                        title: const Text('刷新登录状态'),
                        onPressed: _busy
                            ? null
                            : () => _run(() async {
                                final app = context.read<AppState>();
                                final ok = await app.webSession.verify();
                                if (ok == false) await app.logout();
                              }),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),
                generateSection(
                  title: '用户名导入',
                  footer: '公开收藏可以直接按用户名读取；私密收藏需要先登录。',
                  items: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _username,
                              decoration: const InputDecoration(
                                hintText: 'Bangumi 用户名，例如 sai',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: _saveUsername,
                            child: const Text('保存'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                generateSection(
                  title: '哔哩哔哩',
                  footer: '扫码登录只读取追番列表，不保存账号密码；登出会清除本机 cookie。',
                  items: [
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.qr),
                      title: Text(
                        app.isBiliLoggedIn
                            ? '已登录：${app.biliSession.username ?? 'B 站用户'}'
                            : '未登录',
                      ),
                      subtitle: Text(
                        app.isBiliLoggedIn
                            ? '可以读取我的追番，并在添加番剧时导入。'
                            : '扫码后可以直接导入自己的 B 站追番。',
                      ),
                      trailing: FilledButton(
                        onPressed: app.isBiliLoggedIn
                            ? _logoutBili
                            : _loginBili,
                        child: Text(app.isBiliLoggedIn ? '退出' : '扫码登录'),
                      ),
                      onPressed: app.isBiliLoggedIn ? null : _loginBili,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                generateSection(
                  title: '存储与缓存',
                  footer: '封面缓存在本机，清理不会影响谱和收藏数据。',
                  items: [
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.trash),
                      title: const Text('清理封面缓存'),
                      subtitle: const Text('释放内存和磁盘里的封面图'),
                      onPressed: _clearCoverCache,
                    ),
                    if (_dbPath != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                        child: Text(
                          '数据文件：$_dbPath',
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                generateSection(
                  title: '网络与代理',
                  footer: '留空则跟随系统代理。Bangumi 和封面 CDN 在国内经常需要代理；'
                      '保存后立即生效，不用重启。',
                  items: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      child: TextField(
                        controller: _proxy,
                        decoration: const InputDecoration(
                          hintText: '例如 127.0.0.1:7890',
                        ),
                        onSubmitted: (_) => _saveProxy(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Row(
                        children: [
                          FilledButton(
                            onPressed: _busy ? null : _saveProxy,
                            child: const Text('保存并应用'),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: _busy ? null : _clearProxy,
                            child: const Text('跟随系统'),
                          ),
                          const Spacer(),
                          OutlinedButton(
                            onPressed: _diagnosing ? null : _runDiagnostics,
                            child: Text(_diagnosing ? '诊断中…' : '测试连接'),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Text(
                        SystemProxy.isOverridden
                            ? '当前：手动代理 ${SystemProxy.rules}'
                            : '当前：系统代理 ${SystemProxy.detectedRules ?? '未检测到'}',
                        style: AppTextStyle.caption2.of(context).copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                generateSection(
                  title: '数据与备份',
                  footer: '备份包含所有谱、主题和用户名，不含密码和登录 cookie。',
                  items: [
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.exportArrow),
                      title: const Text('导出全部备份'),
                      subtitle: const Text('把所有谱保存成一个 JSON 文件'),
                      onPressed: _exportBackup,
                    ),
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.importArrow),
                      title: const Text('从备份恢复'),
                      subtitle: const Text('支持全量备份和单张谱的 JSON'),
                      onPressed: _importBackup,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                generateSection(
                  title: '性能',
                  footer: '低端机建议开启：关闭部分转场动画、降低图片缓存上限，'
                      '大谱每组先只渲染少量卡片。',
                  items: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '性能模式',
                                  style: AppTextStyle.subheadline.of(
                                    context,
                                    emphasized: true,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '番剧很多或手机较旧时开启',
                                  style: AppTextStyle.caption1.of(context)
                                      .copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: app.performanceMode,
                            onChanged: (value) =>
                                app.setPerformanceMode(value),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                generateSection(
                  title: '外观',
                  items: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SegmentedControl<String>(
                          segments: const [
                            ('system', '跟随系统'),
                            ('light', '浅色'),
                            ('dark', '深色'),
                          ],
                          value: app.themeMode,
                          onChanged: app.setThemeMode,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '主题',
                          style: AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                      child: Wrap(
                        spacing: 14,
                        runSpacing: 12,
                        children: [
                          for (final preset in kThemePresets)
                            _ThemeSwatch(
                              preset: preset,
                              selected:
                                  app.themeStyle == preset.style.name &&
                                  app.themeSeed == preset.seed.toARGB32(),
                              onTap: () {
                                // 每套主题的配色与风格是配套的，不再拆开选，
                                // 避免出现「没有名字」的交叉组合。
                                app.setThemeStyle(preset.style.name);
                                app.setThemeSeed(preset.seed.toARGB32());
                              },
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Text(
                        '每套主题自带配色和风格，选择后应用到所有页面。',
                        style: AppTextStyle.caption2
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                generateSection(
                  title: '关于',
                  items: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '谱',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: scheme.onPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                kAppFullName,
                                style: AppTextStyle.subheadline.of(
                                  context,
                                  emphasized: true,
                                ),
                              ),
                              Text(
                                '版本 ${app.appVersion}',
                                style: AppTextStyle.caption2
                                    .of(context)
                                    .copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: Text(
                        '$kSlogan 数据保存在本机 SQLite，导出 JSON 可跨设备迁移。',
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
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
                      onPressed: app.checkingUpdate ? null : _checkUpdate,
                    ),
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.link),
                      title: const Text('Bangumi 主页'),
                      onPressed: () => launchUrl(
                        Uri.parse('https://bgm.tv'),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TokenSheet extends StatefulWidget {
  const _TokenSheet();

  @override
  State<_TokenSheet> createState() => _TokenSheetState();
}

class _TokenSheetState extends State<_TokenSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(sheetToolbarHeight),
        child: AppBar(
          toolbarHeight: sheetToolbarHeight,
          leading: IconButton(
            icon: const GlyphIcon(Glyphs.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('个人令牌登录'),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pop(_controller.text.trim()),
              child: const Text('登录'),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          context.contentTopPadding,
          20,
          context.bottomInset + 24,
        ),
        children: [
          Text(
            '在 Bangumi 令牌页创建一个令牌，粘贴到这里。令牌和 OAuth access token 等价。',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: '粘贴 access token'),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => launchUrl(
                Uri.parse(kBangumiTokenPageUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text('打开令牌页'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final ThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final checkColor = preset.seed.computeLuminance() > 0.6
        ? const Color(0xFF1B1C1F)
        : const Color(0xFFFFFFFF);
    return PressRegion(
      onTap: onTap,
      shape: AppShape.md,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: preset.seed,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? scheme.onSurface : const Color(0x00000000),
                  width: 2,
                ),
              ),
              child: selected
                  ? GlyphIcon(Glyphs.check, size: 18, color: checkColor)
                  : null,
            ),
            const SizedBox(height: 4),
            Text(
              preset.name,
              style: AppTextStyle.caption2
                  .of(context)
                  .copyWith(
                    color: selected
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
