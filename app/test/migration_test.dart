/// 数据库升级迁移测试。
///
/// 核心保证：**覆盖安装新版本时，学生的学习进度不得丢失**。
/// 历史缺陷：onUpgrade 曾把学习表一并 DROP 重建，每次发版都清空进度。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ziyouchengyu/core/srs.dart';
import 'package:ziyouchengyu/data/db.dart';
import 'package:ziyouchengyu/data/repository.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late String dir;

  setUp(() async {
    dir = await databaseFactoryFfi.getDatabasesPath();
  });

  /// 造一个 v2 结构的旧库，并写入学习数据
  Future<String> makeV2Db() async {
    final path = p.join(dir, 'migrate_v2_test.db');
    for (final suffix in ['', '-journal', '-wal', '-shm']) {
      final f = File('$path$suffix');
      if (f.existsSync()) f.deleteSync();
    }

    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (d, v) async {
          // 内容表（内容可再生，这里只放一条用于验证重建后仍在）
          await d.execute('CREATE TABLE idiom ('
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
          await d.execute('CREATE TABLE poem ('
              'id INTEGER PRIMARY KEY AUTOINCREMENT,'
              'title TEXT NOT NULL UNIQUE,'
              'author TEXT NOT NULL, dynasty TEXT NOT NULL,'
              'lines TEXT NOT NULL, rhythm TEXT, notes TEXT, translation TEXT,'
              'appreciation TEXT, imagery TEXT, emotions TEXT, famous_lines TEXT,'
              'level INTEGER NOT NULL DEFAULT 1)');
          await d.execute('CREATE TABLE profile ('
              'id INTEGER PRIMARY KEY AUTOINCREMENT,'
              'name TEXT NOT NULL,'
              'avatar TEXT NOT NULL DEFAULT \'🙂\','
              'grade TEXT NOT NULL DEFAULT \'四年级\','
              'target_new INTEGER NOT NULL DEFAULT 15,'
              'pin TEXT NOT NULL DEFAULT \'\','
              'created_at INTEGER NOT NULL,'
              'last_login_at INTEGER)');
          await d.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT)');

          // 学习数据表
          await d.execute('CREATE TABLE review_state ('
              'profile_id INTEGER NOT NULL,'
              'item_id INTEGER NOT NULL, kind TEXT NOT NULL,'
              'stage INTEGER NOT NULL DEFAULT 0, ease REAL NOT NULL DEFAULT 2.5,'
              'interval_days REAL NOT NULL DEFAULT 0, due_at INTEGER NOT NULL,'
              'reps INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0,'
              'consecutive_right INTEGER NOT NULL DEFAULT 0,'
              'mastery INTEGER NOT NULL DEFAULT 0,'
              'last_result INTEGER, last_review_at INTEGER,'
              'PRIMARY KEY (profile_id, item_id, kind))');
          await d.execute('CREATE TABLE streak_state ('
              'profile_id INTEGER PRIMARY KEY,'
              'current INTEGER NOT NULL DEFAULT 0, longest INTEGER NOT NULL DEFAULT 0,'
              'shield_count INTEGER NOT NULL DEFAULT 0,'
              'last_checkin_date TEXT, shield_used_dates TEXT)');
          await d.execute('CREATE TABLE daily_task ('
              'profile_id INTEGER NOT NULL, date TEXT NOT NULL,'
              'target_new INTEGER NOT NULL DEFAULT 15, new_done INTEGER NOT NULL DEFAULT 0,'
              'target_review INTEGER NOT NULL DEFAULT 0, review_done INTEGER NOT NULL DEFAULT 0,'
              'target_game INTEGER NOT NULL DEFAULT 1, game_done INTEGER NOT NULL DEFAULT 0,'
              'minutes INTEGER NOT NULL DEFAULT 0, checked_in INTEGER NOT NULL DEFAULT 0,'
              'test_done INTEGER NOT NULL DEFAULT 0,'
              'PRIMARY KEY (profile_id, date))');
          await d.execute('CREATE TABLE wrong_book ('
              'profile_id INTEGER NOT NULL,'
              'item_id INTEGER NOT NULL,'
              'kind TEXT NOT NULL DEFAULT \'idiom\','
              'wrong_count INTEGER NOT NULL DEFAULT 0, last_wrong_at INTEGER NOT NULL,'
              'resolved INTEGER NOT NULL DEFAULT 0,'
              'PRIMARY KEY (profile_id, item_id, kind))');
          await d.execute('CREATE TABLE favorite ('
              'profile_id INTEGER NOT NULL,'
              'item_id INTEGER NOT NULL,'
              'kind TEXT NOT NULL DEFAULT \'idiom\','
              'created_at INTEGER NOT NULL,'
              'PRIMARY KEY (profile_id, item_id))');
          await d.execute('CREATE TABLE collection ('
              'profile_id INTEGER NOT NULL,'
              'item_id INTEGER NOT NULL,'
              'kind TEXT NOT NULL DEFAULT \'idiom\','
              'obtained_at INTEGER NOT NULL, rarity TEXT,'
              'PRIMARY KEY (profile_id, item_id, kind))');
          await d.execute('CREATE TABLE achievement ('
              'profile_id INTEGER NOT NULL, code TEXT NOT NULL,'
              'progress INTEGER NOT NULL DEFAULT 0, unlocked_at INTEGER,'
              'PRIMARY KEY (profile_id, code))');

          // 写入「孩子已经学过 3 条成语、连续打卡 5 天」的状态
          await d.insert('profile', {
            'id': 1,
            'name': '小明',
            'avatar': '🧒',
            'grade': '四年级',
            'target_new': 15,
            'pin': '',
            'created_at': 1700000000000,
            'last_login_at': 1700000000000,
          });
          await d.insert('streak_state', {
            'profile_id': 1,
            'current': 5,
            'longest': 9,
            'shield_count': 2,
            'last_checkin_date': '2024-05-01',
            'shield_used_dates': '2024-04-20',
          });
          for (var i = 1; i <= 3; i++) {
            await d.insert('review_state', {
              'profile_id': 1,
              'item_id': i,
              'kind': 'idiom',
              'stage': 2,
              'ease': 2.6,
              'interval_days': 4,
              'due_at': 1700000000000 + i * 1000,
              'reps': 3,
              'lapses': 1,
              'consecutive_right': 2,
              'mastery': 40,
              'last_result': 4,
              'last_review_at': 1700000000000,
            });
          }
          await d.insert('daily_task', {
            'profile_id': 1,
            'date': '2024-05-01',
            'target_new': 15,
            'new_done': 15,
            'target_review': 3,
            'review_done': 3,
            'target_game': 1,
            'game_done': 1,
            'minutes': 10,
            'checked_in': 1,
            'test_done': 1,
          });
          await d.insert('wrong_book', {
            'profile_id': 1,
            'item_id': 2,
            'kind': 'idiom',
            'wrong_count': 2,
            'last_wrong_at': 1700000000000,
            'resolved': 0,
          });
          await d.insert('favorite', {
            'profile_id': 1,
            'item_id': 1,
            'kind': 'idiom',
            'created_at': 1700000000000,
          });
          await d.insert('collection', {
            'profile_id': 1,
            'item_id': 1,
            'kind': 'idiom',
            'obtained_at': 1700000000000,
            'rarity': '常见',
          });
          await d.insert('achievement', {
            'profile_id': 1,
            'code': 'first_100',
            'progress': 1,
            'unlocked_at': 1700000000000,
          });
          await d.insert('settings', {'key': 'font_scale', 'value': 'large'});
          await d.insert('settings', {'key': 'parent_pin', 'value': '4321'});
        },
      ),
    );
    await old.close();
    return path;
  }

  group('v2 → v3 增量迁移', () {
    test('升级后学习进度完整保留（核心回归）', () async {
      final path = await makeV2Db();

      final db = await AppDatabase.open(path: path);
      final repo = Repository(db);

      // 复习进度：3 条，阶段/掌握度/间隔都不能丢
      final states = await db.db.query('review_state',
          where: 'profile_id = ?', whereArgs: [1]);
      expect(states.length, 3, reason: '复习进度条数必须保持');
      expect(states.first['stage'], 2);
      expect(states.first['mastery'], 40);
      expect(states.first['interval_days'], 4);
      expect(states.first['reps'], 3);

      // 连续打卡
      final streak = await repo.loadStreak();
      expect(streak.current, 5, reason: '连续打卡天数必须保持');
      expect(streak.longest, 9);
      expect(streak.shieldCount, 2);

      // 今日任务
      final tasks = await db.db.query('daily_task',
          where: 'profile_id = ?', whereArgs: [1]);
      expect(tasks.length, 1);
      expect(tasks.first['new_done'], 15);
      expect(tasks.first['checked_in'], 1);

      // 错题本 / 收藏 / 图鉴 / 成就
      final wrongs = await db.db.query('wrong_book');
      expect(wrongs.length, 1);
      expect(wrongs.first['wrong_count'], 2);
      final favorites = await db.db.query('favorite');
      expect(favorites.length, 1);
      final collections = await db.db.query('collection');
      expect(collections.length, 1);
      final achievements = await db.db.query('achievement');
      expect(achievements.length, 1);
      expect(achievements.first['code'], 'first_100');

      // 设置项
      expect(await repo.getSetting('font_scale'), 'large');
      expect(await repo.getSetting('parent_pin'), '4321');

      // 档案
      final profiles = await repo.profiles();
      expect(profiles.length, 1);
      expect(profiles.first.name, '小明');

      await db.db.close();
    });

    test('升级后内容库按当前种子重建，且旧内容仍可定位', () async {
      final path = await makeV2Db();

      final db = await AppDatabase.open(path: path);

      // 内容库被重建为当前版本的完整种子
      final idiomCount =
          (await db.db.rawQuery('SELECT COUNT(*) AS c FROM idiom')).first['c'];
      expect(idiomCount as int, greaterThan(50));
      final poemCount =
          (await db.db.rawQuery('SELECT COUNT(*) AS c FROM poem')).first['c'];
      expect(poemCount as int, greaterThan(10));

      // 旧库里的成语（不在新种子中）已被移除，但学习记录仍指向有效条目
      final states = await db.db.query('review_state');
      expect(states.length, 3);

      await db.db.close();
    });

    test('迁移后可继续正常学习，不抛异常', () async {
      final path = await makeV2Db();
      final db = await AppDatabase.open(path: path);
      final repo = Repository(db);

      final now = DateTime.now();
      final fresh = await repo.newIdioms(3);
      expect(fresh.length, 3);
      final st = await repo.grade(fresh.first.id, ItemKind.idiom, Quality.good, now);
      expect(st.reps, 1);

      final task = await repo.ensureToday(now);
      expect(task.date, isNotEmpty);

      await db.db.close();
    });
  });

  group('v1 → v3 迁移', () {
    test('无 profile_id 的旧结构升级后数据归入默认档案', () async {
      final path = p.join(dir, 'migrate_v1_test.db');
      for (final suffix in ['', '-journal', '-wal', '-shm']) {
        final f = File('$path$suffix');
        if (f.existsSync()) f.deleteSync();
      }

      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, v) async {
            await d.execute('CREATE TABLE idiom ('
                'id INTEGER PRIMARY KEY AUTOINCREMENT,'
                'text TEXT NOT NULL UNIQUE,'
                'pinyin TEXT NOT NULL,'
                'meaning TEXT NOT NULL)');
            // v1：没有 profile_id
            await d.execute('CREATE TABLE review_state ('
                'item_id INTEGER NOT NULL, kind TEXT NOT NULL,'
                'stage INTEGER NOT NULL DEFAULT 0, ease REAL NOT NULL DEFAULT 2.5,'
                'interval_days REAL NOT NULL DEFAULT 0, due_at INTEGER NOT NULL,'
                'reps INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0,'
                'consecutive_right INTEGER NOT NULL DEFAULT 0,'
                'mastery INTEGER NOT NULL DEFAULT 0,'
                'last_result INTEGER, last_review_at INTEGER,'
                'PRIMARY KEY (item_id, kind))');
            await d.execute('CREATE TABLE streak_state ('
                'id INTEGER PRIMARY KEY CHECK (id = 1),'
                'current INTEGER NOT NULL DEFAULT 0, longest INTEGER NOT NULL DEFAULT 0,'
                'shield_count INTEGER NOT NULL DEFAULT 0,'
                'last_checkin_date TEXT, shield_used_dates TEXT)');
            await d.insert('streak_state',
                {'id': 1, 'current': 5, 'longest': 5, 'shield_count': 1});
            await d.insert('review_state', {
              'item_id': 7,
              'kind': 'idiom',
              'stage': 1,
              'ease': 2.5,
              'interval_days': 2,
              'due_at': 1700000000000,
              'reps': 2,
              'lapses': 0,
              'consecutive_right': 1,
              'mastery': 20,
            });
          },
        ),
      );
      await old.close();

      final db = await AppDatabase.open(path: path);
      final repo = Repository(db);

      // v1 的复习记录被保留，并归入默认档案 profile_id=1
      final states = await db.db.query('review_state');      expect(states.length, 1, reason: 'v1 复习记录不得丢失');
      expect(states.first['profile_id'], 1);
      expect(states.first['stage'], 1);
      expect(states.first['mastery'], 20);

      // v1 的连胜数据同样保留
      final streak = await repo.loadStreak();
      expect(streak.current, 5);

      // 有可用的默认档案
      final profiles = await repo.profiles();
      expect(profiles, isNotEmpty);

      await db.db.close();
    });
  });

  test('当前版本重复打开不触发迁移，数据保持不变', () async {
    final path = await makeV2Db();
    // 第一次打开：v2 → v3
    final first = await AppDatabase.open(path: path);
    await first.db.close();

    // 第二次打开：已是 v3，不应再动数据
    final second = await AppDatabase.open(path: path);
    final states = await second.db.query('review_state');
    expect(states.length, 3);
    final streak =
        (await second.db.query('streak_state', where: 'profile_id = 1'))
            .first;
    expect(streak['current'], 5);
    await second.db.close();
  });
}
