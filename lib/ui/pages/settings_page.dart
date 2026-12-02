import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/system_proxy.dart';
import '../../state/app_state.dart';
import '../glyphs.dart';
import '../theme.dart';
import 'all_items_page.dart';
import 'settings/about_page.dart';
import 'settings/account_settings_page.dart';
import 'settings/appearance_settings_page.dart';
import 'settings/data_settings_page.dart';
import 'settings/network_settings_page.dart';
import 'stats_page.dart';
import 'trash_page.dart';

/// 从其他页面推入的「我的」页：带返回按钮。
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
          title: const Text('我的'),
        ),
      ),
      body: const SettingsTab(),
    );
  }
}

/// 「我的」Tab：入口页只放摘要和二级页入口，具体设置都在二级页里。
class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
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
                _AccountHeader(app: app),
                const SizedBox(height: 16),
                generateSection(
                  title: '我的内容',
                  items: [
                    _navRow(
                      context,
                      glyph: AppGlyphs.grid,
                      title: '全部番剧',
                      subtitle: '跨谱聚合，看每部番分别在哪些谱里',
                      page: const AllItemsPage(),
                    ),
                    _navRow(
                      context,
                      glyph: AppGlyphs.compare,
                      title: '数据洞察',
                      subtitle: '评分分布、口味分歧、最高分',
                      page: const StatsPage(),
                    ),
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.trash),
                      title: Text('回收站（${app.trashedBoards.length}）'),
                      subtitle: const Text('删除的谱会先放在这里'),
                      onPressed: () =>
                          BaseNavigator.push<void>(context, const TrashPage()),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                generateSection(
                  title: '设置',
                  items: [
                    _navRow(
                      context,
                      glyph: AppGlyphs.star,
                      title: '外观',
                      subtitle:
                          '${_presetOf(app).name} · ${_modeLabel(app.themeMode)}',
                      page: const AppearanceSettingsPage(),
                    ),
                    _navRow(
                      context,
                      glyph: AppGlyphs.explore,
                      title: '网络与代理',
                      subtitle: SystemProxy.isOverridden
                          ? '手动代理 ${SystemProxy.rules}'
                          : '跟随系统代理',
                      page: const NetworkSettingsPage(),
                    ),
                    _navRow(
                      context,
                      glyph: AppGlyphs.exportArrow,
                      title: '数据与备份',
                      subtitle: '${app.boards.length} 张谱 · 备份、缓存与数据文件',
                      page: const DataSettingsPage(),
                    ),
                    _PerformanceRow(app: app),
                  ],
                ),
                const SizedBox(height: 16),
                generateSection(
                  title: '关于',
                  items: [
                    _navRow(
                      context,
                      glyph: AppGlyphs.info,
                      title: '关于番谱',
                      subtitle: '版本 ${app.appVersion} · 开源许可与链接',
                      page: const AboutPage(),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Center(
                  child: Text(
                    '看过的番，终有一谱。',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: context.colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static ThemePreset _presetOf(AppState app) => kThemePresets.firstWhere(
    (preset) =>
        preset.seed.toARGB32() == app.themeSeed &&
        preset.style.name == app.themeStyle,
    orElse: () => kThemePresets.first,
  );

  static String _modeLabel(String mode) => switch (mode) {
    'light' => '浅色',
    'dark' => '深色',
    _ => '跟随系统',
  };

  static Widget _navRow(
    BuildContext context, {
    required Glyph glyph,
    required String title,
    required String subtitle,
    required Widget page,
  }) {
    return DecorationListItem(
      leading: GlyphIcon(glyph),
      title: Text(title),
      subtitle: Text(subtitle),
      onPressed: () => BaseNavigator.push<void>(context, page),
    );
  }
}

/// 账号摘要卡：点整张卡进入账号与登录二级页。
class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final status = app.isLoggedIn
        ? (app.isBiliLoggedIn ? 'Bangumi 与 B 站均已登录' : 'Bangumi 已登录')
        : (app.isBiliLoggedIn ? 'B 站已登录 · 点这里登录 Bangumi' : '未登录也能用 · 点这里登录');
    return PressRegion(
      onTap: () =>
          BaseNavigator.push<void>(context, const AccountSettingsPage()),
      shape: AppShape.xl,
      child: Surface(
        color: SurfaceLevel.card.colorOf(scheme),
        shape: AppShape.xl,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(
                  'assets/branding/rankumi.png',
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                  cacheWidth: 144,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (context, error, stack) => Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    color: scheme.primary,
                    child: Text(
                      '谱',
                      style: TextStyle(
                        fontSize: 22,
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
                      app.displayUser,
                      style: AppTextStyle.headline.of(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GlyphIcon(
                Glyphs.chevronForward,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 性能模式：一个开关就够，不占一个二级页。
class _PerformanceRow extends StatelessWidget {
  const _PerformanceRow({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '性能模式',
                  style: AppTextStyle.subheadline.of(context, emphasized: true),
                ),
                const SizedBox(height: 2),
                Text(
                  '番剧很多或手机较旧时开启',
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Switch(
            value: app.performanceMode,
            onChanged: (value) => app.setPerformanceMode(value),
          ),
        ],
      ),
    );
  }
}
