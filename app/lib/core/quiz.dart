/// 出题引擎：根据成语/古诗生成练习题（纯 Dart，可单测）。
library;

import 'dart:math';

import '../data/models.dart';

/// 题型
enum QuestionType {
  meaningToWord,
  missingChar,
  pinyinToWord,
  arrange,
  listenToMeaning,
  dictation,
  poemFill,
  poemListen,

  /// 近义选词：哪个成语与题干意思最接近
  synonymMatch,

  /// 反义选词：哪个成语与题干意思最相反
  antonymMatch,

  /// 例句填空：把句子补充完整
  exampleFill,
}

extension QuestionTypeLabel on QuestionType {
  String get label => const {
        QuestionType.meaningToWord: '看义选词',
        QuestionType.missingChar: '缺字填空',
        QuestionType.pinyinToWord: '拼音选词',
        QuestionType.arrange: '排序成句',
        QuestionType.listenToMeaning: '听音识义',
        QuestionType.dictation: '默写成语',
        QuestionType.poemFill: '诗句填空',
        QuestionType.poemListen: '听写诗句',
        QuestionType.synonymMatch: '近义选词',
        QuestionType.antonymMatch: '反义选词',
        QuestionType.exampleFill: '例句填空',
      }[this]!;

  /// 是否需要文本输入（而非选项）
  bool get isInput => this == QuestionType.dictation;
}

/// 题目
class Question {
  const Question({
    required this.type,
    required this.prompt,
    this.options = const [],
    this.answerIndex = 0,
    this.chars = const [],
    this.answerText = '',
    this.hint = '',
    this.blankIndex = -1,
  });

  final QuestionType type;
  final String prompt;
  final List<String> options;
  final int answerIndex;
  final List<String> chars;
  final String answerText;
  final String hint;
  final int blankIndex;

  String get answer => options.isEmpty ? answerText : options[answerIndex];
}

/// 出题器
class QuizBuilder {
  /// 为成语生成题目
  static Question buildIdiom({
    required QuestionType type,
    required Idiom idiom,
    required List<Idiom> pool,
    List<String> relatedWords = const [],
    Random? random,
  }) {
    final rng = random ?? Random();
    switch (type) {
      case QuestionType.meaningToWord:
        final opts = _options(idiom.text, pool, rng, (e) => e.text);
        return Question(
          type: type,
          prompt: idiom.meaning,
          options: opts,
          answerIndex: opts.indexOf(idiom.text),
          hint: idiom.keywords,
        );
      case QuestionType.synonymMatch:
      case QuestionType.antonymMatch:
        // 没有配对词就不出关系题，退回「看义选词」
        if (relatedWords.isEmpty) {
          final opts0 = _options(idiom.text, pool, rng, (e) => e.text);
          return Question(
            type: QuestionType.meaningToWord,
            prompt: idiom.meaning,
            options: opts0,
            answerIndex: opts0.indexOf(idiom.text),
            hint: idiom.keywords,
          );
        }
        final rel = relatedWords[rng.nextInt(relatedWords.length)];
        final opts = _options(rel, pool, rng, (e) => e.text);
        final isSyn = type == QuestionType.synonymMatch;
        return Question(
          type: type,
          prompt: isSyn
              ? '下面哪个成语和「${idiom.text}」意思最接近？'
              : '下面哪个成语和「${idiom.text}」意思最相反？',
          options: opts,
          answerIndex: opts.indexOf(rel),
          hint: idiom.meaning,
        );
      case QuestionType.exampleFill:
        // 例句里没有该成语就挖不了空，退回「看义选词」
        final sentence = idiom.example1.contains(idiom.text)
            ? idiom.example1
            : (idiom.example2.contains(idiom.text) ? idiom.example2 : '');
        if (sentence.isEmpty) {
          final opts0 = _options(idiom.text, pool, rng, (e) => e.text);
          return Question(
            type: QuestionType.meaningToWord,
            prompt: idiom.meaning,
            options: opts0,
            answerIndex: opts0.indexOf(idiom.text),
            hint: idiom.keywords,
          );
        }
        final blanked = sentence.replaceAll(idiom.text, '（　　）');
        final opts = _options(idiom.text, pool, rng, (e) => e.text);
        return Question(
          type: type,
          prompt: '把句子补充完整：\n$blanked',
          options: opts,
          answerIndex: opts.indexOf(idiom.text),
          hint: idiom.meaning,
        );
      case QuestionType.pinyinToWord:
        final opts = _options(idiom.text, pool, rng, (e) => e.text);
        return Question(
          type: type,
          prompt: idiom.pinyin,
          options: opts,
          answerIndex: opts.indexOf(idiom.text),
          hint: idiom.meaning,
        );
      case QuestionType.listenToMeaning:
        final opts = _options(idiom.text, pool, rng, (e) => e.text);
        return Question(
          type: type,
          prompt: '听一听，选出对应的成语',
          options: opts,
          answerIndex: opts.indexOf(idiom.text),
          hint: idiom.meaning,
        );
      case QuestionType.missingChar:
        final chars = idiom.text.split('');
        final index = rng.nextInt(chars.length);
        final correct = chars[index];
        // 干扰项取自其他成语的字，且避开本成语其余用字，
        // 否则会出现「选哪个字都像」的无解局面。
        final used = chars.toSet()..remove(correct);
        final distractors = <String>{};
        var guard = 0;
        while (distractors.length < 3 && guard < 200) {
          guard++;
          final cand = pool[rng.nextInt(pool.length)];
          if (cand.text == idiom.text) continue;
          final cands = cand.text.split('');
          final c = cands[rng.nextInt(cands.length)];
          if (c == correct || used.contains(c) || distractors.contains(c)) continue;
          distractors.add(c);
        }
        // 兜底：词库过小时用常见字补齐，保证题目始终成立
        const fallback = ['一', '不', '人', '心', '山', '水', '天', '地', '日', '月'];
        for (final f in fallback) {
          if (distractors.length >= 3) break;
          if (f == correct || used.contains(f) || distractors.contains(f)) continue;
          distractors.add(f);
        }
        final opts = <String>[correct, ...distractors]..shuffle(rng);
        // 题干必须给出「挖掉一字的成语」，释义只作提示——
        // 只给释义却让人填一个字，是无解的题。
        final blanked = <String>[];
        for (var i = 0; i < chars.length; i++) {
          blanked.add(i == index ? '（　）' : chars[i]);
        }
        return Question(
          type: type,
          prompt: '${blanked.join()}\n${idiom.meaning}',
          options: opts,
          answerIndex: opts.indexOf(correct),
          answerText: correct,
          chars: chars,
          blankIndex: index,
          hint: idiom.meaning,
        );
      case QuestionType.arrange:
        final chars = idiom.text.split('')..shuffle(rng);
        return Question(
          type: type,
          prompt: idiom.meaning,
          chars: chars,
          answerText: idiom.text,
          hint: idiom.keywords,
        );
      case QuestionType.dictation:
        return Question(
          type: type,
          prompt: idiom.meaning,
          answerText: idiom.text,
          hint: idiom.pinyin,
        );
      default:
        return Question(type: type, prompt: idiom.text, answerText: idiom.text);
    }
  }

  /// 为古诗生成题目
  static Question buildPoem({
    required QuestionType type,
    required Poem poem,
    required List<Poem> pool,
    Random? random,
  }) {
    final rng = random ?? Random();
    if (poem.lines.isEmpty) {
      return Question(type: type, prompt: poem.title, answerText: '');
    }
    switch (type) {
      case QuestionType.poemFill:
        final index = rng.nextInt(poem.lines.length);
        final line = poem.lines[index];
        final chars = line.split('');
        if (chars.length < 2) {
          return Question(type: type, prompt: poem.title, answerText: line, blankIndex: index);
        }
        final cut = rng.nextInt(chars.length - 1);
        final answer = chars[cut];
        final distractors = <String>{};
        var guard = 0;
        while (distractors.length < 3 && guard < 100) {
          guard++;
          final c = chars[rng.nextInt(chars.length)];
          if (c == answer || distractors.contains(c)) continue;
          distractors.add(c);
        }
        final opts = <String>[answer, ...distractors]..shuffle(rng);
        return Question(
          type: type,
          prompt: poem.lines[index].replaceRange(cut, cut + 1, '＿'),
          options: opts,
          answerIndex: opts.indexOf(answer),
          answerText: answer,
          blankIndex: index,
          hint: '第 ${index + 1} 句',
        );      case QuestionType.poemListen:
        final index = rng.nextInt(poem.lines.length);
        final answer = poem.lines[index];
        final distractors = <String>{};
        var guard = 0;
        while (distractors.length < 3 && guard < 100) {
          guard++;
          final other = pool[rng.nextInt(pool.length)];
          if (other.lines.isEmpty || other.title == poem.title) continue;
          final c = other.lines[rng.nextInt(other.lines.length)];
          if (c == answer || distractors.contains(c)) continue;
          distractors.add(c);
        }
        final opts = <String>[answer, ...distractors]..shuffle(rng);
        return Question(
          type: type,
          prompt: '听一听，填出这一句（${poem.title}）',
          options: opts,
          answerIndex: opts.indexOf(answer),
          answerText: answer,
          hint: poem.author,
        );
      case QuestionType.dictation:
        return Question(
          type: type,
          prompt: '默写《${poem.title}》',
          answerText: poem.lines.join(''),
          hint: poem.author,
        );
      default:
        return Question(type: type, prompt: poem.title, answerText: poem.lines.join(''));
    }
  }

  /// 构造选项：正确答案 + 3 个干扰项
  static List<String> _options(
    String correct,
    List<Idiom> pool,
    Random rng,
    String Function(Idiom) mapper,
  ) {
    final set = <String>{correct};
    var guard = 0;
    while (set.length < 4 && guard < 200) {
      guard++;
      if (pool.isEmpty) break;
      final cand = mapper(pool[rng.nextInt(pool.length)]);
      if (cand.isEmpty || cand == correct) continue;
      set.add(cand);
    }
    final list = set.toList()..shuffle(rng);
    return list;
  }

  /// 为一条内容挑选题型（避免连续重复）
  static QuestionType pickType(Random rng, {bool allowInput = false}) {
    final types = <QuestionType>[
      QuestionType.meaningToWord,
      QuestionType.missingChar,
      QuestionType.pinyinToWord,
      QuestionType.arrange,
      QuestionType.listenToMeaning,
    ];
    if (allowInput) types.add(QuestionType.dictation);
    return types[rng.nextInt(types.length)];
  }
}