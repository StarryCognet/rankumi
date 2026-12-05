import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/platform.dart';
import '../../../data/app_database.dart';
import '../../../data/cover_cache.dart';
import '../../../state/app_state.dart';
import '../../dialogs.dart';
import '../../export/export_service.dart';
import '../../glyphs.dart';
import 'settings_scaffold.dart';

/// 数据与存储：全量备份、恢复、封面缓存和数据库位置。
class DataSettingsPage extends StatefulWidget {
  const DataSettingsPage({super.key});

  @override
  State<DataSettingsPage> createState() => _DataSettingsPageState();
}

class _DataSettingsPageState extends State<DataSettingsPage> {
  String? _dbPath;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDbPath();
  }

  Future<void> _loadDbPath() async {
    final path = await AppDatabase.databasePath();
    if (mounted) setState(() => _dbPath = path);
  }

  Future<void> _exportBackup() async {
    final app = context.read<AppState>();
    try {
      final json = await app.exportBackup();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(RegExp(r'[:.]'), '-')
          .substring(0, 16);
      final path = await ExportService.saveJson(json, 'rankumi-backup-$stamp');
      if (!mounted) return;
      if (isDesktop) {
        if (path == null) return;
        await showMessage(context, title: '备份已导出', message: path);
      } else {
        await showMessage(context, title: '备份已生成', message: '已打开分享面板，请选择保存位置。');
      }
    } catch (error) {
      if (mounted) setState(() => _error = '导出备份失败：$error');
    }
  }

  Future<void> _importBackup() async {
    try {
      final text = await ExportService.pickJsonText();
      if (text == null || !mounted) return;
      final confirmed = await confirmDialog(
        context,
        title: '从备份恢复？',
        message: '会导入备份里的所有谱，同 id 的谱会另存为副本；主题和用户名也会一并恢复。',
        confirm: '导入',
      );
      if (!confirmed || !mounted) return;
      final app = context.read<AppState>();
      final count = await app.importBackup(text);
      if (!mounted) return;
      await showMessage(context, title: '导入完成', message: '已导入 $count 张谱。');
    } catch (error) {
      if (mounted) setState(() => _error = '导入备份失败：$error');
    }
  }

  Future<void> _clearCoverCache() async {
    try {
      await rankumiCacheManager.emptyCache();
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      if (!mounted) return;
      await showMessage(
        context,
        title: '已清理封面缓存',
        message: '封面缓存已清理，下次查看时重新下载。',
      );
    } catch (error) {
      if (mounted) setState(() => _error = '清理失败：$error');
    }
  }

  Future<void> _pruneLocalPhotos() async {
    final app = context.read<AppState>();
    try {
      final usage = await app.localPhotoUsage();
      if (!mounted) return;
      if (usage.count == 0) {
        await showMessage(context, title: '没有本地照片', message: '还没有上传过本地照片。');
        return;
      }
      final confirmed = await confirmDialog(
        context,
        title: '清理未使用的照片？',
        message:
            '本机共有 ${usage.count} 张本地照片（${_formatBytes(usage.bytes)}）。'
            '只删除没有任何谱（含回收站）引用的照片，已使用的封面不受影响。',
        confirm: '清理',
        destructive: true,
      );
      if (!confirmed || !mounted) return;
      final removed = await app.pruneUnusedLocalPhotos();
      if (!mounted) return;
      await showMessage(
        context,
        title: '清理完成',
        message: removed == 0 ? '没有未使用的照片。' : '已删除 $removed 张未使用的照片。',
      );
    } catch (error) {
      if (mounted) setState(() => _error = '清理照片失败：$error');
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    return SettingsScaffold(
      title: '数据与备份',
      intro: '榜单和本地照片保存在本机。备份包含榜单、主题、用户名和上传的照片，不含登录凭据。',
      children: [
        if (_error != null) SettingsErrorBanner(message: _error!),
        generateSection(
          title: '备份与恢复',
          footer: '当前有 ${app.boards.length} 张谱。恢复时会保留现有数据，同 id 的谱另存为副本。',
          items: [
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.exportArrow),
              title: const Text('导出全部备份'),
              subtitle: const Text('把所有谱保存成一个 JSON 文件'),
              onPressed: _exportBackup,
            ),
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.importArrow),
              title: const Text('从备份恢复'),
              subtitle: const Text('支持全量备份和单张谱的 JSON'),
              onPressed: _importBackup,
            ),
          ],
        ),
        const SizedBox(height: 16),
        generateSection(
          title: '存储与缓存',
          footer: '封面缓存在本机，清理不会影响谱和收藏数据。',
          items: [
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.trash),
              title: const Text('清理封面缓存'),
              subtitle: const Text('释放内存和磁盘里的封面图'),
              onPressed: _clearCoverCache,
            ),
            DecorationListItem(
              leading: const GlyphIcon(AppGlyphs.trash),
              title: const Text('清理未使用的本地照片'),
              subtitle: const Text('删除没有任何谱引用的上传照片'),
              onPressed: _pruneLocalPhotos,
            ),
            if (_dbPath != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '数据文件位置',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 3),
                    SelectableText(
                      _dbPath!,
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
