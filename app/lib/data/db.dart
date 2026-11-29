/// 本地数据库（SQLite，完全离线）。表结构对应 PRD §9.4。
///
/// v2 变更：引入「用户档案(profile)」与「生疏库(unfamiliar)」，
/// 所有学习数据按 profile_id 隔离，支持家庭内多个孩子各自记录。
library;

import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

import 'seed/loader.dart';

class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const String dbName = 'ziyou.db';
  static const int dbVersion = 2;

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
        // 升级策略：内容库与学习数据表一并重建。
        // 内容可再生（重新写入种子），保证表结构与当前版本完全一致，
        // 任何历史版本组合都能自愈；代价是旧的学习记录被清空。
        // ⚠️ 开发期策略，正式发布前必须替换为逐版本的数据迁移脚本。
        await _dropLearningTables(d);
        await d.execute('DROP TABLE IF EXISTS idiom');
        await d.execute('DROP TABLE IF EXISTS poem');
        await _createSchema(d);
        await _seedContent(d);
        await _ensureDefaultProfile(d);
      },
    );
    return AppDatabase._(database);
  }

  static Future<void> _dropLearningTables(Database d) async {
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
    batch.execute('CREATE INDEX idx_idiom_level ON idiom(level)');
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
    batch.execute('CREATE INDEX idx_review_due ON review_state(due_at)');
    batch.execute('CREATE INDEX idx_review_profile ON review_state(profile_id)');    batch.execute('CREATE TABLE IF NOT EXISTS daily_task ('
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
    await batch.commit(noResult: true);
  }

  /// 确保至少存在一个默认档案（升级场景）
  static Future<void> _ensureDefaultProfile(Database d) async {
    final count =
        (await d.rawQuery('SELECT COUNT(*) AS c FROM profile')).first['c'] as int? ??
            0;
    if (count > 0) return;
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
    await d.insert('streak_state', {'profile_id': 1});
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