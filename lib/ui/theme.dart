import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/constants.dart';

/// 品牌色：珊瑚橙 + 暖金，延续原来「番谱」的视觉记忆。
const Color kBrandSeed = Color(0xFFFF7A59);
const Color kBrandAmber = Color(0xFFFFC857);

ThemeData buildPrismTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: kBrandSeed,
      brightness: brightness,
      style: dark ? ColorStyle.vivid : ColorStyle.soft,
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
