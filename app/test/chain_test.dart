import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziyouchengyu/core/chain.dart';
import 'package:ziyouchengyu/data/models.dart';

Idiom mk(String text, {int level = 2}) => Idiom(
      id: text.hashCode,
      text: text,
      pinyin: 'yī xīn yī yì',
      meaning: '$text 的释义',
      sourceQuote: '',
      sourceBook: '',
      example1: '',
      example2: '',
      synonyms: '',
      antonyms: '',
      tone: '中性',
      scenario: '',
      tip: '',
      level: level,
      story: '',
      keywords: '',
      person: '',
      themeIds: const [],
    );

void main() {
  final pool = <Idiom>[
    mk('一心一意'),
    mk('意气风发'),
    mk('发扬光大'),
    mk('大器晚成'),
    mk('成千上万'),
    mk('万象更新'),
    mk('新陈代谢'),
    mk('三心二意', level: 3),
    mk('一鸣惊人'),
  ];

  group('接龙索引', () {
    test('只收录四字成语', () {
      final idx = buildChainIndex([...pool, mk('一心')]);
      expect(idx.containsKey('yi'), isTrue);
      expect(idx['yi']!.any((e) => e.text == '一心'), isFalse);
    });

    test('按首字读音归组（同音不同字也同组）', () {
      final idx = buildChainIndex(pool);
      // 「一」「意」都读 yi → 同一组
      expect(idx['yi']!.map((e) => e.text),
          containsAll(['一心一意', '一鸣惊人', '意气风发']));
      // 读音不同的字分到不同组
      expect(idx.containsKey('fa'), isTrue);
      expect(idx['fa']!.map((e) => e.text), contains('发扬光大'));
    });

    test('pinyinKey 去掉声调', () {
      expect(pinyinKey('意'), 'yi');
      expect(pinyinKey('发'), 'fa');
    });
  });

  group('末字与拼音', () {
    test('末字取最后一个字', () {
      expect(chainTail(mk('一心一意')), '意');
      expect(chainTail(mk('发扬光大')), '大');
    });

    test('单字拼音带声调且非空', () {
      expect(charPinyin('意'), isNotEmpty);
      expect(charPinyin('意'), 'yì');
    });
  });

  group('接龙起点与死路', () {
    test('末字无后继的成语不能作起点', () {
      final idx = buildChainIndex(pool);
      final starters = chainStarters(pool, idx);
      expect(starters.map((e) => e.text), contains('一心一意'));
      // 「新陈代谢」末字谢，无后继 → 不应是起点
      expect(starters.map((e) => e.text), isNot(contains('新陈代谢')));
    });

    test('末字无后继时 pickChainNext 返回 null', () {
      final idx = buildChainIndex(pool);
      expect(pickChainNext(mk('新陈代谢'), idx, Random(1)), isNull);
    });

    test('能接上：后一条首音等于前一条末字读音', () {
      final idx = buildChainIndex(pool);
      final next = pickChainNext(mk('一心一意'), idx, Random(7));
      expect(next, isNotNull);
      expect(pinyinKey(next!.text.substring(0, 1)), chainKey(mk('一心一意')));
    });
  });

  group('出题', () {
    test('正确项首音等于目标音', () {
      final idx = buildChainIndex(pool);
      final q = buildChainQuestion(
        base: mk('一心一意'),
        index: idx,
        pool: pool,
        rng: Random(3),
      );
      expect(q, isNotNull);
      expect(q!.targetChar, '意');
      expect(pinyinKey(q.answer.text.substring(0, 1)), chainKey(q.base));
      expect(q.options[q.answerIndex].text, q.answer.text);
    });

    test('有且仅有一个选项首音等于目标音（谐音接龙下无多解）', () {
      final idx = buildChainIndex(pool);
      for (var seed = 0; seed < 60; seed++) {
        final q = buildChainQuestion(
          base: mk('一心一意'),
          index: idx,
          pool: pool,
          rng: Random(seed),
        );
        if (q == null) continue;
        final hits = q.options
            .where((e) => pinyinKey(e.text.substring(0, 1)) == chainKey(q.base));
        expect(hits.length, 1, reason: 'seed=$seed 出现了多个可接选项');
      }
    });

    test('选项互不重复', () {
      final idx = buildChainIndex(pool);
      for (var seed = 0; seed < 40; seed++) {
        final q = buildChainQuestion(
          base: mk('一心一意'),
          index: idx,
          pool: pool,
          rng: Random(seed),
        );
        if (q == null) continue;
        final texts = q.options.map((e) => e.text).toList();
        expect(texts.toSet().length, texts.length);
      }
    });

    test('死路返回 null', () {
      final idx = buildChainIndex(pool);
      final q = buildChainQuestion(
        base: mk('新陈代谢'),
        index: idx,
        pool: pool,
        rng: Random(2),
      );
      expect(q, isNull);
    });
  });

  group('难度过滤', () {
    test('简单难度只留 L1-L2', () {
      final f = filterByLevel(pool, ChainDifficulty.easy);
      expect(f.every((e) => e.level <= 2), isTrue);
      expect(f.map((e) => e.text), isNot(contains('三心二意')));
    });

    test('挑战难度保留全部', () {
      expect(filterByLevel(pool, ChainDifficulty.hard).length, pool.length);
    });
  });
}