import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models/anime_ref.dart';
import '../data/models/board.dart';
import '../data/models/tier.dart';
import 'app_state.dart';

enum BoardSaveStatus { idle, saving, saved, failed }

/// 单张榜单的编辑控制器：撤销/重做、四种模式、自动保存、对决进度。
class BoardController extends ChangeNotifier {
  BoardController({required this.board, required this.app});

  Board board;
  final AppState app;

  final List<Board> _undoStack = [];
  final List<Board> _redoStack = [];
  Timer? _saveTimer;
  bool _disposed = false;
  bool _dirty = false;
  int _saveRevision = 0;
  BoardSaveStatus _saveStatus = BoardSaveStatus.idle;
  String? _saveError;
  DateTime? _lastSavedAt;

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  int get itemCount => board.items.length;

  /// 自动保存状态，编辑器据此显示「保存中 / 已保存 / 失败重试」。
  BoardSaveStatus get saveStatus => _saveStatus;
  String? get saveError => _saveError;
  DateTime? get lastSavedAt => _lastSavedAt;
  bool get hasUnsavedChanges => _dirty;

  // ---------------------------------------------------------------- 基础

  void _pushUndo() {
    _undoStack.add(board.copy());
    // 大谱每一步都保存整张 Board 的轻量副本；把栈深减半，避免低端机内存吃紧。
    final limit = board.items.length > 300 ? 30 : 60;
    if (_undoStack.length > limit) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _changed({bool save = true}) {
    board.updatedAt = DateTime.now().millisecondsSinceEpoch;
    if (save) {
      _dirty = true;
      _saveRevision++;
      _saveStatus = BoardSaveStatus.saving;
      _saveError = null;
    }
    notifyListeners();
    if (save) _scheduleSave();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    final revision = _saveRevision;
    // 低端机把自动保存间隔拉长，减少 JSON 编码 + SQLite 写入的抖动。
    final delay = app.performanceMode
        ? const Duration(milliseconds: 1200)
        : const Duration(milliseconds: 500);
    _saveTimer = Timer(delay, () async {
      if (_disposed) return;
      try {
        await app.saveBoard(board, notify: false);
        if (_disposed) return;
        if (revision == _saveRevision) {
          _dirty = false;
          _saveStatus = BoardSaveStatus.saved;
          _lastSavedAt = DateTime.now();
          _saveError = null;
        }
      } catch (error) {
        if (_disposed) return;
        _saveStatus = BoardSaveStatus.failed;
        _saveError = '$error';
        debugPrint('保存榜单失败: $error');
      }
      if (!_disposed) notifyListeners();
    });
  }

  Future<void> flush() async {
    _saveTimer?.cancel();
    // 只是打开看一眼就返回：不要保存，否则会把 updatedAt 顶到最前面。
    // 但自动保存已经落库、只是没通知首页，这里补一次列表刷新。
    if (!_dirty && _saveStatus != BoardSaveStatus.failed) {
      app.notifyBoardListChanged();
      return;
    }
    final revision = _saveRevision;
    _saveStatus = BoardSaveStatus.saving;
    notifyListeners();
    try {
      await app.saveBoard(board);
      if (_disposed) return;
      if (revision == _saveRevision) {
        _dirty = false;
        _saveStatus = BoardSaveStatus.saved;
        _lastSavedAt = DateTime.now();
        _saveError = null;
      }
    } catch (error) {
      if (_disposed) return;
      _saveStatus = BoardSaveStatus.failed;
      _saveError = '$error';
      debugPrint('保存榜单失败: $error');
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    final previous = _undoStack.removeLast();
    _redoStack.add(board.copy());
    board = previous;
    _changed();
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    final next = _redoStack.removeLast();
    _undoStack.add(board.copy());
    board = next;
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
    // null = 用户明确取消评分，存 0 而不是 null：
    // 否则重新加载时会被 BoardItem.fromJson 迁移回 Bangumi 收藏评分。
    final next = rate ?? 0;
    if (item.effectiveRate == next) return;
    _pushUndo();
    item.myRate = next;
    _changed();
  }

  /// 批量评分：一次撤销、一次通知，避免几百个条目把撤销栈塞满。
  int setRateMany(Iterable<String> keys, int? rate) {
    final next = rate ?? 0;
    final targets = <BoardItem>[];
    for (final key in keys) {
      final item = board.itemByKey(key);
      if (item != null && item.effectiveRate != next) targets.add(item);
    }
    if (targets.isEmpty) return 0;
    _pushUndo();
    for (final item in targets) {
      item.myRate = next;
    }
    _changed();
    return targets.length;
  }

  /// 用 Bangumi 收藏评分填充还没有个人评分的条目。
  int fillRatesFromCollection() {
    final targets = board.items
        .where(
          (item) =>
              item.effectiveRate == 0 &&
              item.ref.collectionRate != null &&
              item.ref.collectionRate! > 0,
        )
        .toList();
    if (targets.isEmpty) return 0;
    _pushUndo();
    for (final item in targets) {
      item.myRate = item.ref.collectionRate;
    }
    _changed();
    return targets.length;
  }

  void setNote(String key, String? note) {
    final item = board.itemByKey(key);
    if (item == null) return;
    final trimmed = note?.trim();
    final next = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    if (item.note == next) return;
    _pushUndo();
    item.note = next;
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
    item.myRate = rate ?? 0;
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

  /// 批量移档：保持所选条目之间的相对顺序，统一追加到目标档位末尾。
  int moveItemsToTier(Iterable<String> keys, String? tierId) {
    final targets = <BoardItem>[];
    for (final key in keys) {
      final item = board.itemByKey(key);
      if (item != null && item.tierId != tierId) targets.add(item);
    }
    if (targets.isEmpty) return 0;
    _pushUndo();
    final targetSet = targets.toSet();
    board.items.removeWhere(targetSet.contains);
    for (final item in targets) {
      item.tierId = tierId;
    }
    final group = board.items.where((item) => item.tierId == tierId).toList();
    final insertAt = group.isEmpty
        ? board.items.length
        : board.items.indexOf(group.last) + 1;
    board.items.insertAll(insertAt, targets);
    _changed();
    return targets.length;
  }

  /// 批量移除：一次撤销，且同步清理对决队列。
  int removeItems(Iterable<String> keys) {
    final keySet = keys.toSet();
    final targets = board.items
        .where((item) => keySet.contains(item.ref.key))
        .toList();
    if (targets.isEmpty) return 0;
    _pushUndo();
    board.items.removeWhere((item) => keySet.contains(item.ref.key));
    board.duel.pending.removeWhere(keySet.contains);
    board.duel.sorted.removeWhere(keySet.contains);
    final current = board.duel.currentKey;
    if (current != null && keySet.contains(current)) {
      board.duel.currentKey = null;
      _advanceDuel();
    }
    _changed();
    return targets.length;
  }

  /// 把未分级条目按评分均分到现有档位，档位内按评分从高到低。
  /// 没有评分的条目留在「未分级」，不会被强行塞进档位。
  int autoAssignTiersByScore() {
    if (board.tiers.isEmpty) return 0;
    final scored = <(BoardItem, double)>[];
    for (final item in board.items) {
      final score = _scoreOf(item);
      if (score != null) scored.add((item, score));
    }
    if (scored.isEmpty) return 0;
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    final targets = <String, String?>{};
    for (var i = 0; i < scored.length; i++) {
      final tierIndex = (i * board.tiers.length) ~/ scored.length;
      targets[scored[i].$1.ref.key] =
          board.tiers[tierIndex.clamp(0, board.tiers.length - 1)].id;
    }
    for (final item in board.items) {
      if (_scoreOf(item) == null) targets[item.ref.key] = null;
    }
    final changed = board.items
        .where((item) => targets[item.ref.key] != item.tierId)
        .length;
    if (changed == 0) return 0;
    _pushUndo();
    for (final item in board.items) {
      item.tierId = targets[item.ref.key];
    }
    _reorderByTiersAndScore();
    _changed();
    return changed;
  }

  /// 数字/对决模式：按评分从高到低重排，未评分的按原顺序排在后面。
  int autoRankByScore() {
    final before = board.items.map((item) => item.ref.key).toList();
    final indexed = board.items.indexed.toList();
    indexed.sort((a, b) {
      final sa = _scoreOf(a.$2);
      final sb = _scoreOf(b.$2);
      if (sa == null && sb == null) return a.$1.compareTo(b.$1);
      if (sa == null) return 1;
      if (sb == null) return -1;
      final byScore = sb.compareTo(sa);
      return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
    });
    final next = indexed.map((entry) => entry.$2).toList();
    final nextKeys = next.map((item) => item.ref.key).toList();
    if (_sameOrder(before, nextKeys)) return 0;
    _pushUndo();
    board.items
      ..clear()
      ..addAll(next);
    _changed();
    return next.length;
  }

  double? _scoreOf(BoardItem item) {
    if (item.ref.bangumiScore != null) return item.ref.bangumiScore;
    if (item.ref.bilibiliScore != null) return item.ref.bilibiliScore;
    if (item.effectiveRate > 0) return item.effectiveRate.toDouble();
    return null;
  }

  void _reorderByTiersAndScore() {
    final tierOrder = {for (var i = 0; i < board.tiers.length; i++) board.tiers[i].id: i};
    final indexed = board.items.indexed.toList();
    indexed.sort((a, b) {
      final ta = a.$2.tierId == null ? board.tiers.length : tierOrder[a.$2.tierId]!;
      final tb = b.$2.tierId == null ? board.tiers.length : tierOrder[b.$2.tierId]!;
      if (ta != tb) return ta.compareTo(tb);
      final sa = _scoreOf(a.$2);
      final sb = _scoreOf(b.$2);
      if (sa == null && sb == null) return a.$1.compareTo(b.$1);
      if (sa == null) return 1;
      if (sb == null) return -1;
      final byScore = sb.compareTo(sa);
      return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
    });
    board.items
      ..clear()
      ..addAll(indexed.map((entry) => entry.$2));
  }

  static bool _sameOrder(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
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

  /// 套用档位预设。按「原档位序号」映射到新档位，尽量保留用户已有的分档。
  void applyTierPreset(List<Tier> preset) {
    if (preset.isEmpty) return;
    final oldIndex = <String, int>{
      for (var i = 0; i < board.tiers.length; i++) board.tiers[i].id: i,
    };
    final assignments = <String, int?>{};
    for (final item in board.items) {
      assignments[item.ref.key] =
          item.tierId == null ? null : oldIndex[item.tierId];
    }
    _pushUndo();
    board.tiers
      ..clear()
      ..addAll(
        preset.map(
          (tier) => Tier(name: tier.name, colorValue: tier.colorValue),
        ),
      );
    for (final item in board.items) {
      final index = assignments[item.ref.key];
      item.tierId = index == null
          ? null
          : board.tiers[index.clamp(0, board.tiers.length - 1)].id;
    }
    _changed();
  }

  /// 把所有条目退回「未分级」，档位本身保留。
  int clearTierAssignments() {
    final targets = board.items.where((item) => item.tierId != null).toList();
    if (targets.isEmpty) return 0;
    _pushUndo();
    for (final item in targets) {
      item.tierId = null;
    }
    _changed();
    return targets.length;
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
