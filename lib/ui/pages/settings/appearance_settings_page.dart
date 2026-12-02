import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../../state/app_state.dart';
import '../../glyphs.dart';
import '../../theme.dart';
import 'settings_scaffold.dart';

/// 外观：浅色/深色/跟随系统，以及配色与风格预设。
class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    return SettingsScaffold(
      title: '外观',
      intro: '选择显示模式，再挑一套配色。每套主题自带配色和风格，切换后立即应用到所有页面。',
      children: [
        generateSection(
          title: '显示模式',
          items: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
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
          ],
        ),
        const SizedBox(height: 16),
        generateSection(
          title: '主题配色',
          footer: '当前：${_currentPreset(app).name}。深色模式会自动使用对应的深色版本。',
          items: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Wrap(
                spacing: 18,
                runSpacing: 14,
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
          ],
        ),
        const SizedBox(height: 16),
        Surface(
          color: SurfaceLevel.card.colorOf(scheme),
          shape: AppShape.xl,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const GlyphIcon(AppGlyphs.star, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '主题会跟着账号一起备份，换设备恢复后不用重新挑。',
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static ThemePreset _currentPreset(AppState app) => kThemePresets.firstWhere(
    (preset) =>
        preset.seed.toARGB32() == app.themeSeed &&
        preset.style.name == app.themeStyle,
    orElse: () => kThemePresets.first,
  );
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
              width: 42,
              height: 42,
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
            const SizedBox(height: 5),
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
