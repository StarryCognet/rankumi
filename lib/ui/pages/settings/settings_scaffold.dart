import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

/// 设置二级页的统一外壳：返回按钮、标题、限宽内容。
///
/// 以后新增设置项时，直接往 [children] 里加 `generateSection(...)` 即可，
/// 不用再关心页面布局和返回导航。
class SettingsScaffold extends StatelessWidget {
  const SettingsScaffold({
    super.key,
    required this.title,
    required this.children,
    this.intro,
  });

  final String title;
  final String? intro;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: AppBar(
          leading: IconButton(
            icon: const GlyphIcon(Glyphs.chevronBack),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Text(title),
        ),
      ),
      body: ListView(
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
                  if (intro != null) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
                      child: Text(
                        intro!,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.45,
                            ),
                      ),
                    ),
                  ],
                  ...children,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 设置页里的错误提示条。
class SettingsErrorBanner extends StatelessWidget {
  const SettingsErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Surface(
        color: scheme.error.withValues(alpha: 0.10),
        shape: AppShape.sm,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Text(
            message,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: scheme.error),
          ),
        ),
      ),
    );
  }
}
