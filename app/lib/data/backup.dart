/// 学习数据备份：导出与导入恢复。
///
/// 设计要点：
/// - **只备份学习数据**，内容库（成语/古诗）由种子可再生，不进备份；
/// - **以词条文本作键**，而不是数据库自增 id。
///   原因：idiom.id / poem.id 是 AUTOINCREMENT 分配的，
///   内容库一旦增删条目，id 就会位移，按 id 恢复会导致进度张冠李戴
///   （表现是「恢复后进度乱了」而非「恢复失败」）。
///   用成语文本 / 古诗标题定位则跨版本稳定；
/// - **档案按名字映射**，恢复后多档案结构与数据隔离关系保持不变。
///
/// 备份文件为 JSON 文本（gzip 压缩后体积更小），完全离线，不产生网络请求。
library;

import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../core/srs.dart';

/// 备份文件格式版本。格式不兼容变更时递增。
const int kBackupFormatVersion = 1;

/// 备份文件扩展名
const String kBackupExtension = 'zybak';

/// 一次导入的结果统计
class RestoreReport {
  RestoreReport();

  /// 成功恢复的档案数
  int profiles = 0;

  /// 恢复的学习记录条数
  int records = 0;

  /// 因内容库中已不存在而跳过的条目数
  int skipped = 0;

  /// 恢复的设置项数
  int settings = 0;

  @override
  String toString() =>
      '恢复 $profiles 个档案、$records 条学习记录、$settings 项设置'
      '${skipped > 0 ? '，跳过 $skipped 条已不存在的词条' : ''}';
}

/// 学习数据备份服务。
///
/// 全部操作在本机完成：导出把数据写到用户指定的位置，
/// 导入把数据写回当前数据库。
class LearningBackup {
  LearningBackup._();
  static final LearningBackup instance = LearningBackup._();

  /// 导出为 JSON 字符串（调用方可自行压缩/写盘）
  Future<String> exportJson(Database db) async {
    final profiles = await db.query('profile', orderBy: 'id ASC');
    final out = <String, Object?>{
      'format': 'ziyou-backup',
      'formatVersion': kBackupFormatVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'profiles': <Map<String, Object?>>[],
      'settings': await _exportSettings(db),
    };
    final profilesOut = out['profiles'] as List<Map<String, Object?>>;

    for (final p in profiles) {
      final pid = p['id'] as int;
      profilesOut.add({
        'name': p['name'],
        'avatar': p['avatar'],
        'grade': p['grade'],
        'targetNew': p['target_new'],
        'pin': p['pin'],
        'createdAt': p['created_at'],
        'lastLoginAt': p['last_login_at'],
        'streak': await _exportStreak(db, pid),
        'reviewState': await _exportReviewState(db, pid),
        'wrongBook': await _exportWrongBook(db, pid),
        'favorite': await _exportFavorite(db, pid),
        'collection': await _exportCollection(db, pid),
        'unfamiliar': await _exportUnfamiliar(db, pid),
        'dailyTask': await _exportDailyTask(db, pid),
        'dailyTest': await _exportDailyTest(db, pid),
        'gameRecord': await _exportGameRecord(db, pid),
        'achievement': await _exportAchievement(db, pid),
        'parentTest': await _exportParentTest(db, pid),
      });
    }
    return jsonEncode(out);
  }

  /// 把备份 JSON 写盘（用于导出到用户指定位置）
  Future<File> writeBackupFile(Database db, String targetPath) async {
    final json = await exportJson(db);
    final f = File(targetPath);
    await f.parent.create(recursive: true);
    await f.writeAsString(json, flush: true);
    return f;
  }

  /// 从备份文件恢复。
  ///
  /// [replaceExisting] 为 true 时清空现有学习数据后恢复；
  /// 为 false 时与现有数据合并（同一条以备份为准）。
  Future<RestoreReport> restoreFromFile(
    Database db,
    String filePath, {
    bool replaceExisting = true,
  }) async {
    final raw = await File(filePath).readAsString();
    return restoreFromJson(db, raw, replaceExisting: replaceExisting);
  }

  /// 从 JSON 字符串恢复
  Future<RestoreReport> restoreFromJson(
    Database db,
    String raw, {
    bool replaceExisting = true,
  }) async {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('备份文件格式不正确');
    }
    if (decoded['format'] != 'ziyou-backup') {
      throw const FormatException('这不是「字有成语」的备份文件');
    }
    final version = decoded['formatVersion'];
    if (version is! int || version > kBackupFormatVersion) {
      throw FormatException('备份文件版本过新（$version），请升级 App 后再恢复');
    }

    final report = RestoreReport();

    // 内容库 id 映射：文本 → 当前库中的 id。
    // 内容库可再生，所以这里的映射基于**当前**种子内容。
    final idiomIds = await _textToId(db, 'idiom', 'text');
    final poemIds = await _textToId(db, 'poem', 'title');

    if (replaceExisting) {
      await _clearLearningData(db);
    }

    // 恢复档案
    final profileIdMap = <int, int>{};
    final profileList = (decoded['profiles'] as List?) ?? [];
    for (var i = 0; i < profileList.length; i++) {
      final src = profileList[i];
      if (src is! Map) continue;
      final oldPid = i + 1; // 备份里的档案按顺序编号
      final newPid = await _restoreProfile(db, src);
      profileIdMap[oldPid] = newPid;
      report.profiles++;
    }

    // 恢复各学习数据表
    for (var i = 0; i < profileList.length; i++) {
      final src = profileList[i];
      if (src is! Map) continue;
      final newPid = profileIdMap[i + 1] ?? 0;
      if (newPid == 0) continue;
      final (restored, skipped) = await _restoreProfileLearning(
        db,
        src,
        newPid,
        idiomIds,
        poemIds,
      );
      report.records += restored;
      report.skipped += skipped;
    }

    // 恢复设置
    final settings = decoded['settings'];
    if (settings is Map) {
      for (final entry in settings.entries) {
        final v = entry.value;
        if (v == null) {
          await db.delete('settings', where: 'key = ?', whereArgs: [entry.key]);
        } else {
          await db.insert('settings', {'key': entry.key, 'value': v.toString()},
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
        report.settings++;
      }
    }
    return report;
  }

  // ==================== 导出 ====================

  Future<Map<String, String?>> _exportSettings(Database db) async {
    final rows = await db.query('settings');
    return {
      for (final r in rows) r['key'] as String: r['value'] as String?,
    };
  }

  Future<Map<String, Object?>?> _exportStreak(Database db, int pid) async {
    final rows = await db.query('streak_state',
        where: 'profile_id = ?', whereArgs: [pid], limit: 1);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return {
      'current': r['current'],
      'longest': r['longest'],
      'shieldCount': r['shield_count'],
      'lastCheckinDate': r['last_checkin_date'],
      'shieldUsedDates': r['shield_used_dates'],
    };
  }

  /// 复习进度：item_id → 词条文本
  Future<List<Map<String, Object?>>> _exportReviewState(
      Database db, int pid) async {
    final rows = await db.query('review_state',
        where: 'profile_id = ?', whereArgs: [pid]);
    final out = <Map<String, Object?>>[];
    for (final r in rows) {
      final key = await _itemKey(db, r['item_id'] as int, r['kind'] as String);
      if (key == null) continue; // 内容已不存在，跳过
      out.add({
        'key': key,
        'kind': r['kind'],
        'stage': r['stage'],
        'ease': r['ease'],
        'intervalDays': r['interval_days'],
        'dueAt': r['due_at'],
        'reps': r['reps'],
        'lapses': r['lapses'],
        'consecutiveRight': r['consecutive_right'],
        'mastery': r['mastery'],
        'lastResult': r['last_result'],
        'lastReviewAt': r['last_review_at'],
      });
    }
    return out;
  }

  Future<List<Map<String, Object?>>> _exportWrongBook(
      Database db, int pid) async {
    final rows = await db.query('wrong_book',
        where: 'profile_id = ?', whereArgs: [pid]);
    final out = <Map<String, Object?>>[];
    for (final r in rows) {
      final key = await _itemKey(db, r['item_id'] as int, r['kind'] as String);
      if (key == null) continue;
      out.add({
        'key': key,
        'kind': r['kind'],
        'wrongCount': r['wrong_count'],
        'lastWrongAt': r['last_wrong_at'],
        'resolved': r['resolved'],
      });
    }
    return out;
  }

  Future<List<Map<String, Object?>>> _exportFavorite(
      Database db, int pid) async {
    final rows = await db.query('favorite',
        where: 'profile_id = ?', whereArgs: [pid]);
    final out = <Map<String, Object?>>[];
    for (final r in rows) {
      final key = await _itemKey(db, r['item_id'] as int, r['kind'] as String);
      if (key == null) continue;
      out.add({
        'key': key,
        'kind': r['kind'],
        'createdAt': r['created_at'],
      });
    }
    return out;
  }

  Future<List<Map<String, Object?>>> _exportCollection(
      Database db, int pid) async {
    final rows = await db.query('collection',
        where: 'profile_id = ?', whereArgs: [pid]);
    final out = <Map<String, Object?>>[];
    for (final r in rows) {
      final key = await _itemKey(db, r['item_id'] as int, r['kind'] as String);
      if (key == null) continue;
      out.add({
        'key': key,
        'kind': r['kind'],
        'obtainedAt': r['obtained_at'],
        'rarity': r['rarity'],
      });
    }
    return out;
  }

  Future<List<Map<String, Object?>>> _exportUnfamiliar(
      Database db, int pid) async {
    final rows = await db.query('unfamiliar',
        where: 'profile_id = ?', whereArgs: [pid]);
    final out = <Map<String, Object?>>[];
    for (final r in rows) {
      final key = await _itemKey(db, r['item_id'] as int, r['kind'] as String);
      if (key == null) continue;
      out.add({
        'key': key,
        'kind': r['kind'],
        'source': r['source'],
        'wrongCount': r['wrong_count'],
        'streakRight': r['streak_right'],
        'addedAt': r['added_at'],
        'clearedAt': r['cleared_at'],
      });
    }
    return out;
  }

  Future<List<Map<String, Object?>>> _exportDailyTask(
      Database db, int pid) async {
    final rows = await db.query('daily_task',
        where: 'profile_id = ?', whereArgs: [pid], orderBy: 'date ASC');
    return [
      for (final r in rows)
        {
          'date': r['date'],
          'targetNew': r['target_new'],
          'newDone': r['new_done'],
          'targetReview': r['target_review'],
          'reviewDone': r['review_done'],
          'targetGame': r['target_game'],
          'gameDone': r['game_done'],
          'minutes': r['minutes'],
          'checkedIn': r['checked_in'],
          'testDone': r['test_done'],
        }
    ];
  }

  Future<List<Map<String, Object?>>> _exportDailyTest(
      Database db, int pid) async {
    final rows = await db.query('daily_test',
        where: 'profile_id = ?', whereArgs: [pid], orderBy: 'date ASC');
    return [
      for (final r in rows)
        {
          'date': r['date'],
          'score': r['score'],
          'total': r['total'],
          'passed': r['passed'],
          'detail': r['detail'],
          'createdAt': r['created_at'],
        }
    ];
  }

  Future<List<Map<String, Object?>>> _exportGameRecord(
      Database db, int pid) async {
    final rows = await db.query('game_record',
        where: 'profile_id = ?', whereArgs: [pid], orderBy: 'played_at ASC');
    return [
      for (final r in rows)
        {
          'type': r['type'],
          'level': r['level'],
          'score': r['score'],
          'correct': r['correct'],
          'total': r['total'],
          'playedAt': r['played_at'],
        }
    ];
  }

  Future<List<Map<String, Object?>>> _exportAchievement(
      Database db, int pid) async {
    final rows = await db.query('achievement',
        where: 'profile_id = ?', whereArgs: [pid]);
    return [
      for (final r in rows)
        {
          'code': r['code'],
          'progress': r['progress'],
          'unlockedAt': r['unlocked_at'],
        }
    ];
  }

  /// 家长测试作答记录（决定抽题冷却期）
  Future<List<Map<String, Object?>>> _exportParentTest(
      Database db, int pid) async {
    final rows = await db.query('parent_test',
        where: 'profile_id = ?', whereArgs: [pid]);
    return [
      for (final r in rows)
        {
          'itemId': r['item_id'],
          'level': r['level'],
          'correct': r['correct'],
          'testedAt': r['tested_at'],
        }
    ];
  }

  // ==================== 导入 ====================

  /// 清空学习数据（保留内容库与档案表结构）
  Future<void> _clearLearningData(Database db) async {
    for (final t in [
      'review_state',
      'daily_task',
      'streak_state',
      'daily_pick',
      'wrong_book',
      'favorite',
      'game_record',
      'achievement',
      'collection',
      'unfamiliar',
      'daily_test',
      'parent_test',
    ]) {
      await db.delete(t);
    }
  }

  /// 恢复档案，返回新的 profile_id
  Future<int> _restoreProfile(Database db, Map<Object?, Object?> src) async {
    final name = src['name'] as String? ?? '小朋友';
    final existing = await db.query('profile',
        where: 'name = ?', whereArgs: [name], limit: 1);
    if (existing.isNotEmpty) {
      final id = existing.first['id'] as int;
      await db.update('profile', {
        'avatar': src['avatar'],
        'grade': src['grade'],
        'target_new': src['targetNew'],
        'pin': src['pin'],
        'created_at': src['createdAt'],
        'last_login_at': src['lastLoginAt'],
      }, where: 'id = ?', whereArgs: [id]);
      return id;
    }
    return db.insert('profile', {
      'name': name,
      'avatar': src['avatar'] ?? '🙂',
      'grade': src['grade'] ?? '四年级',
      'target_new': src['targetNew'] ?? 15,
      'pin': src['pin'] ?? '',
      'created_at': src['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
      'last_login_at': src['lastLoginAt'],
    });
  }

  /// 恢复某个档案的学习数据。
  ///
  /// 返回 (恢复条数, 跳过条数)。
  /// 跳过的是内容库中已不存在的词条 —— 内容库随版本增删，属正常情况。
  Future<(int, int)> _restoreProfileLearning(
    Database db,
    Map<Object?, Object?> src,
    int pid,
    Map<String, int> idiomIds,
    Map<String, int> poemIds,
  ) async {
    var count = 0;
    var skipped = 0;

    /// 解析 id，失败时计为跳过
    int resolve(Map<Object?, Object?> e) {
      final id = _resolveId(e['key'] as String?, e['kind'] as String?,
          idiomIds, poemIds);
      if (id == 0) skipped++;
      return id;
    }

    // 连胜
    final streak = src['streak'];
    if (streak is Map) {
      await db.insert('streak_state', {
        'profile_id': pid,
        'current': streak['current'] ?? 0,
        'longest': streak['longest'] ?? 0,
        'shield_count': streak['shieldCount'] ?? 0,
        'last_checkin_date': streak['lastCheckinDate'],
        'shield_used_dates': streak['shieldUsedDates'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }

    // 复习进度
    for (final e in _listOf(src['reviewState'])) {
      final id = resolve(e);
      if (id == 0) continue;
      await db.insert('review_state', {
        'profile_id': pid,
        'item_id': id,
        'kind': e['kind'],
        'stage': e['stage'] ?? 0,
        'ease': e['ease'] ?? 2.5,
        'interval_days': e['intervalDays'] ?? 0,
        'due_at': e['dueAt'] ?? 0,
        'reps': e['reps'] ?? 0,
        'lapses': e['lapses'] ?? 0,
        'consecutive_right': e['consecutiveRight'] ?? 0,
        'mastery': e['mastery'] ?? 0,
        'last_result': e['lastResult'],
        'last_review_at': e['lastReviewAt'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }

    // 错题本
    for (final e in _listOf(src['wrongBook'])) {
      final id = resolve(e);
      if (id == 0) continue;
      await db.insert('wrong_book', {
        'profile_id': pid,
        'item_id': id,
        'kind': e['kind'] ?? ItemKind.idiom,
        'wrong_count': e['wrongCount'] ?? 0,
        'last_wrong_at': e['lastWrongAt'] ?? 0,
        'resolved': e['resolved'] ?? 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }

    // 收藏
    for (final e in _listOf(src['favorite'])) {
      final id = resolve(e);
      if (id == 0) continue;
      await db.insert('favorite', {
        'profile_id': pid,
        'item_id': id,
        'kind': e['kind'] ?? ItemKind.idiom,
        'created_at': e['createdAt'] ?? 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }

    // 图鉴
    for (final e in _listOf(src['collection'])) {
      final id = resolve(e);
      if (id == 0) continue;
      await db.insert('collection', {
        'profile_id': pid,
        'item_id': id,
        'kind': e['kind'] ?? ItemKind.idiom,
        'obtained_at': e['obtainedAt'] ?? 0,
        'rarity': e['rarity'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }

    // 生疏库
    for (final e in _listOf(src['unfamiliar'])) {
      final id = resolve(e);
      if (id == 0) continue;
      await db.insert('unfamiliar', {
        'profile_id': pid,
        'item_id': id,
        'kind': e['kind'] ?? ItemKind.idiom,
        'source': e['source'] ?? 'test',
        'wrong_count': e['wrongCount'] ?? 1,
        'streak_right': e['streakRight'] ?? 0,
        'added_at': e['addedAt'] ?? 0,
        'cleared_at': e['clearedAt'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }

    // 每日任务
    for (final e in _listOf(src['dailyTask'])) {
      await db.insert('daily_task', {
        'profile_id': pid,
        'date': e['date'],
        'target_new': e['targetNew'] ?? 15,
        'new_done': e['newDone'] ?? 0,
        'target_review': e['targetReview'] ?? 0,
        'review_done': e['reviewDone'] ?? 0,
        'target_game': e['targetGame'] ?? 1,
        'game_done': e['gameDone'] ?? 0,
        'minutes': e['minutes'] ?? 0,
        'checked_in': e['checkedIn'] ?? 0,
        'test_done': e['testDone'] ?? 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }

    // 每日自测
    for (final e in _listOf(src['dailyTest'])) {
      await db.insert('daily_test', {
        'profile_id': pid,
        'date': e['date'],
        'score': e['score'] ?? 0,
        'total': e['total'] ?? 0,
        'passed': e['passed'] ?? 0,
        'detail': e['detail'],
        'created_at': e['createdAt'] ?? 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }

    // 游戏记录
    for (final e in _listOf(src['gameRecord'])) {
      await db.insert('game_record', {
        'profile_id': pid,
        'type': e['type'],
        'level': e['level'],
        'score': e['score'] ?? 0,
        'correct': e['correct'] ?? 0,
        'total': e['total'] ?? 0,
        'played_at': e['playedAt'] ?? 0,
      });
      count++;
    }

    // 成就
    for (final e in _listOf(src['achievement'])) {
      await db.insert('achievement', {
        'profile_id': pid,
        'code': e['code'],
        'progress': e['progress'] ?? 0,
        'unlocked_at': e['unlockedAt'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }

    // 家长测试记录（保留冷却期信息）
    for (final e in _listOf(src['parentTest'])) {
      final itemId = e['itemId'];
      if (itemId is! int) continue;
      await db.insert('parent_test', {
        'profile_id': pid,
        'item_id': itemId,
        'level': e['level'] ?? 1,
        'correct': e['correct'] ?? 0,
        'tested_at': e['testedAt'] ?? 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }

    return (count, skipped);
  }

  // ==================== 工具 ====================

  /// 建立「文本 → id」映射
  Future<Map<String, int>> _textToId(
      Database db, String table, String keyColumn) async {
    final rows = await db.query(table, columns: ['id', keyColumn]);
    return {
      for (final r in rows) r[keyColumn] as String: r['id'] as int,
    };
  }

  /// 由 item_id 反查词条文本（成语的 text / 古诗的 title）
  Future<String?> _itemKey(Database db, int itemId, String kind) async {
    if (kind == ItemKind.poem) {
      final rows = await db.query('poem',
          columns: ['title'], where: 'id = ?', whereArgs: [itemId], limit: 1);
      return rows.isEmpty ? null : rows.first['title'] as String;
    }
    final rows = await db.query('idiom',
        columns: ['text'], where: 'id = ?', whereArgs: [itemId], limit: 1);
    return rows.isEmpty ? null : rows.first['text'] as String;
  }

  /// 由词条文本解析当前库中的 id；内容已不存在时返回 0
  int _resolveId(
    String? key,
    String? kind,
    Map<String, int> idiomIds,
    Map<String, int> poemIds,
  ) {
    if (key == null || key.isEmpty) return 0;
    if (kind == ItemKind.poem) {
      return poemIds[key] ?? 0;
    }
    return idiomIds[key] ?? 0;
  }

  List<Map<Object?, Object?>> _listOf(Object? v) {
    if (v is! List) return const [];
    return v.whereType<Map>().toList();
  }
}
