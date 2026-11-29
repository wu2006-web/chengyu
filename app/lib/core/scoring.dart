/// 默写判分：逐字比对 + 声调校验 + 同音字提示 + 漏写/多写对齐。
/// 纯 Dart 逻辑，可单元测试。
library;

import 'pinyin_util.dart';

/// 单字判定结果
class CharVerdict {
  const CharVerdict({
    required this.index,
    required this.expected,
    required this.actual,
    required this.correct,
    required this.toneWrong,
    required this.homophone,
  });

  /// 在成语中的位置
  final int index;

  /// 正确写法
  final String expected;

  /// 孩子写的内容（空表示漏写）
  final String actual;

  /// 字形完全正确
  final bool correct;

  /// 音同调不同（例如"大"写成"搭"）
  final bool toneWrong;

  /// 同音同调但字不同（例如"再"写成"在"）
  final bool homophone;

  bool get isWrong => !correct;

  /// 是否漏写
  bool get isMissing => !correct && actual.isEmpty;
}

/// 默写判分结果
class DictationResult {
  const DictationResult({
    required this.verdicts,
    required this.expected,
    required this.input,
  });

  final List<CharVerdict> verdicts;
  final String expected;
  final String input;

  bool get allCorrect => verdicts.isNotEmpty && verdicts.every((v) => v.correct);

  bool get allCorrectIgnoringTone =>
      verdicts.isNotEmpty && verdicts.every((v) => v.correct || v.toneWrong);

  int get correctCount => verdicts.where((v) => v.correct).length;

  int get total => verdicts.length;

  int get scorePercent => total == 0 ? 0 : (correctCount * 100 / total).round();

  /// 转换为质量分，喂给间隔重复引擎
  int get quality {
    if (allCorrect) return 3;
    if (allCorrectIgnoringTone) return 2;
    return 1;
  }
}

/// 判分器
class Scorer {
  /// 默写判分
  ///
  /// 分四步：先用最长公共子序列对齐"完全一致"的字；再为未对齐的字
  /// 寻找同音字（区分同音异调 / 同音同字不同）；剩余的归为"写错的字"
  /// 或"漏写"；最后处理多写的字符。
  static DictationResult check(String expected, String input) {
    final e = expected.split('');
    final a = input.split('');
    final n = e.length;
    final m = a.length;

    // 1) LCS 对齐
    final dp = List<List<int>>.generate(
      n + 1,
      (_) => List<int>.filled(m + 1, 0),
    );
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        dp[i][j] = e[i] == a[j]
            ? dp[i + 1][j + 1] + 1
            : (dp[i + 1][j] > dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
      }
    }
    final matched = <int, int>{};
    var i = 0;
    var j = 0;
    while (i < n && j < m) {
      if (e[i] == a[j]) {
        matched[i] = j;
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        i++;
      } else {
        j++;
      }
    }

    final used = <int>{};
    final verdicts = <CharVerdict>[];

    // 2) 完全一致的字
    for (var k = 0; k < n; k++) {
      if (matched.containsKey(k)) {
        final ai = matched[k]!;
        used.add(ai);
        verdicts.add(CharVerdict(
          index: k,
          expected: e[k],
          actual: a[ai],
          correct: true,
          toneWrong: false,
          homophone: false,
        ));
      } else {
        verdicts.add(CharVerdict(
          index: k,
          expected: e[k],
          actual: '',
          correct: false,
          toneWrong: false,
          homophone: false,
        ));
      }
    }

    // 3) 同音字（区分声调）
    for (var k = 0; k < n; k++) {
      if (verdicts[k].correct) continue;
      for (var ai = 0; ai < m; ai++) {
        if (used.contains(ai) || a[ai].isEmpty) continue;
        if (stripTone(pinyinWithTone(e[k])) ==
            stripTone(pinyinWithTone(a[ai]))) {
          used.add(ai);
          final toneWrong = toneOf(e[k]) != toneOf(a[ai]);
          verdicts[k] = CharVerdict(
            index: k,
            expected: e[k],
            actual: a[ai],
            correct: false,
            toneWrong: toneWrong,
            homophone: !toneWrong,
          );
          break;
        }
      }
    }

    // 4) 剩余的期望字：拿剩余输入字符当"写错的字"，没有则算漏写
    for (var k = 0; k < n; k++) {
      if (verdicts[k].correct || verdicts[k].actual.isNotEmpty) continue;
      for (var ai = 0; ai < m; ai++) {
        if (used.contains(ai)) continue;
        used.add(ai);
        verdicts[k] = CharVerdict(
          index: k,
          expected: e[k],
          actual: a[ai],
          correct: false,
          toneWrong: false,
          homophone: false,
        );
        break;
      }
    }

    // 5) 多写的字符
    for (var ai = 0; ai < m; ai++) {
      if (used.contains(ai)) continue;
      verdicts.add(CharVerdict(
        index: verdicts.length,
        expected: '',
        actual: a[ai],
        correct: false,
        toneWrong: false,
        homophone: false,
      ));
    }

    return DictationResult(verdicts: verdicts, expected: expected, input: input);
  }

  /// 逐字反馈文案
  static String describe(DictationResult r) {
    if (r.allCorrect) return '全对！';
    final buf = StringBuffer();
    for (final v in r.verdicts) {
      if (v.correct) continue;
      if (v.toneWrong) {
        buf.write('第${v.index + 1}字音对调错，应为「${v.expected}」；');
      } else if (v.homophone) {
        buf.write('第${v.index + 1}字同音不同字，应为「${v.expected}」；');
      } else if (v.actual.isEmpty) {
        buf.write('第${v.index + 1}字漏写，应为「${v.expected}」；');
      } else if (v.expected.isEmpty) {
        buf.write('多写了一个「${v.actual}」；');
      } else {
        buf.write('第${v.index + 1}字应为「${v.expected}」；');
      }
    }
    return buf.toString();
  }
}