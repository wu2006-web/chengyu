/// 拼音工具：基于 `pinyin` 包封装，供搜索、判分、题目生成使用。
library;

import 'package:pinyin/pinyin.dart';

const Map<String, String> _toneBase = {
  'ā': 'a', 'á': 'a', 'ǎ': 'a', 'à': 'a', 'a': 'a',
  'ē': 'e', 'é': 'e', 'ě': 'e', 'è': 'e',
  'ê': 'e', 'ế': 'e', 'ề': 'e', 'ê̄': 'e', 'ê̌': 'e',
  'ī': 'i', 'í': 'i', 'ǐ': 'i', 'ì': 'i',
  'ō': 'o', 'ó': 'o', 'ǒ': 'o', 'ò': 'o',
  'ū': 'u', 'ú': 'u', 'ǔ': 'u', 'ù': 'u',
  'ǖ': 'v', 'ǘ': 'v', 'ǚ': 'v', 'ǜ': 'v', 'ü': 'v',
  'ń': 'n', 'ň': 'n', 'ǹ': 'n',
  'ḿ': 'm',
};

/// 带声调拼音（空格分隔）：胸有成竹 -> "xiong you cheng zhu"
String pinyinWithTone(String text) {
  if (text.trim().isEmpty) return '';
  return PinyinHelper.getPinyinE(
    text,
    separator: ' ',
    defPinyin: '',
    format: PinyinFormat.WITH_TONE_MARK,
  ).trim();
}

/// 不带声调拼音（空格分隔）
String pinyinWithoutTone(String text) {
  if (text.trim().isEmpty) return '';
  return PinyinHelper.getPinyinE(
    text,
    separator: ' ',
    defPinyin: '',
    format: PinyinFormat.WITHOUT_TONE,
  ).trim();
}

/// 拼音首字母（小写连写）：胸有成竹 -> "xytz"
String pinyinInitials(String text) {
  if (text.trim().isEmpty) return '';
  final short = PinyinHelper.getShortPinyin(text);
  return short.replaceAll(' ', '').toLowerCase();
}

/// 去掉声调符号：lǜ -> lv
String stripTone(String pinyin) {
  final buf = StringBuffer();
  for (final ch in pinyin.split('')) {
    buf.write(_toneBase[ch] ?? ch);
  }
  return buf.toString();
}

/// 单字的声调（1-4，轻声为 0）；无法识别时返回 0。
int toneOf(String char) {
  if (char.isEmpty) return 0;
  final withTone = pinyinWithTone(char);
  if (withTone.isEmpty) return 0;
  const toned = 'āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ';
  const order = [1, 2, 3, 4];
  for (var i = 0; i < toned.length; i++) {
    if (withTone.contains(toned[i])) return order[i % 4];
  }
  return 0;
}

/// 汉字序列的声调数字串：胸有成竹 -> "1212"
String tonesOf(String text) {
  final buf = StringBuffer();
  for (final ch in text.split('')) {
    final t = toneOf(ch);
    buf.write(t == 0 ? '0' : t.toString());
  }
  return buf.toString();
}

/// 是否所有字符都能转成拼音（用于数据校验）
bool isPinyinConvertible(String text) {
  for (final ch in text.split('')) {
    if (pinyinWithTone(ch).isEmpty) return false;
  }
  return true;
}
