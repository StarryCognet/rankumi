import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/constants.dart';

/// 品牌强调色：珊瑚橙用于主要操作，青绿用于来源与完成状态。
const Color kBrandSeed = Color(0xFFFF7A59);
const Color kBrandAmber = Color(0xFFFFC857);

abstract final class RankumiPalette {
  static const ink = Color(0xFF182321);
  static const mutedInk = Color(0xFF5C6A66);
  static const paper = Color(0xFFF5F8F6);
  static const white = Color(0xFFFFFFFF);
  static const line = Color(0xFFDCE4E0);
  static const teal = Color(0xFF11675D);
  static const gold = Color(0xFF8D5A00);
  static const night = Color(0xFF121918);
  static const nightSurface = Color(0xFF19211F);
}

abstract final class RankumiSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const page = 20.0;
}

abstract final class RankumiMotion {
  static const quick = Duration(milliseconds: 140);
  static const standard = Duration(milliseconds: 220);
}

/// 一套「配色 + 风格」的外观预设。
class ThemePreset {
  const ThemePreset({
    required this.id,
    required this.name,
    required this.seed,
    required this.style,
  });

  final String id;
  final String name;
  final Color seed;
  final ColorStyle style;
}

const List<ThemePreset> kThemePresets = [
  ThemePreset(
    id: 'coral',
    name: '珊瑚',
    seed: Color(0xFFFF7A59),
    style: ColorStyle.vivid,
  ),
  ThemePreset(
    id: 'ocean',
    name: '海盐',
    seed: Color(0xFF3A86FF),
    style: ColorStyle.soft,
  ),
  ThemePreset(
    id: 'matcha',
    name: '抹茶',
    seed: Color(0xFF34C77B),
    style: ColorStyle.tinted,
  ),
  ThemePreset(
    id: 'grape',
    name: '葡萄',
    seed: Color(0xFF8B5CF6),
    style: ColorStyle.vivid,
  ),
  ThemePreset(
    id: 'sakura',
    name: '樱花',
    seed: Color(0xFFFF6FA5),
    style: ColorStyle.soft,
  ),
  ThemePreset(
    id: 'graphite',
    name: '石墨',
    seed: Color(0xFF8E8E93),
    style: ColorStyle.monochrome,
  ),
];

ThemePreset presetById(String id) => kThemePresets.firstWhere(
  (preset) => preset.id == id,
  orElse: () => kThemePresets.first,
);

ColorStyle colorStyleOf(String name) => ColorStyle.values.firstWhere(
  (style) => style.name == name,
  orElse: () => ColorStyle.vivid,
);

ThemeData buildPrismTheme(
  Brightness brightness, {
  String style = 'vivid',
  int seed = 0xFFFF7A59,
}) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: Color(seed),
        brightness: brightness,
        style: colorStyleOf(style),
      ).copyWith(
        surface: dark ? RankumiPalette.night : RankumiPalette.paper,
        onSurface: dark ? const Color(0xFFE7EEEA) : RankumiPalette.ink,
        surfaceDim: dark ? const Color(0xFF101514) : const Color(0xFFECF1EE),
        surfaceBright: dark ? const Color(0xFF35413D) : RankumiPalette.white,
        surfaceContainerLowest: dark
            ? const Color(0xFF0F1514)
            : RankumiPalette.white,
        surfaceContainerLow: dark
            ? const Color(0xFF171E1C)
            : const Color(0xFFEEF3F0),
        surfaceContainer: dark
            ? RankumiPalette.nightSurface
            : const Color(0xFFE9EFEC),
        surfaceContainerHigh: dark
            ? const Color(0xFF26312E)
            : const Color(0xFFE1E9E5),
        surfaceContainerHighest: dark
            ? const Color(0xFF303C38)
            : const Color(0xFFD9E3DE),
        onSurfaceVariant: dark
            ? const Color(0xFFB1BDB7)
            : RankumiPalette.mutedInk,
        outline: dark ? const Color(0xFF87958F) : const Color(0xFF72817B),
        outlineVariant: dark ? const Color(0xFF3B4743) : RankumiPalette.line,
        secondary: dark ? const Color(0xFF78D2C0) : RankumiPalette.teal,
        onSecondary: dark ? RankumiPalette.ink : RankumiPalette.white,
        tertiary: dark ? const Color(0xFFFFC96E) : RankumiPalette.gold,
        onTertiary: dark ? RankumiPalette.ink : RankumiPalette.white,
      );
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    fontFamilyFallback: kCjkFallback,
  );
}

/// prism_ui 组件自带文案的中文实现。
class RankumiLocalizations implements UiLocalizations {
  const RankumiLocalizations();

  @override
  String get back => '返回';

  @override
  String get cancel => '取消';

  @override
  String get clearSearch => '清空搜索';

  @override
  String get close => '关闭';

  @override
  String get copy => '复制';

  @override
  String get cut => '剪切';

  @override
  String get dialog => '对话框';

  @override
  String get hidePassword => '隐藏密码';

  @override
  String get more => '更多';

  @override
  String get noSearchResults => '没有匹配结果';

  @override
  String get paste => '粘贴';

  @override
  String get reset => '重置';

  @override
  String get select => '选择';

  @override
  String get search => '搜索';

  @override
  String get selectAll => '全选';

  @override
  String get showLess => '收起';

  @override
  String get showMore => '展开';

  @override
  String get showPassword => '显示密码';

  @override
  String get sort => '排序';

  @override
  String get submit => '确定';

  static const LocalizationsDelegate<UiLocalizations> delegate =
      _RankumiLocalizationsDelegate();
}

class _RankumiLocalizationsDelegate
    extends LocalizationsDelegate<UiLocalizations> {
  const _RankumiLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<UiLocalizations> load(Locale locale) =>
      SynchronousFuture(const RankumiLocalizations());

  @override
  bool shouldReload(_RankumiLocalizationsDelegate old) => false;
}
