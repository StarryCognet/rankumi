import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/constants.dart';

/// 品牌色：珊瑚橙 + 暖金，延续原来「番谱」的视觉记忆。
const Color kBrandSeed = Color(0xFFFF7A59);
const Color kBrandAmber = Color(0xFFFFC857);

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
  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Color(seed),
      brightness: brightness,
      style: colorStyleOf(style),
    ),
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
