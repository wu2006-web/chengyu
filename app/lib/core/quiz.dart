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

  /// 古诗：这首诗的作者是谁
  poemAuthor,

  /// 古诗：下面哪一句出自这首诗
  poemNextLine,

  /// 古诗：题目对应哪首诗
  poemTitle,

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
        QuestionType.poemAuthor: '作者是谁',
        QuestionType.poemNextLine: '下一句是什么',
        QuestionType.poemTitle: '这是什么诗',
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
      case QuestionType.poemAuthor:
        // 从库里取其他诗的作者作干扰项
        final authors = <String>{poem.author};
        var guard = 0;
        while (authors.length < 4 && guard < 200) {
          guard++;
          if (pool.isEmpty) break;
          final a = pool[rng.nextInt(pool.length)].author;
          if (a.isEmpty || authors.contains(a)) continue;
          authors.add(a);
        }
        final authorOpts = authors.toList()..shuffle(rng);
        return Question(
          type: type,
          prompt: '《${poem.title}》的作者是谁？',
          options: authorOpts,
          answerIndex: authorOpts.indexOf(poem.author),
          answerText: poem.author,
          hint: '〔${poem.dynasty}〕',
        );
      case QuestionType.poemNextLine:
        // 「上句 → 下句」：从非末句中取一句作为题干
        if (poem.lines.length < 2) {
          return Question(
            type: type,
            prompt: poem.lines.isEmpty ? poem.title : poem.lines.first,
            answerText: poem.lines.isEmpty ? '' : poem.lines.first,
          );
        }
        final idx = rng.nextInt(poem.lines.length - 1);
        final upper = poem.lines[idx];
        final lower = poem.lines[idx + 1];
        final lineOpts = <String>{lower};
        var g2 = 0;
        while (lineOpts.length < 4 && g2 < 200) {
          g2++;
          if (pool.isEmpty) break;
          final other = pool[rng.nextInt(pool.length)];
          if (other.title == poem.title || other.lines.isEmpty) continue;
          final c = other.lines[rng.nextInt(other.lines.length)];
          if (c == lower || lineOpts.contains(c)) continue;
          lineOpts.add(c);
        }
        final nextOpts = lineOpts.toList()..shuffle(rng);
        return Question(
          type: type,
          prompt: '「$upper」的下一句是？',
          options: nextOpts,
          answerIndex: nextOpts.indexOf(lower),
          answerText: lower,
          hint: '《${poem.title}》',
        );
      case QuestionType.poemTitle:
        // 给出一句诗，问诗名
        final line = poem.lines[rng.nextInt(poem.lines.length)];
        final titles = <String>{poem.title};
        var guard = 0;
        while (titles.length < 4 && guard < 200) {
          guard++;
          if (pool.isEmpty) break;
          final t = pool[rng.nextInt(pool.length)].title;
          if (t.isEmpty || titles.contains(t)) continue;
          titles.add(t);
        }
        final titleOpts = titles.toList()..shuffle(rng);
        return Question(
          type: type,
          prompt: '「$line」出自哪首诗？',
          options: titleOpts,
          answerIndex: titleOpts.indexOf(poem.title),
          answerText: poem.title,
          hint: '〔${poem.dynasty}〕${poem.author}',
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

  /// 为一首古诗生成一组练习题（至少 [minCount] 道）。
  ///
  /// 「练一练这首诗」需要成组的题：不同诗句各出一道填空，
  /// 再补上听写、作者、上下句、默写等不同角度，
  /// 让孩子把这首诗练透，而不是只答一道就结束。
  static List<Question> buildPoemSet({
    required Poem poem,
    required List<Poem> pool,
    int minCount = 5,
    Random? random,
  }) {
    final rng = random ?? Random();
    if (poem.lines.isEmpty) {
      return [buildPoem(type: QuestionType.poemFill, poem: poem, pool: pool, random: rng)];
    }
    final out = <Question>[];

    // 题目总数：至少 minCount，且比诗句数多 2 道（给不同角度留名额）
    final target = (poem.lines.length + 2).clamp(minCount, 10);

    // 1) 填空题：每句诗出一道，最多 target-2 道，
    //    这样必定留出至少 2 个名额给其它题型，避免全是填空。
    final fillCount = poem.lines.length.clamp(1, target - 2);
    for (var i = 0; i < fillCount; i++) {
      out.add(_fillForLine(poem, pool, i, rng));
    }

    // 2) 补足到 target：按优先级追加其它角度的题
    final fillers = <QuestionType>[
      QuestionType.poemListen,
      QuestionType.poemNextLine,
      QuestionType.poemAuthor,
      QuestionType.poemTitle,
      QuestionType.dictation,
    ];
    var fi = 0;
    while (out.length < target && fi < fillers.length * 3) {
      final type = fillers[fi % fillers.length];
      fi++;
      out.add(buildPoem(type: type, poem: poem, pool: pool, random: rng));
    }

    // 3) 名额仍有富余时，把剩余诗句也补上填空题
    for (var i = fillCount; i < poem.lines.length && out.length < target; i++) {
      out.add(_fillForLine(poem, pool, i, rng));
    }

    // 去掉完全重复的题（题干与答案都相同）
    final seen = <String>{};
    final unique = <Question>[];
    for (final q in out) {
      final key = '${q.type.name}|${q.prompt}|${q.answerText}';
      if (seen.add(key)) unique.add(q);
    }
    return unique;
  }

  /// 针对指定诗句出一道填空题（挖掉其中一个字）
  static Question _fillForLine(
    Poem poem,
    List<Poem> pool,
    int lineIndex,
    Random rng,
  ) {
    final line = poem.lines[lineIndex];
    final chars = line.split('');
    if (chars.length < 2) {
      return Question(
        type: QuestionType.poemFill,
        prompt: poem.title,
        answerText: line,
        blankIndex: lineIndex,
      );
    }
    final cut = rng.nextInt(chars.length - 1);
    final answer = chars[cut];
    final distractors = <String>{};
    var guard = 0;
    while (distractors.length < 3 && guard < 200) {
      guard++;
      final c = chars[rng.nextInt(chars.length)];
      if (c == answer || distractors.contains(c)) continue;
      distractors.add(c);
    }
    // 干扰项不够时从其他诗句补，保证始终是 4 选 1
    var g2 = 0;
    while (distractors.length < 3 && g2 < 200) {
      g2++;
      if (pool.isEmpty) break;
      final other = pool[rng.nextInt(pool.length)];
      if (other.lines.isEmpty || other.title == poem.title) continue;
      final c = other.lines[rng.nextInt(other.lines.length)].split('');
      if (c.isEmpty) continue;
      final ch = c[rng.nextInt(c.length)];
      if (ch == answer || distractors.contains(ch)) continue;
      distractors.add(ch);
    }
    final opts = <String>[answer, ...distractors]..shuffle(rng);
    return Question(
      type: QuestionType.poemFill,
      prompt: line.replaceRange(cut, cut + 1, '＿'),
      options: opts,
      answerIndex: opts.indexOf(answer),
      answerText: answer,
      blankIndex: lineIndex,
      hint: '第 ${lineIndex + 1} 句',
    );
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