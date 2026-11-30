import '../app_database.dart';
import '../models/board.dart';

class BoardRepository {
  BoardRepository(this._db);

  final AppDatabase _db;

  Future<List<Board>> loadAll() async {
    final raw = await _db.loadBoards();
    return raw.map(Board.fromJson).toList();
  }

  Future<void> save(Board board) async {
    board.updatedAt = DateTime.now().millisecondsSinceEpoch;
    await _db.upsertBoard(board.toJson());
  }

  Future<void> delete(String id) => _db.deleteBoard(id);

  Future<Board?> load(String id) async {
    final raw = await _db.loadBoard(id);
    return raw == null ? null : Board.fromJson(raw);
  }
}
