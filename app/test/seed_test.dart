/// 种子内容完整性测试：字段完整、无重复、拼音与字数一致、校验器通过。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:ziyouchengyu/core/validate.dart';
import 'package:ziyouchengyu/data/seed/loader.dart';

void main() {
  final idioms = loadSeedIdioms();
  final poems = loadSeedPoems();

  test('成语数量达到可用规模', () {
    expect(idioms.length, greaterThanOrEqualTo(60));
  });

  test('成语无重复词条', () {
    final texts = idioms.map((e) => e['text'] as String).toList();
    expect(texts.toSet().length, texts.length);
  });

  test('每条成语字段完整（释义/例句/故事/出处）', () {
    for (final i in idioms) {
      final text = i['text'] as String;
      expect(i['meaning'], isNotEmpty, reason: '$text 缺少释义');
      expect((i['meaning'] as String).length, lessThanOrEqualTo(40),
          reason: '$text 释义过长');
      expect(i['example1'], isNotEmpty, reason: '$text 缺少例句');
      expect(i['story'], isNotEmpty, reason: '$text 缺少记忆故事');
      expect(i['source_quote'], isNotEmpty, reason: '$text 缺少出处');
      expect(i['keywords'], isNotEmpty, reason: '$text 缺少画面关键词');
    }
  });

  test('拼音音节数与字数一致', () {
    for (final i in idioms) {
      final text = i['text'] as String;
      final pinyin = i['pinyin'] as String;
      final syllables = pinyin.split(' ').where((e) => e.isNotEmpty).length;
      expect(syllables, text.length, reason: '$text 拼音音节数不匹配');
    }
  });

  test('难度与色彩取值合法', () {
    for (final i in idioms) {
      final level = i['level'] as int;
      expect(level, inInclusiveRange(1, 4));
      expect(DataValidator.validTones.contains(i['tone']), isTrue,
          reason: '${i['text']} 色彩字段非法');
    }
  });

  test('校验器对种子数据无错误', () {
    final report = DataValidator.validateIdioms(idioms);
    expect(report.errors, isEmpty, reason: report.summary);
    expect(report.checked, idioms.length);
  });

  test('古诗字段完整且通过校验', () {
    for (final p in poems) {
      expect(p['title'], isNotEmpty);
      expect(p['author'], isNotEmpty);
      expect(p['dynasty'], isNotEmpty);
      expect((p['lines'] as String).isNotEmpty, isTrue);
      expect(p['translation'], isNotEmpty);
    }
    final report = DataValidator.validatePoems(poems);
    expect(report.errors, isEmpty, reason: report.summary);
  });

  test('古诗无重复标题', () {
    final titles = poems.map((e) => e['title'] as String).toList();
    expect(titles.toSet().length, titles.length);
  });

  test('难度分层覆盖 L1-L4', () {
    final levels = idioms.map((e) => e['level'] as int).toSet();
    expect(levels.contains(1), isTrue);
    expect(levels.contains(2), isTrue);
    expect(levels.contains(3), isTrue);
    expect(levels.contains(4), isTrue);
  });

  test('主题标签均为已定义主题', () {
    const valid = {
      'study', 'quality', 'animal', 'person', 'number', 'color',
      'place', 'action', 'behavior', 'emotion', 'nature', 'festival',
    };
    for (final i in idioms) {
      final themes = ((i['theme_ids'] as String?) ?? '').split(',');
      for (final t in themes) {
        if (t.isEmpty) continue;
        expect(valid.contains(t), isTrue, reason: '${i['text']} 主题 $t 未定义');
      }
    }
  });
}