/// 成语种子数据构建器：统一字段顺序，便于批量生产与校验。
library;

/// 构造一条成语数据（字段与 PRD §4.2 一一对应）
Map<String, Object?> buildIdiom({
  required String text,
  required String pinyin,
  required String meaning,
  required String sourceQuote,
  required String sourceBook,
  required String example1,
  String example2 = '',
  String synonyms = '',
  String antonyms = '',
  String tone = '中性',
  String scenario = '书面、作文',
  String tip = '',
  required int level,
  required String story,
  required String keywords,
  String person = '',
  List<String> themes = const [],
}) {
  return {
    'text': text,
    'pinyin': pinyin,
    'meaning': meaning,
    'source_quote': sourceQuote,
    'source_book': sourceBook,
    'example1': example1,
    'example2': example2,
    'synonyms': synonyms,
    'antonyms': antonyms,
    'tone': tone,
    'scenario': scenario,
    'tip': tip,
    'level': level,
    'story': story,
    'keywords': keywords,
    'person': person,
    'theme_ids': themes.join(','),
  };
}
