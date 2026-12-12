/// 本地数据库（SQLite，完全离线）。表结构对应 PRD §9.4。
///
/// v2 变更：引入「用户档案(profile)」与「生疏库(unfamiliar)」，
/// 所有学习数据按 profile_id 隔离，支持家庭内多个孩子各自记录。
///
/// v3 变更：内容库与学习数据分离。
/// - 内容库（idiom/poem）由种子数据可再生，升级时整体重建；
/// - 学习数据（review_state/streak_state/...）不可再生，升级时**保留**，
///   通过逐版本迁移脚本演进，绝不 DROP。
///
/// ⚠️ 历史上 onUpgrade 曾把学习表一并 DROP 重建，导致每次发版覆盖安装
/// 都会清空孩子的学习进度。详见 [_migrateTo]。
library;

import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

import 'seed/loader.dart';

class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const String dbName = 'ziyou.db';
  static const int dbVersion = 4;

  /// 数据库文件路径（用于备份导出）
  Future<String> filePath() async {
    final dir = await getDatabasesPath();
    return p.join(dir, dbName);
  }

  /// 删除本地数据库后重新创建（用于数据损坏或升级失败时的自愈）
  static Future<void> destroy() async {
    final dir = await getDatabasesPath();
    for (final name in [dbName, '-journal', '-wal', '-shm']) {
      final f = File(p.join(dir, name));
      if (f.existsSync()) {
        try {
          f.deleteSync();
        } catch (_) {}
        }
    }
  }

  /// 打开数据库；测试可传入 [path] 使用内存库（':memory:'）。
  static Future<AppDatabase> open({String? path}) async {
    final filePath = path ?? p.join(await getDatabasesPath(), dbName);
    final database = await openDatabase(
      filePath,
      version: dbVersion,
      onConfigure: (d) async {
        await d.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (d, v) async {
        await _createSchema(d);
        await _seed(d);
      },
      onUpgrade: (d, from, to) async {
        await _migrateTo(d, from, to);
      },
    );
    return AppDatabase._(database);
  }

  /// 逐版本迁移。
  ///
  /// 原则：
  /// - **学习数据不可再生**，迁移过程中一律保留，绝不 DROP；
  /// - **内容库可再生**，升级时按当前种子重建，保证新版本的成语/古诗
  ///   与字段结构一致（旧版本的内容本就是种子的子集，重建无损）；
  /// - 迁移脚本按 `from` 分支，历史上每个版本各写一段，永远只向前走一格。
  static Future<void> _migrateTo(Database d, int from, int to) async {
    // 顺序很重要：**先迁移学习数据，再重建 schema 与内容库**。
    // 因为 _createSchema 会创建依赖 profile_id 的索引，
    // 若此时 review_state 还是 v1 结构（无 profile_id 列），建索引会失败。
    for (var v = from; v < to; v++) {
      switch (v) {
        case 1:
          await _migrateV1ToV2(d);
        case 2:
          await _migrateV2ToV3(d);
        case 3:
          await _migrateV3ToV4(d);
        default:
          // 未知版本：不做破坏性操作，保持数据原样。
          break;
      }
    }

    // 内容库处理：先补齐旧表缺失的列（老版本的 idiom 表可能没有 level 等字段），
    // 因为 _createSchema 会为 level 建索引，缺列会导致建索引失败。
    await _ensureColumns(d, 'idiom', {
      'source_quote': 'TEXT',
      'source_book': 'TEXT',
      'example1': 'TEXT',
      'example2': 'TEXT',
      'synonyms': 'TEXT',
      'antonyms': 'TEXT',
      'tone': 'TEXT',
      'scenario': 'TEXT',
      'tip': 'TEXT',
      'level': 'INTEGER NOT NULL DEFAULT 1',
      'story': 'TEXT',
      'keywords': 'TEXT',
      'person': 'TEXT',
      'theme_ids': 'TEXT',
    });
    await _ensureColumns(d, 'poem', {
      'rhythm': 'TEXT',
      'notes': 'TEXT',
      'translation': 'TEXT',
      'appreciation': 'TEXT',
      'imagery': 'TEXT',
      'emotions': 'TEXT',
      'famous_lines': 'TEXT',
      'level': 'INTEGER NOT NULL DEFAULT 1',
    });

    // 学习数据迁移完成后，学习表的结构已与当前版本对齐；
    // CREATE TABLE IF NOT EXISTS 此时只会补建缺失的表（如 v1 缺失的那些），
    // 已有表不会被改动，学习数据得以保留。
    await _createSchema(d);

    // 内容库整体重建为当前种子的内容。
    await _dropContentTables(d);
    await _createSchema(d);
    await _seedContent(d);

    await _ensureDefaultProfile(d);
  }

  /// v1 → v2：引入用户档案体系，学习数据按 profile_id 隔离。
  ///
  /// v1 的 review_state 主键是 (item_id, kind)，streak_state 用 id=1，
  /// 没有 profile_id 概念。升级时把旧数据归到默认档案（profile_id=1）。
  static Future<void> _migrateV1ToV2(Database d) async {
    // review_state：加 profile_id 列并重建主键。
    // 表可能不存在（更早的版本还没有复习表），此时跳过，
    // 缺失的表由 _createSchema 补建。
    if (await _tableExists(d, 'review_state')) {
      final rsHasProfile = await _hasColumn(d, 'review_state', 'profile_id');
      if (!rsHasProfile) {
        await d.execute('ALTER TABLE review_state ADD COLUMN profile_id INTEGER');
        await d.execute('UPDATE review_state SET profile_id = 1 '
            'WHERE profile_id IS NULL');
      }
      await _rebuildTable(
        d,
        'review_state',
        'CREATE TABLE review_state ('
            'profile_id INTEGER NOT NULL,'
            'item_id INTEGER NOT NULL, kind TEXT NOT NULL,'
            'stage INTEGER NOT NULL DEFAULT 0, ease REAL NOT NULL DEFAULT 2.5,'
            'interval_days REAL NOT NULL DEFAULT 0, due_at INTEGER NOT NULL,'
            'reps INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0,'
            'consecutive_right INTEGER NOT NULL DEFAULT 0,'
            'mastery INTEGER NOT NULL DEFAULT 0,'
            'last_result INTEGER, last_review_at INTEGER,'
            'PRIMARY KEY (profile_id, item_id, kind))',
        columns: [
          'profile_id',
          'item_id',
          'kind',
          'stage',
          'ease',
          'interval_days',
          'due_at',
          'reps',
          'lapses',
          'consecutive_right',
          'mastery',
          'last_result',
          'last_review_at',
        ],
      );
      await d.execute(
          'CREATE INDEX IF NOT EXISTS idx_review_due ON review_state(due_at)');
      await d.execute('CREATE INDEX IF NOT EXISTS '
          'idx_review_profile ON review_state(profile_id)');
    }

    // streak_state：把 id=1 的单例行转成 profile_id=1 的行。
    if (await _tableExists(d, 'streak_state')) {
      final ssHasProfile = await _hasColumn(d, 'streak_state', 'profile_id');
      if (!ssHasProfile) {
        await d.execute('ALTER TABLE streak_state ADD COLUMN profile_id INTEGER');
        await d.execute('UPDATE streak_state SET profile_id = 1 '
            'WHERE profile_id IS NULL');
      }
      await _rebuildTable(
        d,
        'streak_state',
        'CREATE TABLE streak_state ('
            'profile_id INTEGER PRIMARY KEY,'
            'current INTEGER NOT NULL DEFAULT 0, longest INTEGER NOT NULL DEFAULT 0,'
            'shield_count INTEGER NOT NULL DEFAULT 0,'
            'last_checkin_date TEXT, shield_used_dates TEXT)',
        columns: [
          'profile_id',
          'current',
          'longest',
          'shield_count',
          'last_checkin_date',
          'shield_used_dates',
        ],
      );
    }
  }

  /// v2 → v3：学习数据表结构对齐 v3（补齐可能缺失的列）。
  ///
  /// v3 不新增业务字段，但拆分内容/学习数据后，学习表的列定义需要与
  /// [_createSchema] 完全一致。这里做一次「缺列补齐」，让任何历史组合
  /// 都能安全升级，而已有数据一律保留。
  static Future<void> _migrateV2ToV3(Database d) async {
    // 学习表可能被旧版本以不同的列集合创建，逐表补齐缺失列。
    await _ensureColumns(d, 'review_state', {
      'profile_id': 'INTEGER',
      'item_id': 'INTEGER',
      'kind': 'TEXT',
      'stage': 'INTEGER NOT NULL DEFAULT 0',
      'ease': 'REAL NOT NULL DEFAULT 2.5',
      'interval_days': 'REAL NOT NULL DEFAULT 0',
      'due_at': 'INTEGER NOT NULL DEFAULT 0',
      'reps': 'INTEGER NOT NULL DEFAULT 0',
      'lapses': 'INTEGER NOT NULL DEFAULT 0',
      'consecutive_right': 'INTEGER NOT NULL DEFAULT 0',
      'mastery': 'INTEGER NOT NULL DEFAULT 0',
      'last_result': 'INTEGER',
      'last_review_at': 'INTEGER',
    });
    await _ensureColumns(d, 'streak_state', {
      'profile_id': 'INTEGER',
      'current': 'INTEGER NOT NULL DEFAULT 0',
      'longest': 'INTEGER NOT NULL DEFAULT 0',
      'shield_count': 'INTEGER NOT NULL DEFAULT 0',
      'last_checkin_date': 'TEXT',
      'shield_used_dates': 'TEXT',
    });
    await _ensureColumns(d, 'daily_task', {
      'profile_id': 'INTEGER',
      'date': 'TEXT',
      'target_new': 'INTEGER NOT NULL DEFAULT 15',
      'new_done': 'INTEGER NOT NULL DEFAULT 0',
      'target_review': 'INTEGER NOT NULL DEFAULT 0',
      'review_done': 'INTEGER NOT NULL DEFAULT 0',
      'target_game': 'INTEGER NOT NULL DEFAULT 1',
      'game_done': 'INTEGER NOT NULL DEFAULT 0',
      'minutes': 'INTEGER NOT NULL DEFAULT 0',
      'checked_in': 'INTEGER NOT NULL DEFAULT 0',
      'test_done': 'INTEGER NOT NULL DEFAULT 0',
    });
    await _ensureColumns(d, 'wrong_book', {
      'profile_id': 'INTEGER',
      'item_id': 'INTEGER',
      'kind': 'TEXT',
      'wrong_count': 'INTEGER NOT NULL DEFAULT 0',
      'last_wrong_at': 'INTEGER NOT NULL DEFAULT 0',
      'resolved': 'INTEGER NOT NULL DEFAULT 0',
    });
    await _ensureColumns(d, 'favorite', {
      'profile_id': 'INTEGER',
      'item_id': 'INTEGER',
      'kind': 'TEXT',
      'created_at': 'INTEGER NOT NULL DEFAULT 0',
    });
    await _ensureColumns(d, 'collection', {
      'profile_id': 'INTEGER',
      'item_id': 'INTEGER',
      'kind': 'TEXT',
      'obtained_at': 'INTEGER NOT NULL DEFAULT 0',
      'rarity': 'TEXT',
    });
    await _ensureColumns(d, 'unfamiliar', {
      'profile_id': 'INTEGER',
      'item_id': 'INTEGER',
      'kind': 'TEXT',
      'source': 'TEXT',
      'wrong_count': 'INTEGER NOT NULL DEFAULT 1',
      'streak_right': 'INTEGER NOT NULL DEFAULT 0',
      'added_at': 'INTEGER NOT NULL DEFAULT 0',
      'cleared_at': 'INTEGER',
    });
    await _ensureColumns(d, 'daily_test', {
      'profile_id': 'INTEGER',
      'date': 'TEXT',
      'score': 'INTEGER NOT NULL DEFAULT 0',
      'total': 'INTEGER NOT NULL DEFAULT 0',
      'passed': 'INTEGER NOT NULL DEFAULT 0',
      'detail': 'TEXT',
      'created_at': 'INTEGER NOT NULL DEFAULT 0',
    });
    await _ensureColumns(d, 'achievement', {
      'profile_id': 'INTEGER',
      'code': 'TEXT',
      'progress': 'INTEGER NOT NULL DEFAULT 0',
      'unlocked_at': 'INTEGER',
    });
  }

  /// v3 → v4：新增家长测试作答记录表。
  ///
  /// 该表只增不删，不影响任何已有学习数据。
  static Future<void> _migrateV3ToV4(Database d) async {
    await d.execute('CREATE TABLE IF NOT EXISTS parent_test ('
        'profile_id INTEGER NOT NULL,'
        'item_id INTEGER NOT NULL,'
        'level INTEGER NOT NULL,'
        'correct INTEGER NOT NULL DEFAULT 0,'
        'tested_at INTEGER NOT NULL,'
        'PRIMARY KEY (profile_id, item_id))');
  }

  /// 判断表是否存在
  static Future<bool> _tableExists(Database d, String table) async {
    final rows = await d.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name = ?",
      [table],
    );
    return rows.isNotEmpty;
  }

  /// 判断表是否已有某列
  static Future<bool> _hasColumn(Database d, String table, String column) async {
    final rows = await d.rawQuery('PRAGMA table_info($table)');
    return rows.any((r) => r['name'] == column);
  }

  /// 补齐表中缺失的列（已存在则跳过）。
  ///
  /// 表本身可能不存在（旧版本没有这张表），此时跳过 ——
  /// 缺失的表由 [_createSchema] 用 CREATE TABLE IF NOT EXISTS 补建。
  static Future<void> _ensureColumns(
    Database d,
    String table,
    Map<String, String> definitions,
  ) async {
    final info = await d.rawQuery('PRAGMA table_info($table)');
    if (info.isEmpty) return; // 表不存在，跳过
    final existing = info.map((r) => r['name'] as String).toSet();
    for (final entry in definitions.entries) {
      if (!existing.contains(entry.key)) {
        await d.execute('ALTER TABLE $table ADD COLUMN ${entry.key} ${entry.value}');
      }
    }
  }

  /// 用新定义重建表，同时保留指定列的数据。
  ///
  /// 只保留 [columns] 中**新旧表都有**的列，避免从旧表 SELECT 不存在的字段。
  static Future<void> _rebuildTable(
    Database d,
    String table,
    String createSql, {
    required List<String> columns,
  }) async {
    final old = await d.rawQuery('PRAGMA table_info($table)');
    if (old.isEmpty) {
      // 表不存在，直接按新定义建。
      await d.execute(createSql);
      return;
    }
    final oldColumns = old.map((r) => r['name'] as String).toSet();
    final keep = columns.where(oldColumns.contains).toList();
    final tmp = '${table}_migrate_tmp';
    await d.execute('DROP TABLE IF EXISTS $tmp');
    // createSql 形如 "CREATE TABLE review_state (...)"，
    // 替换表名后建临时表，拷数据，再换回原表名。
    final tmpSql = createSql.replaceFirst(
      RegExp(r'CREATE TABLE\s+\w+'),
      'CREATE TABLE $tmp',
    );
    await d.execute(tmpSql);
    if (keep.isNotEmpty) {
      final list = keep.map((c) => '"$c"').join(', ');
      await d.execute('INSERT INTO $tmp ($list) SELECT $list FROM $table');
    }
    await d.execute('DROP TABLE $table');
    await d.execute('ALTER TABLE $tmp RENAME TO $table');
  }

  /// 删除内容表（可由种子再生，升级时可安全重建）。
  ///
  /// 学习数据表绝不在此列——它们不可再生。
  ///
  /// 同时删掉内容表上的索引：旧版本的内容表可能字段不全
  /// （例如缺 level 列），残留索引会导致重建后的建索引语句失败。
  static Future<void> _dropContentTables(Database d) async {
    await d.execute('DROP INDEX IF EXISTS idx_idiom_level');
    for (final t in ['idiom', 'poem']) {
      await d.execute('DROP TABLE IF EXISTS $t');
    }
  }

  static Future<void> _createSchema(Database d) async {
    final batch = d.batch();
    // 档案表
    batch.execute('CREATE TABLE IF NOT EXISTS profile ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT,'
        'name TEXT NOT NULL,'
        'avatar TEXT NOT NULL DEFAULT \'🙂\','
        'grade TEXT NOT NULL DEFAULT \'四年级\','
        'target_new INTEGER NOT NULL DEFAULT 15,'
        'pin TEXT NOT NULL DEFAULT \'\','
        'created_at INTEGER NOT NULL,'
        'last_login_at INTEGER)');
    // 内容表（全局共享）
    batch.execute('CREATE TABLE IF NOT EXISTS idiom ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT,'
        'text TEXT NOT NULL UNIQUE,'
        'pinyin TEXT NOT NULL,'
        'meaning TEXT NOT NULL,'
        'source_quote TEXT, source_book TEXT,'
        'example1 TEXT, example2 TEXT,'
        'synonyms TEXT, antonyms TEXT,'
        'tone TEXT, scenario TEXT, tip TEXT,'
        'level INTEGER NOT NULL DEFAULT 1,'
        'story TEXT, keywords TEXT, person TEXT, theme_ids TEXT)');
    batch.execute('CREATE INDEX IF NOT EXISTS idx_idiom_level ON idiom(level)');
    batch.execute('CREATE TABLE IF NOT EXISTS poem ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT,'
        'title TEXT NOT NULL UNIQUE,'
        'author TEXT NOT NULL, dynasty TEXT NOT NULL,'
        'lines TEXT NOT NULL, rhythm TEXT, notes TEXT, translation TEXT,'
        'appreciation TEXT, imagery TEXT, emotions TEXT, famous_lines TEXT,'
        'level INTEGER NOT NULL DEFAULT 1)');
    // 学习数据表（按 profile 隔离）
    batch.execute('CREATE TABLE IF NOT EXISTS review_state ('
        'profile_id INTEGER NOT NULL,'
        'item_id INTEGER NOT NULL, kind TEXT NOT NULL,'
        'stage INTEGER NOT NULL DEFAULT 0, ease REAL NOT NULL DEFAULT 2.5,'
        'interval_days REAL NOT NULL DEFAULT 0, due_at INTEGER NOT NULL,'
        'reps INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0,'
        'consecutive_right INTEGER NOT NULL DEFAULT 0,'
        'mastery INTEGER NOT NULL DEFAULT 0,'
        'last_result INTEGER, last_review_at INTEGER,'
        'PRIMARY KEY (profile_id, item_id, kind))');
    batch.execute('CREATE INDEX IF NOT EXISTS idx_review_due ON review_state(due_at)');
    batch.execute('CREATE INDEX IF NOT EXISTS idx_review_profile ON review_state(profile_id)');
    batch.execute('CREATE TABLE IF NOT EXISTS daily_task ('
        'profile_id INTEGER NOT NULL, date TEXT NOT NULL,'
        'target_new INTEGER NOT NULL DEFAULT 15, new_done INTEGER NOT NULL DEFAULT 0,'
        'target_review INTEGER NOT NULL DEFAULT 0, review_done INTEGER NOT NULL DEFAULT 0,'
        'target_game INTEGER NOT NULL DEFAULT 1, game_done INTEGER NOT NULL DEFAULT 0,'
        'minutes INTEGER NOT NULL DEFAULT 0, checked_in INTEGER NOT NULL DEFAULT 0,'
        'test_done INTEGER NOT NULL DEFAULT 0,'
        'PRIMARY KEY (profile_id, date))');
    batch.execute('CREATE TABLE IF NOT EXISTS streak_state ('
        'profile_id INTEGER PRIMARY KEY,'
        'current INTEGER NOT NULL DEFAULT 0, longest INTEGER NOT NULL DEFAULT 0,'
        'shield_count INTEGER NOT NULL DEFAULT 0,'
        'last_checkin_date TEXT, shield_used_dates TEXT)');
    batch.execute('CREATE TABLE IF NOT EXISTS daily_pick ('
        'profile_id INTEGER NOT NULL, date TEXT NOT NULL, item_id INTEGER NOT NULL,'
        'kind TEXT NOT NULL DEFAULT \'idiom\', grid TEXT,'
        'shared INTEGER NOT NULL DEFAULT 0,'
        'PRIMARY KEY (profile_id, date))');
    batch.execute('CREATE TABLE IF NOT EXISTS wrong_book ('
        'profile_id INTEGER NOT NULL,'
        'item_id INTEGER NOT NULL, kind TEXT NOT NULL DEFAULT \'idiom\','
        'wrong_count INTEGER NOT NULL DEFAULT 0, last_wrong_at INTEGER NOT NULL,'
        'resolved INTEGER NOT NULL DEFAULT 0,'
        'PRIMARY KEY (profile_id, item_id, kind))');
    batch.execute('CREATE TABLE IF NOT EXISTS favorite ('
        'profile_id INTEGER NOT NULL,'
        'item_id INTEGER NOT NULL, kind TEXT NOT NULL DEFAULT \'idiom\','
        'created_at INTEGER NOT NULL,'
        'PRIMARY KEY (profile_id, item_id))');
    batch.execute('CREATE TABLE IF NOT EXISTS game_record ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT, profile_id INTEGER NOT NULL,'
        'type TEXT NOT NULL, level INTEGER,'
        'score INTEGER NOT NULL DEFAULT 0, correct INTEGER NOT NULL DEFAULT 0,'
        'total INTEGER NOT NULL DEFAULT 0, played_at INTEGER NOT NULL)');
    batch.execute('CREATE TABLE IF NOT EXISTS achievement ('
        'profile_id INTEGER NOT NULL, code TEXT NOT NULL,'
        'progress INTEGER NOT NULL DEFAULT 0, unlocked_at INTEGER,'
        'PRIMARY KEY (profile_id, code))');
    batch.execute('CREATE TABLE IF NOT EXISTS collection ('
        'profile_id INTEGER NOT NULL,'
        'item_id INTEGER NOT NULL, kind TEXT NOT NULL DEFAULT \'idiom\','
        'obtained_at INTEGER NOT NULL, rarity TEXT,'
        'PRIMARY KEY (profile_id, item_id, kind))');
    // 生疏库：自测不及格或复习出错的条目
    batch.execute('CREATE TABLE IF NOT EXISTS unfamiliar ('
        'profile_id INTEGER NOT NULL,'
        'item_id INTEGER NOT NULL, kind TEXT NOT NULL DEFAULT \'idiom\','
        'source TEXT NOT NULL DEFAULT \'test\','
        'wrong_count INTEGER NOT NULL DEFAULT 1,'
        'streak_right INTEGER NOT NULL DEFAULT 0,'
        'added_at INTEGER NOT NULL, cleared_at INTEGER,'
        'PRIMARY KEY (profile_id, item_id, kind))');
    // 每日自测记录
    batch.execute('CREATE TABLE IF NOT EXISTS daily_test ('
        'profile_id INTEGER NOT NULL, date TEXT NOT NULL,'
        'score INTEGER NOT NULL, total INTEGER NOT NULL,'
        'passed INTEGER NOT NULL, detail TEXT,'
        'created_at INTEGER NOT NULL,'
        'PRIMARY KEY (profile_id, date))');
    batch.execute('CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT)');
    // 家长「学习成果测试」的作答记录
    // 用于抽题策略：近期考过的进入冷却期，掌握得好的降低再考权重。
    batch.execute('CREATE TABLE IF NOT EXISTS parent_test ('
        'profile_id INTEGER NOT NULL,'
        'item_id INTEGER NOT NULL,'
        'level INTEGER NOT NULL,'
        'correct INTEGER NOT NULL DEFAULT 0,'
        'tested_at INTEGER NOT NULL,'
        'PRIMARY KEY (profile_id, item_id))');
    await batch.commit(noResult: true);
  }

  /// 确保至少存在一个默认档案（升级场景）
  static Future<void> _ensureDefaultProfile(Database d) async {
    final count =
        (await d.rawQuery('SELECT COUNT(*) AS c FROM profile')).first['c'] as int? ??
            0;
    if (count == 0) {
      final now = DateTime.now().millisecondsSinceEpoch;
      await d.insert('profile', {
        'id': 1,
        'name': '小朋友',
        'avatar': '🧒',
        'grade': '四年级',
        'target_new': 15,
        'pin': '',
        'created_at': now,
        'last_login_at': now,
      });
    }
    // 连胜行按档案补齐。
    // ⚠️ 必须幂等：v1 迁移后 streak_state 已有 profile_id=1 的行，
    // 而 profile 表可能还是空的（v1 没有档案概念），
    // 无条件插入会撞 UNIQUE 约束导致启动失败。
    final profiles = await d.rawQuery('SELECT id FROM profile');
    for (final row in profiles) {
      final id = row['id'] as int;
      final has = (await d.rawQuery(
        'SELECT COUNT(*) AS c FROM streak_state WHERE profile_id = ?',
        [id],
      ))
          .first['c'] as int? ??
          0;
      if (has == 0) {
        await d.insert('streak_state', {'profile_id': id});
      }
    }
  }

  /// 首次启动写入种子内容与默认档案
  static Future<void> _seed(Database d) async {
    await _seedContent(d);
    await _ensureDefaultProfile(d);
  }

  /// 写入成语与古诗内容库
  static Future<void> _seedContent(Database d) async {
    final batch = d.batch();
    for (final row in loadSeedIdioms()) {
      batch.insert('idiom', {
        'text': row['text'],
        'pinyin': row['pinyin'],
        'meaning': row['meaning'],
        'source_quote': row['source_quote'],
        'source_book': row['source_book'],
        'example1': row['example1'],
        'example2': row['example2'],
        'synonyms': row['synonyms'],
        'antonyms': row['antonyms'],
        'tone': row['tone'],
        'scenario': row['scenario'],
        'tip': row['tip'],
        'level': row['level'],
        'story': row['story'],
        'keywords': row['keywords'],
        'person': row['person'],
        'theme_ids': row['theme_ids'],
      });
    }
    for (final row in loadSeedPoems()) {
      batch.insert('poem', {
        'title': row['title'],
        'author': row['author'],
        'dynasty': row['dynasty'],
        'lines': row['lines'],
        'rhythm': row['rhythm'],
        'notes': row['notes'],
        'translation': row['translation'],
        'appreciation': row['appreciation'],
        'imagery': row['imagery'],
        'emotions': row['emotions'],
        'famous_lines': row['famous_lines'],
        'level': row['level'],
      });
    }
    await batch.commit(noResult: true);
  }
}