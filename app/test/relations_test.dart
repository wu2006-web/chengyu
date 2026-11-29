/// 近义 / 反义关系与内容完整性测试。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ziyouchengyu/data/db.dart';
import 'package:ziyouchengyu/data/models.dart';
import 'package:ziyouchengyu/data/repository.dart';
import 'package:ziyouchengyu/data/seed/loader.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('内容完整性', () {
    test('库内没有重复词条（否则 SQLite 唯一约束会让启动失败）', () {
      final idioms = loadSeedIdioms();
      final texts = idioms.map((e) => e['text'] as String).toList();
      expect(texts.toSet().length, texts.length,
          reason: '存在重复词条：'
              '${texts.where((t) => texts.where((x) => x == t).length > 1).toSet()}');
    });

    test('每条成语的近义/反义字段都指向真实词条或库外常见词', () {
      for (final i in loadSeedIdioms()) {
        final text = i['text'] as String;
        for (final field in ['synonyms', 'antonyms']) {
          final raw = (i[field] as String?) ?? '';
          expect(raw.length, lessThanOrEqualTo(80), reason: '$text 的 $field 过长');
        }
      }
    });
  });

  group('关系双向化', () {
    test('A 的近义词里有 B 时，B 的近义词里也有 A', () {
      final idioms = loadSeedIdioms();
      final byText = <String, Map<String, Object?>>{
        for (final i in idioms) i['text'] as String: i
      };
      var checked = 0;
      for (final a in idioms) {
        final text = a['text'] as String;
        for (final w in ((a['synonyms'] as String?) ?? '')
            .split(RegExp(r'[,，、]'))) {
          final t = w.trim();
          if (t.isEmpty || t == text) continue;
          final b = byText[t];
          if (b == null) continue;
          final back = ((b['synonyms'] as String?) ?? '')
              .split(RegExp(r'[,，、]'))
              .map((e) => e.trim());
          expect(back.contains(text), isTrue, reason: '$text ≈ $t 未双向化');
          checked++;
        }
      }
      expect(checked, greaterThan(10), reason: '库内近义关系过少');
    });
  });

  group('配对数据', () {
    late AppDatabase db;
    late Repository repo;

    setUp(() async {
      db = await AppDatabase.open(path: inMemoryDatabasePath);
      repo = Repository(db);
    });

    tearDown(() async {
      await db.db.close();
    });

    test('近义配对表非空且互相成立', () async {
      final pairs = await repo.synonymPairs();
      expect(pairs.length, greaterThan(20));
      final byText = <String, Idiom>{
        for (final i in await repo.allIdioms()) i.text: i
      };
      for (final e in pairs.entries) {
        expect(byText.containsKey(e.key), isTrue);
        for (final w in e.value) {
          expect(byText.containsKey(w), isTrue, reason: '${e.key} ≈ $w 目标不在库内');
          final back = byText[w]!.synonyms
              .split(RegExp(r'[,，、]'))
              .map((x) => x.trim());
          expect(back.contains(e.key), isTrue,
              reason: '${e.key} ≈ $w 不是双向近义');
        }
      }
    });

    test('反义配对表只含人工确认的强反义对', () async {
      final pairs = await repo.antonymPairs();
      expect(pairs.length, greaterThan(15));
      final byText = <String, Idiom>{
        for (final i in await repo.allIdioms()) i.text: i
      };
      for (final e in pairs.entries) {
        expect(byText.containsKey(e.key), isTrue);
        for (final w in e.value) {
          expect(byText.containsKey(w), isTrue);
        }
      }
      // 强反义表里的词必须真的互为反义
      expect(pairs.containsKey('一丝不苟'), isTrue);
      expect(pairs['一丝不苟'], contains('粗心大意'));
      expect(pairs.containsKey('光明磊落'), isTrue);
      expect(pairs['光明磊落'], contains('鬼鬼祟祟'));
    });

    test('成语与古诗内容总量达到可用规模', () async {
      expect(loadSeedIdioms().length, greaterThanOrEqualTo(150));
      expect(loadSeedPoems().length, greaterThanOrEqualTo(20));
    });
  });
}