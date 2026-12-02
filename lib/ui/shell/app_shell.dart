import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../breakpoints.dart';
import '../glyphs.dart';
import '../widgets/update_dialog.dart';
import '../../state/app_state.dart';
import '../pages/global_search_page.dart';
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

  void _openSearch() {
    BaseNavigator.push<void>(context, const GlobalSearchPage());
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final wide = isExpandedWidth(width);
        // 700–919 用图标侧栏，既保留桌面侧栏，又不把底部 Dock 拉满平板的宽度。
        final rail = !wide && width >= kCompactBreakpoint;
        final content = _contentScaffold(
          context,
          showDock: !wide && !rail,
        );
        if (!wide && !rail) return content;
        return Row(
          children: [
            NavigationSidebar(
              destinations: const [
                SidebarDestination(glyph: AppGlyphs.home, label: '我的谱'),
                SidebarDestination(glyph: AppGlyphs.explore, label: '发现'),
                SidebarDestination(glyph: AppGlyphs.settings, label: '我的'),
              ],
              selectedIndex: _index,
              expanded: wide ? _sidebarExpanded : false,
              onSelected: _select,
              onToggle: wide
                  ? () =>
                        setState(() => _sidebarExpanded = !_sidebarExpanded)
                  : null,
            ),
            Expanded(child: content),
          ],
        );
      },
    );
  }

  Widget _contentScaffold(BuildContext context, {required bool showDock}) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _openSearch,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            _openSearch,
      },
      child: Focus(
        autofocus: true,
        child: PrismScaffold(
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
                    NavigationDockDestination(
                      glyph: AppGlyphs.home,
                      label: '我的谱',
                    ),
                    NavigationDockDestination(
                      glyph: AppGlyphs.explore,
                      label: '发现',
                    ),
                    NavigationDockDestination(
                      glyph: AppGlyphs.settings,
                      label: '我的',
                    ),
                  ],
                  selectedIndex: _index,
                  onSelected: _select,
                )
              : null,
          footInset: showDock ? NavigationDock.insetOf(context) : 0,
        ),
      ),
    );
  }

  Widget _buildBar(BuildContext context) {
    final search = IconButton(
      tooltip: '搜索（Ctrl/⌘ + K）',
      icon: const GlyphIcon(Glyphs.search, size: 20),
      onPressed: _openSearch,
    );
    switch (_index) {
      case 0:
        return AppBar(title: const _BrandTitle(), actions: [search]);
      case 1:
        return AppBar(title: const Text('发现'), actions: [search]);
      default:
        return AppBar(title: const Text('我的'), actions: [search]);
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
              'Rankumi',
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
