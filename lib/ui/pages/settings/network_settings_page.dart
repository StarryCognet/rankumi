import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/system_proxy.dart';
import '../../../state/app_state.dart';
import '../../dialogs.dart';
import '../../glyphs.dart';
import 'settings_scaffold.dart';

/// 网络与代理：手动代理、跟随系统，以及四项连通性自检。
class NetworkSettingsPage extends StatefulWidget {
  const NetworkSettingsPage({super.key});

  @override
  State<NetworkSettingsPage> createState() => _NetworkSettingsPageState();
}

class _NetworkSettingsPageState extends State<NetworkSettingsPage> {
  final _proxy = TextEditingController();

  bool _busy = false;
  bool _diagnosing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _proxy.text = context.read<AppState>().proxyRules;
  }

  @override
  void dispose() {
    _proxy.dispose();
    super.dispose();
  }

  Future<void> _saveProxy() async {
    final app = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await app.setProxyRules(_proxy.text);
      if (!mounted) return;
      await showMessage(
        context,
        title: '代理已应用',
        message: _proxy.text.trim().isEmpty
            ? '已恢复跟随系统代理。'
            : '后续请求会走 ${_proxy.text.trim()}，不用重启 App。',
      );
    } catch (error) {
      if (mounted) setState(() => _error = '保存代理失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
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
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(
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

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return SettingsScaffold(
      title: '网络与代理',
      intro: '留空则跟随系统代理。Bangumi 和封面 CDN 在国内经常需要代理；保存后立即生效，不用重启。',
      children: [
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(),
          ),
        if (_error != null) SettingsErrorBanner(message: _error!),
        generateSection(
          title: '代理',
          footer:
              '当前：${SystemProxy.isOverridden ? '手动代理 ${SystemProxy.rules}' : '系统代理 ${SystemProxy.detectedRules ?? '未检测到'}'}',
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
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: _busy ? null : _saveProxy,
                    child: const Text('保存并应用'),
                  ),
                  OutlinedButton(
                    onPressed: _busy ? null : _clearProxy,
                    child: const Text('跟随系统'),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        generateSection(
          title: '连接诊断',
          footer: '会依次检查 Bangumi API、B 站 API、封面 CDN 和 GitHub Releases。',
          items: [
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.refresh),
              title: Text(_diagnosing ? '正在诊断…' : '测试当前网络'),
              subtitle: const Text('看看四项服务是否都能正常访问'),
              onPressed: _diagnosing ? null : _runDiagnostics,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Surface(
          color: SurfaceLevel.card.colorOf(scheme),
          shape: AppShape.xl,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const GlyphIcon(AppGlyphs.info, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'B 站通常可以直连；Bangumi 网页、API 和封面在图内网络下大多需要代理。'
                    '如果登录或封面失败，先来这里测一下连接。',
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
