/// 仓储层：数据库操作组织成业务语义。
///
/// v2：所有学习数据按 profile_id 隔离（家庭内多孩子各自记录），
/// 并新增「生疏库」与「每日自测记录」。
library;

import 'package:sqflite/sqflite.dart';

import '../core/pinyin_util.dart';
import '../core/relations.dart';
import '../core/srs.dart';
import 'db.dart';
import 'models.dart';

class Repository {
  Repository(this.appDb);
  final AppDatabase appDb;
  Database get _d => appDb.db;

  /// 当前登录的档案 id
  int profileId = 1;

  void useProfile(int id) {
    profileId = id;
  }

  // ================= 档案 =================

  Future<List<Profile>> profiles() async {
    final rows = await _d.query('profile', orderBy: 'last_login_at DESC, id ASC');
    return rows.map(Profile.fromMap).toList();
  }

  Future<Profile?> profileOf(int id) async {
    final rows = await _d.query('profile', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Profile.fromMap(rows.first);
  }

  Future<Profile> createProfile({
    required String name,
    required String avatar,
    required String grade,
    int targetNew = 15,
    String pin = '',
  }) async {
    final now = DateTime.now();
    final id = await _d.insert('profile', {
      'name': name,
      'avatar': avatar,
      'grade': grade,
      'target_new': targetNew,
      'pin': pin,
      'created_at': now.millisecondsSinceEpoch,
      'last_login_at': now.millisecondsSinceEpoch,
    });
    await _d.insert('streak_state', {'profile_id': id});
    return Profile(
      id: id,
      name: name,
      avatar: avatar,
      grade: grade,
      targetNew: targetNew,
      pin: pin,
      createdAt: now,
      lastLoginAt: now,
    );
  }

  Future<void> updateProfile(Profile p) async {
    await _d.update('profile', p.toMap(),
        where: 'id = ?', whereArgs: [p.id]);
  }

  Future<void> touchLogin(int id) async {
    await _d.update('profile', {'last_login_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?', whereArgs: [id]);
  }

  /// 删除档案（至少保留一个）
  Future<bool> deleteProfile(int id) async {
    final all = await profiles();
    if (all.length <= 1) return false;
    if (id == profileId) {
      profileId = all.firstWhere((p) => p.id != id).id;
    }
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
    ]) {
      await _d.delete(t, where: 'profile_id = ?', whereArgs: [id]);
    }
    await _d.delete('profile', where: 'id = ?', whereArgs: [id]);
    return true;
  }

  // ================= 设置 =================

  Future<String?> getSetting(String key) async {
    final rows = await _d.query('settings', where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String? value) async {
    await _d.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> getIntSetting(String key, int fallback) async {
    final v = await getSetting(key);
    return int.tryParse(v ?? '') ?? fallback;
  }

  Future<bool> getBoolSetting(String key, bool fallback) async {
    final v = await getSetting(key);
    if (v == null) return fallback;
    return v == '1';
  }
  // ================= 连胜 =================

  Future<StreakState> loadStreak() async {
    final rows = await _d.query('streak_state',
        where: 'profile_id = ?', whereArgs: [profileId]);
    if (rows.isEmpty) return const StreakState();
    return StreakState.fromMap(rows.first);
  }

  Future<void> saveStreak(StreakState s) async {
    await _d.insert('streak_state', {...s.toMap(), 'profile_id': profileId},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<StreakState> reconcileStreak(DateTime now) async {
    var s = await loadStreak();
    s = Streak.refillShields(s, now);
    s = Streak.reconcile(s, now);
    await saveStreak(s);
    return s;
  }

  Future<StreakState> makeUpCheckIn(DateTime day) async {
    var s = await loadStreak();
    s = Streak.makeUp(s, day);
    await saveStreak(s);
    return s;
  }

  // ================= 今日任务 =================

  Future<DailyTask> ensureToday(DateTime now, {int? targetNew}) async {
    final key = dateKey(now);
    final rows = await _d.query('daily_task',
        where: 'profile_id = ? AND date = ?', whereArgs: [profileId, key]);
    final due = await dueCount(now);
    if (rows.isEmpty) {
      final task = DailyTask(
        date: key,
        targetNew: targetNew ?? await getIntSetting('daily_new_target', 15),
        targetReview: due,
      );
      await _d.insert('daily_task', {...task.toMap(), 'profile_id': profileId},
          conflictAlgorithm: ConflictAlgorithm.replace);
      return task;
    }
    final old = DailyTask.fromMap(rows.first);
    if (old.targetReview != due) {
      final updated = DailyTask(
        date: key,
        targetNew: old.targetNew,
        newDone: old.newDone,
        targetReview: due,
        reviewDone: old.reviewDone,
        targetGame: old.targetGame,
        gameDone: old.gameDone,
        minutes: old.minutes,
        checkedIn: old.checkedIn,
        testDone: old.testDone,
      );
      await _d.update('daily_task', {...updated.toMap(), 'profile_id': profileId},
          where: 'profile_id = ? AND date = ?', whereArgs: [profileId, key]);
      return updated;
    }
    return old;
  }

  Future<void> updateTask(DailyTask task) async {
    await _d.update('daily_task', {...task.toMap(), 'profile_id': profileId},
        where: 'profile_id = ? AND date = ?', whereArgs: [profileId, task.date]);
  }

  Future<List<DailyTask>> tasksBetween(DateTime from, DateTime to) async {
    final rows = await _d.query('daily_task',
        where: 'profile_id = ? AND date BETWEEN ? AND ?',
        whereArgs: [profileId, dateKey(from), dateKey(to)],
        orderBy: 'date ASC');
    return rows.map(DailyTask.fromMap).toList();
  }

  Future<List<DailyTask>> recentTasks(int days, DateTime now) async {
    return tasksBetween(now.subtract(Duration(days: days - 1)), now);
  }

  Future<int> dueCount(DateTime now) async {
    final res = await _d.rawQuery(
        'SELECT COUNT(*) AS c FROM review_state WHERE profile_id = ? AND due_at <= ?',
        [profileId, now.millisecondsSinceEpoch]);
    return (res.first['c'] as int?) ?? 0;
  }

  // ================= 学习队列 =================

  Future<List<Idiom>> dueIdioms(DateTime now, int limit) async {
    final rows = await _d.rawQuery(
      'SELECT i.* FROM idiom i JOIN review_state r ON r.item_id = i.id AND r.kind = ? '
      'WHERE r.profile_id = ? AND r.due_at <= ? ORDER BY r.due_at ASC LIMIT ?',
      [ItemKind.idiom, profileId, now.millisecondsSinceEpoch, limit],
    );
    return rows.map(Idiom.fromMap).toList();
  }

  Future<List<Poem>> duePoems(DateTime now, int limit) async {
    final rows = await _d.rawQuery(
      'SELECT p.* FROM poem p JOIN review_state r ON r.item_id = p.id AND r.kind = ? '
      'WHERE r.profile_id = ? AND r.due_at <= ? ORDER BY r.due_at ASC LIMIT ?',
      [ItemKind.poem, profileId, now.millisecondsSinceEpoch, limit],
    );
    return rows.map(Poem.fromMap).toList();
  }

  /// 按 level 升序取未学成语（**不混入更高级别**）。
  ///
  /// App 的每日新学用的是 [newIdiomsMixed]；这里保留纯按级别取词的口径，
  /// 供按单一难度筛选的场景使用。
  Future<List<Idiom>> newIdioms(int count, {int? maxLevel}) async {
    final rows = await _d.rawQuery(
      'SELECT i.* FROM idiom i LEFT JOIN review_state r ON r.item_id = i.id AND r.kind = ? AND r.profile_id = ? '
      'WHERE r.item_id IS NULL ${maxLevel != null ? 'AND i.level <= ?' : ''} '
      'ORDER BY i.level ASC, i.id ASC LIMIT ?',
      maxLevel != null
          ? [ItemKind.idiom, profileId, maxLevel, count]
          : [ItemKind.idiom, profileId, count],
    );
    return rows.map(Idiom.fromMap).toList();
  }

  /// 按 level 升序取未学古诗（**不混入更高级别**）。
  ///
  /// App 的每日新学用的是 [newPoemsMixed]。
  Future<List<Poem>> newPoems(int count) async {
    final rows = await _d.rawQuery(
      'SELECT p.* FROM poem p LEFT JOIN review_state r ON r.item_id = p.id AND r.kind = ? AND r.profile_id = ? '
      'WHERE r.item_id IS NULL ORDER BY p.level ASC, p.id ASC LIMIT ?',
      [ItemKind.poem, profileId, count],
    );
    return rows.map(Poem.fromMap).toList();
  }

  // ================= 难度混合抽题 =================

  /// 当前主学级别（前沿级别）：还有未学条目的最低难度级别。
  ///
  /// 只有当前级别学完，前沿级别才会往上走；全部学完时返回 null。
  /// 「成语」与「古诗」各自独立计算。
  Future<int?> frontierLevel({String kind = ItemKind.idiom}) async {
    final table = kind == ItemKind.poem ? 'poem' : 'idiom';
    final rows = await _d.rawQuery(
      'SELECT MIN(t.level) AS lv FROM $table t '
      'LEFT JOIN review_state r ON r.item_id = t.id AND r.kind = ? AND r.profile_id = ? '
      'WHERE r.item_id IS NULL',
      [kind, profileId],
    );
    if (rows.isEmpty) return null;
    return rows.first['lv'] as int?;
  }

  /// 难度混合的新学抽题：主粮取前沿级别，挑战题从更高级别里轮转取。
  ///
  /// 解决「每天学的都是同一个级别」的问题：
  /// - 主粮（[count] - 挑战数）来自 [frontierLevel]，保证基础扎实；
  /// - 挑战题在高于前沿的各级别之间轮转（L2→L3→L4→L2…），
  ///   让 L3/L4 的内容也能提前露面；
  /// - [challengeRatio] 为 0 时退化成只学当前级别。
  Future<List<Idiom>> newIdiomsMixed(
    int count, {
    double challengeRatio = 0.2,
  }) async {
    final out = await _newMixed<Idiom>(
      count: count,
      challengeRatio: challengeRatio,
      kind: ItemKind.idiom,
      atLevel: _newIdiomsAtLevel,
    );
    return out;
  }

  /// 古诗的难度混合抽题，规则与 [newIdiomsMixed] 一致。
  Future<List<Poem>> newPoemsMixed(
    int count, {
    double challengeRatio = 0.2,
  }) async {
    final out = await _newMixed<Poem>(
      count: count,
      challengeRatio: challengeRatio,
      kind: ItemKind.poem,
      atLevel: _newPoemsAtLevel,
    );
    return out;
  }

  /// 难度混合抽题的公共实现。
  ///
  /// 顺序：主粮 → 挑战题 →（题量仍不足时）继续补主粮。
  Future<List<T>> _newMixed<T extends Object>({
    required int count,
    required double challengeRatio,
    required String kind,
    required Future<List<T>> Function(int level, int limit) atLevel,
  }) async {
    if (count <= 0) return [];
    final frontier = await frontierLevel(kind: kind);
    if (frontier == null) return [];

    final challengeCount = (count * challengeRatio).round().clamp(0, count);
    final mainCount = count - challengeCount;

    // 主粮池：前沿级别未学的条目
    final mainPool = await atLevel(frontier, count);
    // 挑战池：更高级别未学的条目，按级别轮转
    final challengePool = await _newAboveLevel<T>(
      frontier: frontier,
      limit: challengeCount + (count - mainPool.length).clamp(0, count),
      atLevel: atLevel,
    );

    final out = <T>[];
    final seen = <int>{};
    void take(List<T> src, int maxTotal) {
      for (final item in src) {
        if (out.length >= maxTotal) break;
        if (seen.add(_itemId(item))) out.add(item);
      }
    }

    take(mainPool, mainCount);
    take(challengePool, count);
    take(mainPool, count);
    return out;
  }

  /// 从高于 [frontier] 的各级别轮转取未学条目。
  ///
  /// 轮转而不是按级别顺序堆叠，保证 L3、L4 都有机会出现，
  /// 不会因为 L2 条目多就把挑战题全占满。
  Future<List<T>> _newAboveLevel<T extends Object>({
    required int frontier,
    required int limit,
    required Future<List<T>> Function(int level, int limit) atLevel,
  }) async {
    if (limit <= 0) return [];
    final levels = [for (var l = frontier + 1; l <= 4; l++) l];
    if (levels.isEmpty) return [];

    final pools = <int, List<T>>{};
    for (final l in levels) {
      pools[l] = await atLevel(l, limit);
    }

    final out = <T>[];
    final cursors = List<int>.filled(levels.length, 0);
    var progressed = true;
    while (out.length < limit && progressed) {
      progressed = false;
      for (var i = 0; i < levels.length; i++) {
        if (out.length >= limit) break;
        final pool = pools[levels[i]]!;
        if (cursors[i] < pool.length) {
          out.add(pool[cursors[i]]);
          cursors[i]++;
          progressed = true;
        }
      }
    }
    return out;
  }

  /// 某个级别里还没学过的成语
  Future<List<Idiom>> _newIdiomsAtLevel(int level, int limit) async {
    if (limit <= 0) return [];
    final rows = await _d.rawQuery(
      'SELECT i.* FROM idiom i LEFT JOIN review_state r ON r.item_id = i.id AND r.kind = ? AND r.profile_id = ? '
      'WHERE r.item_id IS NULL AND i.level = ? ORDER BY i.id ASC LIMIT ?',
      [ItemKind.idiom, profileId, level, limit],
    );
    return rows.map(Idiom.fromMap).toList();
  }

  /// 某个级别里还没学过的古诗
  Future<List<Poem>> _newPoemsAtLevel(int level, int limit) async {
    if (limit <= 0) return [];
    final rows = await _d.rawQuery(
      'SELECT p.* FROM poem p LEFT JOIN review_state r ON r.item_id = p.id AND r.kind = ? AND r.profile_id = ? '
      'WHERE r.item_id IS NULL AND p.level = ? ORDER BY p.id ASC LIMIT ?',
      [ItemKind.poem, profileId, level, limit],
    );
    return rows.map(Poem.fromMap).toList();
  }

  /// 取条目的 id（成语与古诗结构不同，这里统一处理）
  int _itemId<T extends Object>(T item) =>
      item is Idiom ? item.id : (item as Poem).id;

  Future<Idiom?> findIdiom(int id) async {
    final rows = await _d.query('idiom', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Idiom.fromMap(rows.first);
  }

  Future<Poem?> findPoem(int id) async {
    final rows = await _d.query('poem', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Poem.fromMap(rows.first);
  }
  // ================= 学习记录 =================

  Future<ReviewState> stateOf(int itemId, String kind) async {
    final rows = await _d.query('review_state',
        where: 'profile_id = ? AND item_id = ? AND kind = ?',
        whereArgs: [profileId, itemId, kind]);
    if (rows.isEmpty) {
      return Srs.newItem(itemId: itemId, kind: kind, now: DateTime.now());
    }
    return ReviewState.fromMap(rows.first);
  }

  Future<ReviewState> grade(int itemId, String kind, int quality, DateTime now) async {
    final current = await stateOf(itemId, kind);
    final next = Srs.grade(current, quality, now);
    await _d.insert('review_state', {...next.toMap(), 'profile_id': profileId},
        conflictAlgorithm: ConflictAlgorithm.replace);
    if (quality == Quality.again) {
      await markWrong(itemId, kind, now);
    } else {
      await resolveWrong(itemId, kind);
    }
    return next;
  }

  Future<void> markWrong(int itemId, String kind, DateTime now) async {
    await _d.rawInsert(
      'INSERT INTO wrong_book (profile_id, item_id, kind, wrong_count, last_wrong_at, resolved) '
      'VALUES (?, ?, ?, 1, ?, 0) '
      'ON CONFLICT(profile_id, item_id, kind) DO UPDATE SET wrong_count = wrong_count + 1, '
      'last_wrong_at = ?, resolved = 0',
      [profileId, itemId, kind, now.millisecondsSinceEpoch, now.millisecondsSinceEpoch],
    );
  }

  Future<void> resolveWrong(int itemId, String kind) async {
    await _d.update('wrong_book', {'resolved': 1},
        where: 'profile_id = ? AND item_id = ? AND kind = ?',
        whereArgs: [profileId, itemId, kind]);
  }

  Future<List<Idiom>> wrongIdioms({int limit = 50}) async {
    final rows = await _d.rawQuery(
      'SELECT i.* FROM wrong_book w JOIN idiom i ON i.id = w.item_id '
      'WHERE w.profile_id = ? AND w.kind = ? AND w.resolved = 0 ORDER BY w.wrong_count DESC LIMIT ?',
      [profileId, ItemKind.idiom, limit],
    );
    return rows.map(Idiom.fromMap).toList();
  }

  Future<List<Poem>> wrongPoems({int limit = 50}) async {
    final rows = await _d.rawQuery(
      'SELECT p.* FROM wrong_book w JOIN poem p ON p.id = w.item_id '
      'WHERE w.profile_id = ? AND w.kind = ? AND w.resolved = 0 ORDER BY w.wrong_count DESC LIMIT ?',
      [profileId, ItemKind.poem, limit],
    );
    return rows.map(Poem.fromMap).toList();
  }

  Future<void> toggleFavorite(int itemId, String kind) async {
    final rows = await _d.query('favorite',
        where: 'profile_id = ? AND item_id = ? AND kind = ?',
        whereArgs: [profileId, itemId, kind]);
    if (rows.isEmpty) {
      await _d.insert('favorite', {
        'profile_id': profileId,
        'item_id': itemId,
        'kind': kind,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    } else {
      await _d.delete('favorite',
          where: 'profile_id = ? AND item_id = ? AND kind = ?',
          whereArgs: [profileId, itemId, kind]);
    }
  }

  Future<bool> isFavorite(int itemId, String kind) async {
    final rows = await _d.query('favorite',
        where: 'profile_id = ? AND item_id = ? AND kind = ?',
        whereArgs: [profileId, itemId, kind]);
    return rows.isNotEmpty;
  }

  Future<List<Idiom>> favoriteIdioms() async {
    final rows = await _d.rawQuery(
      'SELECT i.* FROM favorite f JOIN idiom i ON i.id = f.item_id '
      'WHERE f.profile_id = ? AND f.kind = ? ORDER BY f.created_at DESC',
      [profileId, ItemKind.idiom],
    );
    return rows.map(Idiom.fromMap).toList();
  }

  // ================= 生疏库 =================

  /// 标记为生疏（自测不及格 / 复习出错）
  Future<void> markUnfamiliar(int itemId, String kind, {String source = 'test'}) async {
    await _d.rawInsert(
      'INSERT INTO unfamiliar (profile_id, item_id, kind, source, wrong_count, streak_right, added_at) '
      'VALUES (?, ?, ?, ?, 1, 0, ?) '
      'ON CONFLICT(profile_id, item_id, kind) DO UPDATE SET '
      'wrong_count = wrong_count + 1, source = ?, streak_right = 0, cleared_at = NULL',
      [profileId, itemId, kind, source, DateTime.now().millisecondsSinceEpoch, source],
    );
  }

  /// 复习结果更新生疏状态：连续答对 2 次即移出生疏库
  Future<void> bumpUnfamiliar(int itemId, String kind, bool correct) async {
    final rows = await _d.query('unfamiliar',
        where: 'profile_id = ? AND item_id = ? AND kind = ?',
        whereArgs: [profileId, itemId, kind]);
    if (rows.isEmpty) return;
    if (!correct) {
      await _d.update('unfamiliar',
          {'wrong_count': (rows.first['wrong_count'] as int? ?? 0) + 1, 'streak_right': 0},
          where: 'profile_id = ? AND item_id = ? AND kind = ?',
          whereArgs: [profileId, itemId, kind]);
      return;
    }
    final streak = (rows.first['streak_right'] as int? ?? 0) + 1;
    if (streak >= 2) {
      await clearUnfamiliar(itemId, kind);
    } else {
      await _d.update('unfamiliar', {'streak_right': streak},
          where: 'profile_id = ? AND item_id = ? AND kind = ?',
          whereArgs: [profileId, itemId, kind]);
    }
  }

  Future<void> clearUnfamiliar(int itemId, String kind) async {
    await _d.delete('unfamiliar',
        where: 'profile_id = ? AND item_id = ? AND kind = ?',
        whereArgs: [profileId, itemId, kind]);
  }

  Future<int> unfamiliarCount() async {
    final res = await _d.rawQuery(
        'SELECT COUNT(*) AS c FROM unfamiliar WHERE profile_id = ?', [profileId]);
    return (res.first['c'] as int?) ?? 0;
  }

  Future<List<Idiom>> unfamiliarIdioms({int limit = 100}) async {
    final rows = await _d.rawQuery(
      'SELECT i.* FROM unfamiliar u JOIN idiom i ON i.id = u.item_id '
      'WHERE u.profile_id = ? AND u.kind = ? ORDER BY u.wrong_count DESC LIMIT ?',
      [profileId, ItemKind.idiom, limit],
    );
    return rows.map(Idiom.fromMap).toList();
  }

  Future<List<Poem>> unfamiliarPoems({int limit = 100}) async {
    final rows = await _d.rawQuery(
      'SELECT p.* FROM unfamiliar u JOIN poem p ON p.id = u.item_id '
      'WHERE u.profile_id = ? AND u.kind = ? ORDER BY u.wrong_count DESC LIMIT ?',
      [profileId, ItemKind.poem, limit],
    );
    return rows.map(Poem.fromMap).toList();
  }
  // ================= 收集与统计 =================

  Future<void> unlockCollection(int itemId, String kind, int level, ReviewState s) async {
    final rarity = Srs.rarityOf(s, level);
    await _d.insert('collection', {
      'profile_id': profileId,
      'item_id': itemId,
      'kind': kind,
      'obtained_at': DateTime.now().millisecondsSinceEpoch,
      'rarity': rarity,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> learnedCount(String kind) async {
    final res = await _d.rawQuery(
        'SELECT COUNT(*) AS c FROM collection WHERE profile_id = ? AND kind = ?',
        [profileId, kind]);
    return (res.first['c'] as int?) ?? 0;
  }

  Future<int> masteredCount(String kind) async {
    final res = await _d.rawQuery(
      'SELECT COUNT(*) AS c FROM review_state WHERE profile_id = ? AND kind = ? '
      'AND mastery >= ? AND stage >= ?',
      [profileId, kind, Srs.masteryThreshold, Srs.masteredStage]);
    return (res.first['c'] as int?) ?? 0;
  }

  Future<Map<String, int>> themeProgress() async {
    final rows = await _d.rawQuery(
      'SELECT i.theme_ids AS t, COUNT(*) AS c FROM collection col '
      'JOIN idiom i ON i.id = col.item_id WHERE col.profile_id = ? AND col.kind = ? '
      'GROUP BY i.theme_ids',
      [profileId, ItemKind.idiom],
    );
    final map = <String, int>{};
    for (final r in rows) {
      for (final t in ((r['t'] ?? '') as String).split(',')) {
        if (t.isEmpty) continue;
        map[t] = (map[t] ?? 0) + 1;
      }
    }
    return map;
  }

  Future<List<Idiom>> collectedByTheme(String themeId) async {
    final rows = await _d.rawQuery(
      'SELECT i.* FROM collection col JOIN idiom i ON i.id = col.item_id '
      'WHERE col.profile_id = ? AND col.kind = ? AND i.theme_ids LIKE ?',
      [profileId, ItemKind.idiom, '%$themeId%'],
    );
    return rows.map(Idiom.fromMap).toList();
  }

  Future<List<Idiom>> search(String q) async {
    final key = q.trim();
    if (key.isEmpty) return [];
    final lower = key.toLowerCase();
    final rows = await _d.query('idiom');
    final result = <Idiom>[];
    for (final r in rows) {
      final idiom = Idiom.fromMap(r);
      if (idiom.text.contains(key) ||
          idiom.meaning.contains(key) ||
          idiom.pinyin.toLowerCase().replaceAll(' ', '').contains(lower) ||
          pinyinInitials(idiom.text) == lower ||
          pinyinInitials(idiom.text).startsWith(lower)) {
        result.add(idiom);
        if (result.length >= 60) break;
      }
    }
    return result;
  }

  Future<List<Idiom>> allIdioms() async {
    final rows = await _d.query('idiom', orderBy: 'level ASC, id ASC');
    return rows.map(Idiom.fromMap).toList();
  }

  Future<List<Poem>> allPoems() async {
    final rows = await _d.query('poem', orderBy: 'level ASC, id ASC');
    return rows.map(Poem.fromMap).toList();
  }

  Future<Map<int, List<Idiom>>> learnedIdiomsByLevel() async {
    final rows = await _d.rawQuery(
      'SELECT i.* FROM idiom i JOIN review_state r ON r.item_id = i.id AND r.kind = ? '
      'WHERE r.profile_id = ? AND r.reps > 0 ORDER BY i.level ASC, i.id ASC',
      [ItemKind.idiom, profileId],
    );
    final map = <int, List<Idiom>>{};
    for (final r in rows) {
      final i = Idiom.fromMap(r);
      map.putIfAbsent(i.level, () => <Idiom>[]).add(i);
    }
    return map;
  }

  Future<List<Idiom>> sampleLearnedByLevel(int level, int n) async {
    final all = await learnedIdiomsByLevel();
    final list = all[level] ?? <Idiom>[];
    if (list.length <= n) return list;
    final step = list.length / n;
    final out = <Idiom>[];
    for (var i = 0; i < n; i++) {
      out.add(list[(i * step).floor()]);
    }
    return out;
  }

  // ================= 家长测试抽题策略 =================

  /// 刚被家长测试过的条目，在此天数内不再重复出题。
  static const int parentTestCooldownDays = 7;

  /// 记录一条家长测试的作答结果（用于冷却期与抽题权重）
  Future<void> recordParentTest(int itemId, int level, bool correct) async {
    await _d.insert(
      'parent_test',
      {
        'profile_id': profileId,
        'item_id': itemId,
        'level': level,
        'correct': correct ? 1 : 0,
        'tested_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 家长测试的抽题计划
  ///
  /// 规则（对应家长诉求「学会的少考、尽量考最近学的」）：
  /// 1. **冷却期**：最近 [parentTestCooldownDays] 天内已被家长测试过的条目，
  ///    本次不再出现 —— 避免反复考同一条；
  /// 2. **最近优先**：优先抽最近学的（last_review_at 越近越优先），
  ///    趁热打铁检验掌握情况；
  /// 3. **学会的降权**：已掌握的条目（掌握度≥80 且阶段≥5）排在后面，
  ///    减少重复考查；
  /// 4. 冷却期内的条目若仍需凑够题量，会在最后**补位**，
  ///    保证家长始终能拿到足量题目。
  Future<ParentTestPick> pickForParentTest(
    int level,
    int n, {
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final cutoff = at
        .subtract(const Duration(days: parentTestCooldownDays))
        .millisecondsSinceEpoch;

    // 该级别已学过的成语 + 它们的复习状态
    final rows = await _d.rawQuery(
      'SELECT i.*, r.last_review_at AS lr, r.mastery AS ms, r.stage AS st, '
      'r.reps AS rp, '
      '(SELECT pt.tested_at FROM parent_test pt '
      '  WHERE pt.profile_id = r.profile_id AND pt.item_id = r.item_id) AS pt_at '
      'FROM idiom i JOIN review_state r ON r.item_id = i.id AND r.kind = ? '
      'WHERE r.profile_id = ? AND r.reps > 0 AND i.level = ?',
      [ItemKind.idiom, profileId, level],
    );

    if (rows.isEmpty) {
      return ParentTestPick(const [], 0);
    }

    final candidates = <_PickCandidate>[];
    var cooldownSkipped = 0;
    for (final r in rows) {
      final idiom = Idiom.fromMap(r);
      final lastReviewAt = r['lr'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(r['lr'] as int);
      final mastery = (r['ms'] as int?) ?? 0;
      final stage = (r['st'] as int?) ?? 0;
      final ptAt = r['pt_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(r['pt_at'] as int);

      final inCooldown = ptAt != null && ptAt.millisecondsSinceEpoch >= cutoff;
      candidates.add(_PickCandidate(
        idiom: idiom,
        lastReviewAt: lastReviewAt,
        mastery: mastery,
        stage: stage,
        testedAt: ptAt,
        inCooldown: inCooldown,
      ));
      if (inCooldown) cooldownSkipped++;
    }

    // 排序：非冷却优先 → 最近学的优先 → 掌握度低的优先
    candidates.sort((a, b) {
      if (a.inCooldown != b.inCooldown) return a.inCooldown ? 1 : -1;
      final aTime = a.lastReviewAt?.millisecondsSinceEpoch ?? 0;
      final bTime = b.lastReviewAt?.millisecondsSinceEpoch ?? 0;
      if (aTime != bTime) return bTime.compareTo(aTime);
      if (a.mastery != b.mastery) return a.mastery.compareTo(b.mastery);
      return a.idiom.id.compareTo(b.idiom.id);
    });

    // 已掌握的（掌握度≥80 且阶段≥5）降到后面：学会的少考
    final mastered = candidates.where((c) => c.isMastered).toList();
    final notMastered = candidates.where((c) => !c.isMastered).toList();
    final ordered = <_PickCandidate>[...notMastered, ...mastered];

    // 取前 n 条；若冷却期导致不足，则用冷却条目补齐，保证题量
    final picked = <Idiom>[];
    var cooldownUsed = 0;
    for (final c in ordered) {
      if (picked.length >= n) break;
      if (c.inCooldown) {
        cooldownUsed++;
        continue;
      }
      picked.add(c.idiom);
    }
    if (picked.length < n) {
      for (final c in ordered) {
        if (picked.length >= n) break;
        if (picked.any((e) => e.id == c.idiom.id)) continue;
        picked.add(c.idiom);
      }
    }

    return ParentTestPick(
      picked,
      cooldownSkipped - cooldownUsed,
    );
  }

  /// 家长测试用的「超前挑战题」：从指定级别里抽孩子**还没学过**的成语。
  ///
  /// 与 [pickForParentTest] 的区别：
  /// - 抽的是没学过的条目，用于检验孩子的真实水平（家长诉求：也能考 L3/L4）；
  /// - 同样遵守 [parentTestCooldownDays] 冷却期，避免反复考同一条；
  /// - 随机抽取，让每次测试的挑战题不完全相同。
  ///
  /// 注意：挑战题**不写入 review_state** —— 孩子没学过它，
  /// 不能因为考了一次就算「已学」，否则会污染学习进度与自测统计。
  Future<List<Idiom>> pickChallengeForParentTest(
    int level,
    int n, {
    DateTime? now,
  }) async {
    if (n <= 0 || level < 1 || level > 4) return [];
    final at = now ?? DateTime.now();
    final cutoff = at
        .subtract(const Duration(days: parentTestCooldownDays))
        .millisecondsSinceEpoch;
    final rows = await _d.rawQuery(
      'SELECT i.* FROM idiom i '
      'LEFT JOIN review_state r ON r.item_id = i.id AND r.kind = ? AND r.profile_id = ? '
      'WHERE r.item_id IS NULL AND i.level = ? '
      'AND NOT EXISTS (SELECT 1 FROM parent_test pt '
      '  WHERE pt.profile_id = ? AND pt.item_id = i.id AND pt.tested_at >= ?) '
      'ORDER BY RANDOM() LIMIT ?',
      [ItemKind.idiom, profileId, level, profileId, cutoff, n],
    );
    return rows.map(Idiom.fromMap).toList();
  }

  /// 家长测试的挑战题级别：高于当前前沿级别的那些级别。
  ///
  /// 例如前沿是 L1 时返回 [2, 3, 4]，即可以拿 L2/L3/L4 里的未学条目做挑战题。
  Future<List<int>> challengeLevels() async {
    final frontier = await frontierLevel();
    if (frontier == null) return const [];
    return [for (var l = frontier + 1; l <= 4; l++) l];
  }

  /// 近义配对表：词条 → 库内互为近义的词条列表（双向一致才计入）
  Future<Map<String, List<String>>> synonymPairs() async {
    final all = await allIdioms();
    final byText = <String, Idiom>{for (final i in all) i.text: i};
    final map = <String, List<String>>{};
    for (final i in all) {
      final list = <String>[];
      for (final w in i.synonyms.split(RegExp(r'[,，、]'))) {
        final t = w.trim();
        if (t.isEmpty || t == i.text) continue;
        final other = byText[t];
        if (other == null) continue;
        final back = other.synonyms
            .split(RegExp(r'[,，、]'))
            .map((e) => e.trim())
            .contains(i.text);
        if (back) list.add(t);
      }
      if (list.isNotEmpty) map[i.text] = list;
    }
    return map;
  }

  /// 反义配对表：词条 → 人工确认的强反义词（库内存在的）
  Future<Map<String, List<String>>> antonymPairs() async {
    final all = await allIdioms();
    final texts = all.map((e) => e.text).toSet();
    final map = <String, List<String>>{};
    for (final e in kStrongAntonyms.entries) {
      for (final t in e.value) {
        if (!texts.contains(t)) continue;
        map.putIfAbsent(e.key, () => <String>[]).add(t);
        map.putIfAbsent(t, () => <String>[]).add(e.key);
      }
    }
    return map;
  }

  /// 近义词配对索引：成语 id → 库内互为近义的另一个成语 id
  /// 用于「成语连消」增加近义配对玩法。
  Future<Map<int, int>> synonymIndex() async {
    final all = await allIdioms();
    final byText = <String, int>{};
    for (final i in all) {
      byText[i.text] = i.id;
    }
    final map = <int, int>{};
    for (final i in all) {
      for (final raw in i.synonyms.split(',')) {
        final word = raw.trim();
        if (word.isEmpty || word == i.text) continue;
        final otherId = byText[word];
        if (otherId != null && otherId != i.id) {
          map[i.id] = otherId;
          break;
        }
      }
    }
    return map;
  }

  /// 已学古诗（按难度分组），用于古诗自测
  Future<Map<int, List<Poem>>> learnedPoemsByLevel() async {
    final rows = await _d.rawQuery(
      'SELECT p.* FROM poem p JOIN review_state r ON r.item_id = p.id AND r.kind = ? '
      'WHERE r.profile_id = ? AND r.reps > 0 ORDER BY p.level ASC, p.id ASC',
      [ItemKind.poem, profileId],
    );
    final map = <int, List<Poem>>{};
    for (final r in rows) {
      final p = Poem.fromMap(r);
      map.putIfAbsent(p.level, () => <Poem>[]).add(p);
    }
    return map;
  }
  // ================= 游戏与成就 =================

  Future<void> recordGame(String type, int score, int correct, int total, int? level) async {
    await _d.insert('game_record', {
      'profile_id': profileId,
      'type': type,
      'level': level,
      'score': score,
      'correct': correct,
      'total': total,
      'played_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<int> gameCount() async {
    final res = await _d.rawQuery(
        'SELECT COUNT(*) AS c FROM game_record WHERE profile_id = ?', [profileId]);
    return (res.first['c'] as int?) ?? 0;
  }

  Future<List<Map<String, Object?>>> recentGames(int limit) async {
    return _d.query('game_record',
        where: 'profile_id = ?', whereArgs: [profileId],
        orderBy: 'played_at DESC', limit: limit);
  }

  Future<List<Achievement>> refreshAchievements(DateTime now) async {
    final streak = await loadStreak();
    final learned = await learnedCount(ItemKind.idiom);
    final poems = await learnedCount(ItemKind.poem);
    final games = await gameCount();
    final unlocked = <Achievement>[];

    final progress = <String, int>{
      'streak': streak.current,
      'learned': learned,
      'poem': poems,
      'game': games,
    };

    for (final a in kAchievements) {
      final value = progress[a.kind] ?? 0;
      final rows = await _d.query('achievement',
          where: 'profile_id = ? AND code = ?', whereArgs: [profileId, a.code]);
      final before = rows.isEmpty ? 0 : (rows.first['progress'] as int?) ?? 0;
      final unlockedAt = rows.isEmpty ? null : rows.first['unlocked_at'] as int?;
      if (value >= a.target && unlockedAt == null) {
        await _d.insert('achievement', {
          'profile_id': profileId,
          'code': a.code,
          'progress': value,
          'unlocked_at': now.millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        unlocked.add(a);
      } else if (value != before) {
        await _d.insert('achievement', {
          'profile_id': profileId,
          'code': a.code,
          'progress': value,
          'unlocked_at': unlockedAt,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
    return unlocked;
  }

  Future<Map<String, Map<String, Object?>>> achievementStates() async {
    final rows = await _d.query('achievement', where: 'profile_id = ?', whereArgs: [profileId]);
    return {for (final r in rows) r['code'] as String: r};
  }

  // ================= 每日一成语 / 接龙 =================

  Future<Idiom> dailyIdiom(DateTime now) async {
    final key = dateKey(now);
    final rows = await _d.query('daily_pick',
        where: 'profile_id = ? AND date = ?', whereArgs: [profileId, key]);
    if (rows.isNotEmpty) {
      final idiom = await findIdiom(rows.first['item_id'] as int);
      if (idiom != null) return idiom;
    }
    final total = (await _d.rawQuery('SELECT COUNT(*) AS c FROM idiom')).first['c'] as int;
    final seed = now.year * 1000 + now.month * 50 + now.day;
    final offset = seed % (total == 0 ? 1 : total);
    final picked = await _d.rawQuery('SELECT * FROM idiom ORDER BY id LIMIT 1 OFFSET ?', [offset]);
    final idiom = Idiom.fromMap(picked.first);
    await _d.insert('daily_pick', {
      'profile_id': profileId,
      'date': key,
      'item_id': idiom.id,
      'kind': ItemKind.idiom,
      'grid': '',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return idiom;
  }

  Future<List<Idiom>> idiomsStartingWith(String ch, {int limit = 8}) async {
    final rows = await _d.rawQuery(
      'SELECT * FROM idiom WHERE text LIKE ? ORDER BY level ASC LIMIT ?',
      ['$ch%', limit],
    );
    return rows.map(Idiom.fromMap).toList();
  }

  Future<List<Poem>> poemsWithImagery(String word) async {
    final rows = await _d.rawQuery(
      'SELECT * FROM poem WHERE imagery LIKE ? OR lines LIKE ?',
      ['%$word%', '%$word%'],
    );
    return rows.map(Poem.fromMap).toList();
  }

  // ================= 每日自测 =================

  Future<DailyTestRecord?> testOf(DateTime day) async {
    final rows = await _d.query('daily_test',
        where: 'profile_id = ? AND date = ?', whereArgs: [profileId, dateKey(day)]);
    if (rows.isEmpty) return null;
    return DailyTestRecord.fromMap(rows.first);
  }

  Future<void> saveTest(DailyTestRecord r) async {
    await _d.insert('daily_test', {
      'profile_id': profileId,
      'date': r.date,
      'score': r.score,
      'total': r.total,
      'passed': r.passed ? 1 : 0,
      'detail': r.detail,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<DailyTestRecord>> recentTests(int days, DateTime now) async {
    final from = dateKey(now.subtract(Duration(days: days - 1)));
    final rows = await _d.query('daily_test',
        where: 'profile_id = ? AND date >= ?', whereArgs: [profileId, from],
        orderBy: 'date DESC');
    return rows.map(DailyTestRecord.fromMap).toList();
  }

  Future<Map<String, Object?>> stats(DateTime now) async {
    final tasks = await recentTasks(30, now);
    final activeDays = tasks.where((t) => t.hasActivity).length;
    final checkedDays = tasks.where((t) => t.checkedIn).length;
    final newTotal = tasks.fold<int>(0, (a, t) => a + t.newDone);
    final reviewTotal = tasks.fold<int>(0, (a, t) => a + t.reviewDone);
    final minutes = tasks.fold<int>(0, (a, t) => a + t.minutes);
    final tests = await recentTests(30, now);
    final passed = tests.where((t) => t.passed).length;
    return {
      'activeDays': activeDays,
      'checkedDays': checkedDays,
      'newTotal': newTotal,
      'reviewTotal': reviewTotal,
      'minutes': minutes,
      'learnedIdiom': await learnedCount(ItemKind.idiom),
      'learnedPoem': await learnedCount(ItemKind.poem),
      'masteredIdiom': await masteredCount(ItemKind.idiom),
      'totalIdiom': (await _d.rawQuery('SELECT COUNT(*) AS c FROM idiom')).first['c'],
      'totalPoem': (await _d.rawQuery('SELECT COUNT(*) AS c FROM poem')).first['c'],
      'streak': (await loadStreak()).current,
      'unfamiliar': await unfamiliarCount(),
      'testDays': tests.length,
      'testPassed': passed,
    };
  }
}

/// 家长测试的抽题计划
class ParentTestPick {
  ParentTestPick(this.idioms, this.cooldownSkipped);

  /// 抽中的成语
  final List<Idiom> idioms;

  /// 因处于冷却期（近期刚考过）而跳过的条目数
  final int cooldownSkipped;
}

/// 家长测试的抽题候选（带排序所需的复习状态）
class _PickCandidate {
  _PickCandidate({
    required this.idiom,
    required this.lastReviewAt,
    required this.mastery,
    required this.stage,
    required this.testedAt,
    required this.inCooldown,
  });

  final Idiom idiom;

  /// 最近一次学习/复习时间（越近越优先考）
  final DateTime? lastReviewAt;

  final int mastery;
  final int stage;

  /// 最近一次被家长测试的时间
  final DateTime? testedAt;

  /// 是否处于冷却期（近期刚考过）
  final bool inCooldown;

  /// 是否已掌握（掌握度≥80 且阶段≥5）
  bool get isMastered =>
      mastery >= Srs.masteryThreshold && stage >= Srs.masteredStage;
}