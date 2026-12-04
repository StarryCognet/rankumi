import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants.dart';
import '../../../core/errors.dart';
import '../../../data/sources/bangumi_web_session.dart';
import '../../../state/app_state.dart';
import '../../dialogs.dart';
import '../../glyphs.dart';
import '../../widgets/bili_login_dialog.dart';
import 'settings_scaffold.dart';

/// 账号与登录：Bangumi 邮箱密码 / 个人令牌、用户名导入、B 站扫码。
class AccountSettingsPage extends StatefulWidget {
  const AccountSettingsPage({super.key});

  @override
  State<AccountSettingsPage> createState() => _AccountSettingsPageState();
}

class _AccountSettingsPageState extends State<AccountSettingsPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _username = TextEditingController();

  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _username.text = app.webSession.username ?? app.username ?? '';
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _username.dispose();
    super.dispose();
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
      setState(() => _error = '请输入 Bangumi 邮箱和密码');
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

  Future<void> _refreshSession() async {
    await _run(() async {
      final app = context.read<AppState>();
      final ok = await app.webSession.verify();
      if (ok == false) await app.logout();
    });
    if (mounted && _error == null) {
      _username.text = context.read<AppState>().username ?? '';
    }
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

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    return SettingsScaffold(
      title: '账号与登录',
      intro: '登录只用于读取自己的收藏和追番。密码不会保存在本机，只会保存登录后的 cookie。',
      children: [
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(),
          ),
        if (_error != null) SettingsErrorBanner(message: _error!),
        if (app.isLoggedIn)
          generateSection(
            title: 'Bangumi',
            footer: '登录状态会定期校验；失效时会自动清除本机会话。',
            items: [
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.lock),
                title: Text(app.displayUser),
                subtitle: Text(
                  app.webSession.isLoggedIn ? '邮箱密码登录（cookie 会话）' : '个人令牌登录',
                ),
              ),
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.refresh),
                title: const Text('刷新登录状态'),
                subtitle: const Text('重新确认 cookie 或令牌是否仍然有效'),
                onPressed: _busy ? null : _refreshSession,
              ),
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.person),
                title: Text('退出登录', style: TextStyle(color: scheme.error)),
                onPressed: _busy ? null : _logout,
              ),
            ],
          )
        else
          generateSection(
            title: '登录 Bangumi',
            footer: '密码只用于这次登录，不会保存在本机。遇到图形验证码时会弹窗让你输入。',
            items: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(hintText: 'Bangumi 邮箱'),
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
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton(
                        onPressed: _busy ? null : _login,
                        child: const Text('登录 Bangumi'),
                      ),
                      TextButton(
                        onPressed: _busy ? null : _loginWithToken,
                        child: const Text('用个人令牌'),
                      ),
                    ],
                  ),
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
          footer: '扫码登录只读取追番列表，不保存账号密码；退出会清除本机 cookie。',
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
                    ? '可以读取「我的追番」，并在选番时导入。'
                    : '扫码后可以直接导入自己的 B 站追番。',
              ),
              trailing: FilledButton(
                onPressed: app.isBiliLoggedIn ? _logoutBili : _loginBili,
                child: Text(app.isBiliLoggedIn ? '退出' : '扫码登录'),
              ),
              onPressed: app.isBiliLoggedIn ? null : _loginBili,
            ),
          ],
        ),
      ],
    );
  }
}

/// 个人令牌输入面板。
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
