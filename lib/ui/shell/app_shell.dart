import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../breakpoints.dart';
import '../glyphs.dart';
import '../widgets/update_dialog.dart';
import '../../state/app_state.dart';
import '../pages/home_page.dart';
import '../pages/settings_page.dart';
import '../pages/explore_tab.dart';

/// 应用外壳：宽屏用左侧栏，窄屏用底部悬浮 Dock。
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  bool _sidebarExpanded = true;

  /// 只构建用户真正打开过的 tab：避免一启动就请求 B 站热门。
  final Set<int> _visited = {0};

  void _select(int index) {
    setState(() {
      _index = index;
      _visited.add(index);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Timer(const Duration(seconds: 2), _autoCheckUpdate);
    });
  }

  Future<void> _autoCheckUpdate() async {
    if (!mounted) return;
    final state = context.read<AppState>();
    try {
      final info = await state.checkForUpdate();
      if (!mounted || info == null || !info.hasUpdate) return;
      if (state.isUpdateDismissed(info.latest)) return;
      // 正在编辑/选番或不在首页时不要用模态框打断；更新信息留在设置页。
      if (_index != 0 || Navigator.of(context).canPop()) return;
      await showUpdateDialog(context, state: state, info: info);
    } catch (_) {
      // 启动时静默失败；设置页可手动重试。
    }
  }

  void _openSettings() => _select(2);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = isExpandedWidth(constraints.maxWidth);
        final content = _contentScaffold(context, showDock: !wide);
        if (!wide) return content;
        return Row(
          children: [
            NavigationSidebar(
              destinations: const [
                SidebarDestination(glyph: AppGlyphs.home, label: '我的谱'),
                SidebarDestination(glyph: AppGlyphs.explore, label: '探索'),
                SidebarDestination(glyph: AppGlyphs.settings, label: '设置'),
              ],
              selectedIndex: _index,
              expanded: _sidebarExpanded,
              onSelected: _select,
              onToggle: () =>
                  setState(() => _sidebarExpanded = !_sidebarExpanded),
            ),
            Expanded(child: content),
          ],
        );
      },
    );
  }

  Widget _contentScaffold(BuildContext context, {required bool showDock}) {
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: _buildBar(context),
      ),
      body: IndexedStack(
        index: _index,
        children: [
          HomeTab(onOpenSettings: _openSettings),
          if (_visited.contains(1))
            ExploreTab(onOpenSettings: _openSettings)
          else
            const SizedBox.shrink(),
          if (_visited.contains(2))
            const SettingsTab()
          else
            const SizedBox.shrink(),
        ],
      ),
      foot: showDock
          ? NavigationDock(
              destinations: const [
                NavigationDockDestination(glyph: AppGlyphs.home, label: '我的谱'),
                NavigationDockDestination(
                  glyph: AppGlyphs.explore,
                  label: '探索',
                ),
                NavigationDockDestination(
                  glyph: AppGlyphs.settings,
                  label: '设置',
                ),
              ],
              selectedIndex: _index,
              onSelected: _select,
            )
          : null,
      footInset: showDock ? NavigationDock.insetOf(context) : 0,
    );
  }

  Widget _buildBar(BuildContext context) {
    switch (_index) {
      case 0:
        // 首页的「新建谱」放在 Hero 里，标题栏不再放第二个重复入口。
        return const AppBar(title: _BrandTitle());
      case 1:
        return const AppBar(title: Text('探索'));
      default:
        return const AppBar(title: Text('设置'));
    }
  }
}

class _BrandTitle extends StatelessWidget {
  const _BrandTitle();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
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
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: scheme.onPrimary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('番谱', style: AppTextStyle.headline.of(context)),
            Text(
              'Rankumi · 看过的番，终有一谱',
              style: AppTextStyle.caption2
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ],
    );
  }
}
