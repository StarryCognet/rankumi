import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../core/platform.dart';
import '../../data/app_database.dart';
import '../../data/sources/bangumi_auth.dart';
import '../../state/app_state.dart';
import '../theme.dart';

/// 设置与登录：个人令牌优先，OAuth 作为高级选项；另有用户名导入、主题、关于。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _token = TextEditingController();
  final _clientId = TextEditingController();
  final _clientSecret = TextEditingController();
  final _username = TextEditingController();
  final _code = TextEditingController();

  bool _busy = false;
  bool _obscureToken = true;
  bool _obscureSecret = true;
  String? _error;
  String? _dbPath;

  @override
  void initState() {
    super.initState();
    _loadSavedValues();
  }

  @override
  void dispose() {
    _token.dispose();
    _clientId.dispose();
    _clientSecret.dispose();
    _username.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _loadSavedValues() async {
    final app = context.read<AppState>();
    final (id, secret) = await app.secure.readClient();
    final dbPath = await AppDatabase.databasePath();
    if (!mounted) return;
    setState(() {
      if (id != null) _clientId.text = id;
      if (secret != null) _clientSecret.text = secret;
      _username.text = app.username ?? '';
      _dbPath = dbPath;
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  bool _validateClient() {
    if (_clientId.text.trim().isEmpty || _clientSecret.text.trim().isEmpty) {
      setState(
        () => _error =
            '先填 Client ID 和 Client Secret。'
            '在 bgm.tv/dev/app 注册应用后就能拿到，回调地址见下方。',
      );
      return false;
    }
    setState(() => _error = null);
    return true;
  }

  Future<void> _run(Future<void> Function() task, String success) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
      _toast(success);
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

  Future<void> _saveClient() async {
    if (!_validateClient()) return;
    final app = context.read<AppState>();
    await _run(
      () => app.saveClientConfig(
        clientId: _clientId.text.trim(),
        clientSecret: _clientSecret.text.trim(),
      ),
      'Client 配置已保存到系统凭据存储',
    );
  }

  Future<void> _openTokenPage() async {
    final opened = await launchUrl(
      Uri.parse(kBangumiTokenPageUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      setState(() => _error = '没能打开浏览器，请手动访问 $kBangumiTokenPageUrl');
    }
  }

  Future<void> _pasteToken() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      setState(() => _error = '剪贴板里没有文本，先在令牌页复制令牌。');
      return;
    }
    _token.text = text;
    await _loginWithToken();
  }

  Future<void> _loginWithToken() async {
    final token = _token.text.trim();
    if (token.isEmpty) {
      setState(() => _error = '先粘贴 Bangumi 个人令牌。');
      return;
    }
    final app = context.read<AppState>();
    await _run(() async {
      await app.loginWithToken(token);
      _token.clear();
    }, '已登录 Bangumi');
  }

  Future<void> _loginDesktop() async {
    if (!_validateClient()) return;
    final app = context.read<AppState>();
    await _run(
      () => app.loginDesktop(
        clientId: _clientId.text.trim(),
        clientSecret: _clientSecret.text.trim(),
      ),
      '已登录 Bangumi',
    );
  }

  Future<void> _openAuthorizePage() async {
    if (_clientId.text.trim().isEmpty) {
      setState(() => _error = '先填 Client ID，才能拼出授权链接。');
      return;
    }
    final app = context.read<AppState>();
    final uri = Uri.parse(
      app.auth.buildAuthorizeUrl(
        clientId: _clientId.text.trim(),
        redirectUri: kMobileOAuthRedirect,
        state: 'rankumi-${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        setState(() => _error = '没能打开浏览器，请手动访问：$uri');
      }
    } catch (error) {
      if (mounted) setState(() => _error = '打开授权页失败：$error');
    }
  }

  Future<void> _completeWithCode() async {
    if (!_validateClient()) return;
    final code = BangumiAuth.parseCode(_code.text);
    if (code == null || code.isEmpty) {
      setState(() => _error = '没能从粘贴内容里认出 code，请粘贴完整的回调 URL。');
      return;
    }
    final app = context.read<AppState>();
    await _run(
      () => app.completeOAuth(
        clientId: _clientId.text.trim(),
        clientSecret: _clientSecret.text.trim(),
        code: code,
        redirectUri: kMobileOAuthRedirect,
      ),
      '已登录 Bangumi',
    );
  }

  Future<void> _saveUsername() async {
    final app = context.read<AppState>();
    await app.setUsername(_username.text.trim());
    _toast('用户名已保存');
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('退出 Bangumi 登录？'),
        content: const Text('只会清除本机的 token，用户名和 Client 配置会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('退出登录'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<AppState>().logout();
    _toast('已退出登录');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('设置与登录')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
            children: [
              _accountSection(app),
              const SizedBox(height: 14),
              _appearanceSection(app),
              const SizedBox(height: 14),
              _aboutSection(app),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ 账号

  Widget _accountSection(AppState app) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? AppColors.textMuted : Colors.black45;
    return _Section(
      title: 'Bangumi 账号',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.coral.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  app.isLoggedIn
                      ? Icons.verified_user_outlined
                      : Icons.person_outline_rounded,
                  color: AppColors.coral,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.displayUser,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      app.isLoggedIn ? '已登录，可以读取私密收藏' : '未登录；公开收藏仍可用「用户名」导入',
                      style: TextStyle(fontSize: 11.5, color: muted),
                    ),
                  ],
                ),
              ),
              if (app.hasOAuthToken)
                TextButton(
                  onPressed: _busy ? null : _logout,
                  child: const Text(
                    '退出登录',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                ),
            ],
          ),
          if (_busy)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: const LinearProgressIndicator(minHeight: 4),
              ),
            ),
          if (_error != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                _error!,
                style: const TextStyle(fontSize: 12, height: 1.45),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            '个人令牌登录（推荐）',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: dark ? AppColors.text : AppColors.textDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '不用注册 OAuth 应用，也不用填回调地址：在 Bangumi 令牌页创建一个令牌，'
            '复制后粘贴到这里即可。令牌和 OAuth 的 access token 等价。',
            style: TextStyle(fontSize: 11.5, height: 1.5, color: muted),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _token,
                  obscureText: _obscureToken,
                  style: const TextStyle(
                    fontFamily: 'Consolas',
                    fontSize: 12.5,
                  ),
                  decoration: InputDecoration(
                    labelText: '个人令牌',
                    hintText: '粘贴 access token',
                    isDense: true,
                    suffixIcon: IconButton(
                      tooltip: _obscureToken ? '显示' : '隐藏',
                      onPressed: () =>
                          setState(() => _obscureToken = !_obscureToken),
                      icon: Icon(
                        _obscureToken
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : _loginWithToken,
                child: const Text('登录'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _openTokenPage,
                icon: const Icon(Icons.open_in_new_rounded, size: 17),
                label: const Text('打开令牌页'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _pasteToken,
                icon: const Icon(Icons.content_paste_rounded, size: 17),
                label: const Text('从剪贴板粘贴并登录'),
              ),
              TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(kBangumiTokenHowToUrl),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.help_outline_rounded, size: 17),
                label: const Text('怎么获取'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '令牌页需要先在 next.bgm.tv 登录，创建时可以自选有效期。',
            style: TextStyle(fontSize: 11, height: 1.5, color: muted),
          ),
          const SizedBox(height: 16),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: 4),
              leading: Icon(
                Icons.settings_suggest_outlined,
                size: 19,
                color: muted,
              ),
              title: Text(
                '高级：自建 OAuth 应用',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: dark ? AppColors.text : AppColors.textDark,
                ),
              ),
              subtitle: Text(
                '想用浏览器回环或自己的应用登录时再配置',
                style: TextStyle(fontSize: 11, color: muted),
              ),
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '先到 Bangumi 注册一个应用，把下面两个回调地址都填进应用后台。'
                      'Secret 只保存在本机凭据存储里。',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _clientId,
                      decoration: const InputDecoration(
                        labelText: 'Client ID',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _clientSecret,
                      obscureText: _obscureSecret,
                      decoration: InputDecoration(
                        labelText: 'Client Secret',
                        isDense: true,
                        suffixIcon: IconButton(
                          tooltip: _obscureSecret ? '显示' : '隐藏',
                          onPressed: () =>
                              setState(() => _obscureSecret = !_obscureSecret),
                          icon: Icon(
                            _obscureSecret
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _CodeLine(
                      label: '桌面回调',
                      value: app.auth.desktopRedirectUri,
                    ),
                    const SizedBox(height: 4),
                    _CodeLine(label: '移动回调', value: kMobileOAuthRedirect),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _saveClient,
                          icon: const Icon(Icons.save_outlined, size: 17),
                          label: const Text('保存配置'),
                        ),
                        if (isDesktop)
                          FilledButton.icon(
                            onPressed: _busy ? null : _loginDesktop,
                            icon: const Icon(Icons.login_rounded, size: 17),
                            label: const Text('用浏览器登录'),
                          )
                        else
                          FilledButton.icon(
                            onPressed: _busy ? null : _openAuthorizePage,
                            icon: const Icon(
                              Icons.open_in_browser_rounded,
                              size: 17,
                            ),
                            label: const Text('打开授权页'),
                          ),
                        TextButton.icon(
                          onPressed: () => launchUrl(
                            Uri.parse(kBangumiAppRegisterUrl),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(
                            Icons.help_outline_rounded,
                            size: 17,
                          ),
                          label: const Text('怎么注册应用'),
                        ),
                      ],
                    ),
                    if (isDesktop) ...[
                      const SizedBox(height: 6),
                      Text(
                        '登录时会临时监听 127.0.0.1:$kDesktopOAuthPort，'
                        '授权完成后浏览器会显示「授权完成」。',
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.5,
                          color: muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 14),
                    Text(
                      '回调失败时，粘贴回调 URL 或 code',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: dark ? AppColors.text : AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _code,
                            decoration: const InputDecoration(
                              hintText:
                                  'https://rankumi.app/oauth/callback?code=…',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: _busy ? null : _completeWithCode,
                          child: const Text('完成登录'),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 14),
          Text(
            '只用用户名（不需要登录）',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: dark ? AppColors.text : AppColors.textDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '公开收藏可以直接按用户名读取；私密收藏需要先登录（个人令牌或 OAuth）。',
            style: TextStyle(fontSize: 11.5, height: 1.5, color: muted),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _username,
                  decoration: const InputDecoration(
                    hintText: 'Bangumi 用户名，例如 sai',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: _saveUsername, child: const Text('保存')),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ 外观

  Widget _appearanceSection(AppState app) {
    return _Section(
      title: '外观',
      child: Align(
        alignment: Alignment.centerLeft,
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: 'system',
              label: Text('跟随系统'),
              icon: Icon(Icons.brightness_auto_rounded, size: 16),
            ),
            ButtonSegment(
              value: 'light',
              label: Text('浅色'),
              icon: Icon(Icons.light_mode_rounded, size: 16),
            ),
            ButtonSegment(
              value: 'dark',
              label: Text('深色'),
              icon: Icon(Icons.dark_mode_rounded, size: 16),
            ),
          ],
          selected: {app.themeMode},
          onSelectionChanged: (values) => app.setThemeMode(values.first),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ 关于

  Widget _aboutSection(AppState app) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? AppColors.textMuted : Colors.black45;
    return _Section(
      title: '关于',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.coral, AppColors.amber],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: const Text(
                  '谱',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    kAppFullName,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '版本 $kAppVersion · $platformLabel',
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(kSlogan, style: TextStyle(fontSize: 12, color: muted)),
          const SizedBox(height: 12),
          if (_dbPath != null) ...[
            Text(
              '数据文件',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
            const SizedBox(height: 3),
            SelectableText(
              _dbPath!,
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: dark ? AppColors.textMuted : Colors.black54,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: () => launchUrl(
                  Uri.parse('https://bgm.tv'),
                  mode: LaunchMode.externalApplication,
                ),
                child: const Text('Bangumi 主页'),
              ),
              TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(kBangumiAppRegisterUrl),
                  mode: LaunchMode.externalApplication,
                ),
                child: const Text('开发者应用注册'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: dark ? AppColors.inkSurface : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: dark ? AppColors.text : AppColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _CodeLine extends StatelessWidget {
  const _CodeLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? AppColors.textMuted : Colors.black45;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 62,
          child: Text(label, style: TextStyle(fontSize: 11, color: muted)),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.35,
              fontFamily: 'Consolas',
              color: dark ? AppColors.text : AppColors.textDark,
            ),
          ),
        ),
      ],
    );
  }
}
