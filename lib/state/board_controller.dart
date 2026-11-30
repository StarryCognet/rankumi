import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/models/anime_ref.dart';
import '../data/models/board.dart';
import '../data/models/tier.dart';
import 'app_state.dart';

/// 单张榜单的编辑控制器：撤销/重做、四种模式、自动保存、对决进度。
class BoardController extends ChangeNotifier {
  BoardController({required this.board, required this.app});

  Board board;
  final AppState app;

  final List<String> _undoStack = [];
  final List<String> _redoStack = [];
  Timer? _saveTimer;
  bool _disposed = false;

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  int get itemCount => board.items.length;

  // ---------------------------------------------------------------- 基础

  void _pushUndo() {
    _undoStack.add(jsonEncode(board.toJson()));
    if (_undoStack.length > 60) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _changed({bool save = true}) {
    board.updatedAt = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    if (save) _scheduleSave();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), () async {
      if (_disposed) return;
      try {
        await app.saveBoard(board);
      } catch (error) {
        debugPrint('保存榜单失败: $error');
      }
    });
  }

  Future<void> flush() async {
    _saveTimer?.cancel();
    await app.saveBoard(board);
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    final current = jsonEncode(board.toJson());
    final previous = _undoStack.removeLast();
    _redoStack.add(current);
    board = Board.fromJson(jsonDecode(previous) as Map<String, dynamic>);
    _changed();
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    final current = jsonEncode(board.toJson());
    final next = _redoStack.removeLast();
    _undoStack.add(current);
    board = Board.fromJson(jsonDecode(next) as Map<String, dynamic>);
    _changed();
  }

  // ---------------------------------------------------------------- 元信息

  void updateTitle(String title) {
    if (title == board.title) return;
    _pushUndo();
    board.title = title;
    _changed();
  }

  void updateSubtitle(String subtitle) {
    if (subtitle == board.subtitle) return;
    _pushUndo();
    board.subtitle = subtitle;
    _changed();
  }

  void setMode(BoardMode mode) {
    if (mode == board.mode) return;
    _pushUndo();
    board.mode = mode;
    _changed();
  }

  /// 导出页里连续调样式时用 `record: false`，避免撤销栈被选项切换塞满。
  void updateStyle(BoardStyle style, {bool record = true}) {
    if (record) _pushUndo();
    board.style = style;
    _changed();
  }

  // ---------------------------------------------------------------- 条目

  int addRefs(Iterable<AnimeRef> refs) {
    final existing = <String>{
      for (final item in board.items) ...item.ref.dedupeKeys,
    };
    final toAdd = <BoardItem>[];
    for (final ref in refs) {
      final keys = ref.dedupeKeys;
      if (keys.any(existing.contains)) continue;
      existing.addAll(keys);
      toAdd.add(BoardItem(ref: ref, myRate: ref.collectionRate, tierId: null));
    }
    if (toAdd.isEmpty) return 0;
    _pushUndo();
    board.items.addAll(toAdd);
    _changed();
    return toAdd.length;
  }

  void removeItem(String key) {
    final index = board.items.indexWhere((i) => i.ref.key == key);
    if (index < 0) return;
    _pushUndo();
    board.items.removeAt(index);
    board.duel.pending.remove(key);
    board.duel.sorted.remove(key);
    _changed();
  }

  void setRate(String key, int? rate) {
    final item = board.itemByKey(key);
    if (item == null) return;
    _pushUndo();
    item.myRate = rate;
    _changed();
  }

  /// 把条目移动到某个档位（null = 未分级）的第 index 个位置。
  void moveItem(String key, String? tierId, int index) {
    final item = board.itemByKey(key);
    if (item == null) return;
    _pushUndo();
    board.items.remove(item);
    item.tierId = tierId;
    final group = board.items.where((i) => i.tierId == tierId).toList();
    final safeIndex = index.clamp(0, group.length);
    final before = safeIndex == 0 ? null : group[safeIndex - 1];
    final insertIndex = before == null
        ? _firstIndexOfGroup(tierId)
        : board.items.indexOf(before) + 1;
    board.items.insert(insertIndex.clamp(0, board.items.length), item);
    _changed();
  }

  int _firstIndexOfGroup(String? tierId) {
    final index = board.items.indexWhere((i) => i.tierId == tierId);
    return index < 0 ? board.items.length : index;
  }

  /// 数字模式：单列重排。`newIndex` 是 Flutter 旧版 onReorder 的语义
  /// （未扣除被移除项），供测试和旧调用点使用。
  void reorderRank(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= board.items.length) return;
    _pushUndo();
    if (newIndex > oldIndex) newIndex -= 1;
    final item = board.items.removeAt(oldIndex);
    board.items.insert(newIndex.clamp(0, board.items.length), item);
    _changed();
  }

  /// 新版 ReorderableListView.onReorderItem 的语义：已经扣除了被移除项。
  void reorderRankItem(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= board.items.length) return;
    _pushUndo();
    final item = board.items.removeAt(oldIndex);
    board.items.insert(newIndex.clamp(0, board.items.length), item);
    _changed();
  }

  /// 评分模式：把条目移到某个分数的第 index 个位置，**不改动 tierId**。
  /// 分组按 effectiveRate 从 10 到 1、未评分殿后。
  void moveItemToRate(String key, int? rate, int index) {
    final item = board.itemByKey(key);
    if (item == null) return;
    _pushUndo();
    board.items.remove(item);
    item.myRate = rate;
    final value = item.effectiveRate;
    final group = board.items.where((i) => i.effectiveRate == value).toList();
    final safeIndex = index.clamp(0, group.length);
    final before = safeIndex == 0 ? null : group[safeIndex - 1];
    final int insertIndex;
    if (before != null) {
      insertIndex = board.items.indexOf(before) + 1;
    } else if (group.isNotEmpty) {
      insertIndex = board.items.indexOf(group.first);
    } else {
      insertIndex = _firstIndexBelowRate(value);
    }
    board.items.insert(insertIndex.clamp(0, board.items.length), item);
    _changed();
  }

  /// 分数是降序分组，找到第一个低于该分数（或未评分）的条目。
  int _firstIndexBelowRate(int rate) {
    final index = board.items.indexWhere((i) => i.effectiveRate < rate);
    return index < 0 ? board.items.length : index;
  }

  void moveItemBy(String key, int delta) {
    final index = board.items.indexWhere((i) => i.ref.key == key);
    if (index < 0) return;
    final target = (index + delta).clamp(0, board.items.length - 1);
    if (target == index) return;
    _pushUndo();
    final item = board.items.removeAt(index);
    board.items.insert(target, item);
    _changed();
  }

  // ---------------------------------------------------------------- 档位

  void addTier({String? name, int? colorValue}) {
    _pushUndo();
    board.tiers.add(
      Tier(name: name ?? '新档位', colorValue: colorValue ?? 0xFF868E96),
    );
    _changed();
  }

  void renameTier(String id, String name) {
    final tier = board.tierById(id);
    if (tier == null || tier.name == name) return;
    _pushUndo();
    tier.name = name;
    _changed();
  }

  void setTierColor(String id, int colorValue) {
    final tier = board.tierById(id);
    if (tier == null) return;
    _pushUndo();
    tier.colorValue = colorValue;
    _changed();
  }

  void deleteTier(String id) {
    final index = board.tiers.indexWhere((t) => t.id == id);
    if (index < 0) return;
    if (board.tiers.length <= 1) return;
    _pushUndo();
    board.tiers.removeAt(index);
    for (final item in board.items) {
      if (item.tierId == id) item.tierId = null;
    }
    _changed();
  }

  void moveTier(String id, int delta) {
    final index = board.tiers.indexWhere((t) => t.id == id);
    if (index < 0) return;
    final target = (index + delta).clamp(0, board.tiers.length - 1);
    if (target == index) return;
    _pushUndo();
    final tier = board.tiers.removeAt(index);
    board.tiers.insert(target, tier);
    _changed();
  }

  // ---------------------------------------------------------------- 对决

  void startDuel({bool shuffle = true}) {
    if (board.items.length < 2) return;
    _pushUndo();
    final keys = board.items.map((i) => i.ref.key).toList();
    if (shuffle) keys.shuffle();
    board.duel = DuelState(
      active: true,
      sorted: [],
      pending: keys,
      currentKey: null,
      lo: 0,
      hi: 0,
      comparisons: 0,
      finished: false,
    );
    _advanceDuel();
    _changed();
  }

  void restartDuel() {
    if (board.items.length < 2) return;
    _pushUndo();
    final keys = board.items.map((i) => i.ref.key).toList()..shuffle();
    board.duel = DuelState(
      active: true,
      sorted: [],
      pending: keys,
      currentKey: null,
      lo: 0,
      hi: 0,
      comparisons: 0,
      finished: false,
    );
    _advanceDuel();
    _changed();
  }

  void _advanceDuel() {
    final duel = board.duel;
    if (!duel.active) return;
    while (true) {
      if (duel.currentKey == null) {
        if (duel.pending.isEmpty) {
          duel.finished = true;
          duel.active = false;
          _applyDuelOrder();
          return;
        }
        duel.currentKey = duel.pending.removeAt(0);
        if (duel.sorted.isEmpty) {
          duel.sorted.add(duel.currentKey!);
          duel.currentKey = null;
          continue;
        }
        duel.lo = 0;
        duel.hi = duel.sorted.length;
        return;
      }
      return;
    }
  }

  void chooseDuel(bool currentWins) {
    final duel = board.duel;
    if (duel.pair == null || duel.currentKey == null) return;
    _pushUndo();
    final mid = (duel.lo + duel.hi) ~/ 2;
    if (currentWins) {
      duel.hi = mid;
    } else {
      duel.lo = mid + 1;
    }
    duel.comparisons++;
    if (duel.lo >= duel.hi) {
      duel.sorted.insert(
        duel.lo.clamp(0, duel.sorted.length),
        duel.currentKey!,
      );
      duel.currentKey = null;
    }
    _advanceDuel();
    _changed();
  }

  void skipDuel() {
    final duel = board.duel;
    if (duel.currentKey == null) return;
    _pushUndo();
    duel.currentKey = null;
    _advanceDuel();
    _changed();
  }

  void _applyDuelOrder() {
    final order = board.duel.sorted;
    if (order.isEmpty) return;
    final byKey = {for (final item in board.items) item.ref.key: item};
    final reordered = <BoardItem>[];
    for (final key in order) {
      final item = byKey.remove(key);
      if (item != null) reordered.add(item);
    }
    reordered.addAll(byKey.values);
    board.items
      ..clear()
      ..addAll(reordered);
  }

  BoardItem? get duelItemA {
    final pair = board.duel.pair;
    if (pair == null) return null;
    return board.itemByKey(pair[0]);
  }

  BoardItem? get duelItemB {
    final pair = board.duel.pair;
    if (pair == null) return null;
    return board.itemByKey(pair[1]);
  }

  int get duelDone => board.duel.sorted.length;

  @override
  void dispose() {
    _disposed = true;
    _saveTimer?.cancel();
    super.dispose();
  }
}
