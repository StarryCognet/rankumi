import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models/board.dart';
import '../../state/app_state.dart';
import '../dialogs.dart';
import '../glyphs.dart';

/// 回收站：删除的谱先放这里，避免误删后无法恢复。
class TrashPage extends StatelessWidget {
  const TrashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    final items = app.trashedBoards;
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: AppBar(
          leading: IconButton(
            icon: const GlyphIcon(Glyphs.chevronBack),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('回收站'),
          actions: [
            if (items.isNotEmpty)
              TextButton(
                onPressed: () => _emptyTrash(context, app),
                child: Text(
                  '清空',
                  style: TextStyle(color: scheme.error),
                ),
              ),
          ],
        ),
      ),
      body: items.isEmpty
          ? NullStatus(
              label: '回收站是空的',
              description: '删除的谱会先放在这里，可以恢复或彻底清空。',
              illustration: Illustration.search,
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                context.contentTopPadding + 8,
                16,
                context.bottomInset + 24,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '共 ${items.length} 张谱。恢复后会回到「我的谱」列表。',
                          style: AppTextStyle.caption1.of(context).copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        generateSection(
                          items: [
                            for (final board in items)
                              DecorationListItem(
                                leading: const GlyphIcon(AppGlyphs.trash),
                                title: Text(
                                  board.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${board.mode.label} · ${board.items.length} 部',
                                ),
                                trailing: PopupAnchor(
                                  targetBuilder: (open) => IconButton(
                                    icon: const GlyphIcon(
                                      Glyphs.more,
                                      size: 20,
                                    ),
                                    onPressed: open,
                                  ),
                                  popupBuilder: (_) => PopupMenu(
                                    items: [
                                      PopupMenuItem(
                                        label: '恢复',
                                        glyph: AppGlyphs.refresh,
                                        onPressed: () =>
                                            app.restoreBoard(board.id),
                                      ),
                                      PopupMenuItem(
                                        label: '彻底删除',
                                        glyph: AppGlyphs.trash,
                                        danger: true,
                                        onPressed: () =>
                                            _purge(context, app, board.id),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _purge(
    BuildContext context,
    AppState app,
    String id,
  ) async {
    final confirmed = await confirmDialog(
      context,
      title: '彻底删除这张谱？',
      message: '删除后无法恢复。',
      confirm: '彻底删除',
      destructive: true,
    );
    if (confirmed) await app.purgeTrashedBoard(id);
  }

  Future<void> _emptyTrash(BuildContext context, AppState app) async {
    final confirmed = await confirmDialog(
      context,
      title: '清空回收站？',
      message: '里面的 ${app.trashedBoards.length} 张谱会被彻底删除，无法恢复。',
      confirm: '清空',
      destructive: true,
    );
    if (confirmed) await app.emptyTrash();
  }
}
