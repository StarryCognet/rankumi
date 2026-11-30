import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../glyphs.dart';
import '../pages/home_page.dart';
import '../pages/settings_page.dart';
import '../pages/explore_tab.dart';

/// 应用外壳：底部悬浮 Dock + 三个主 Tab。
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  void _openSettings() => setState(() => _index = 2);

  @override
  Widget build(BuildContext context) {
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: _buildBar(context),
      ),
      body: IndexedStack(
        index: _index,
        children: [
          HomeTab(onOpenSettings: _openSettings),
          ExploreTab(onOpenSettings: _openSettings),
          const SettingsTab(),
        ],
      ),
      foot: NavigationDock(
        destinations: const [
          NavigationDockDestination(glyph: AppGlyphs.home, label: '我的谱'),
          NavigationDockDestination(glyph: AppGlyphs.grid, label: '探索'),
          NavigationDockDestination(glyph: AppGlyphs.settings, label: '设置'),
        ],
        selectedIndex: _index,
        onSelected: (index) => setState(() => _index = index),
      ),
      footInset: NavigationDock.insetOf(context),
    );
  }

  Widget _buildBar(BuildContext context) {
    switch (_index) {
      case 0:
        return AppBar(
          title: const _BrandTitle(),
          actions: [
            IconButton(
              tooltip: '新建谱',
              icon: const GlyphIcon(AppGlyphs.add),
              onPressed: () => HomeActions.create(context),
            ),
          ],
        );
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
