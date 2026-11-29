/// 成语近义 / 反义关系。
///
/// 数据层的 synonyms / antonyms 字段是"语义相近或相反"的宽口径描述，
/// 其中少数属于"对比"而非严格反义（例如「画蛇添足」与「画龙点睛」）。
/// 为了避免游戏误导，这里单独维护一份**人工确认的强反义对**，
/// 反义配对游戏只使用这份表；近义配对则直接使用数据层自动配出的近义对。
library;

/// 人工确认的强反义成语对（双向生效）
const Map<String, List<String>> kStrongAntonyms = {
  '兴高采烈': ['垂头丧气'],
  '兴致勃勃': ['垂头丧气'],
  '慢条斯理': ['迫不及待'],
  '全力以赴': ['半途而废'],
  '恰到好处': ['画蛇添足'],
  '一成不变': ['千变万化', '日新月异', '焕然一新'],
  '一丝不苟': ['粗心大意'],
  '熟能生巧': ['笨手笨脚'],
  '乱七八糟': ['井井有条', '有条不紊'],
  '名列前茅': ['名落孙山'],
  '名落孙山': ['独占鳌头'],
  '一波三折': ['马到成功'],
  '光明磊落': ['鬼鬼祟祟'],
  '虚怀若谷': ['骄傲自满'],
  '通情达理': ['顽固不化'],
  '游刃有余': ['笨手笨脚', '力不从心'],
  '力不从心': ['游刃有余'],
  '争分夺秒': ['无所事事'],
  '循序渐进': ['拔苗助长'],
  '一曝十寒': ['持之以恒', '滴水穿石', '水滴石穿'],
  '半途而废': ['锲而不舍', '持之以恒'],
};

/// 取某个成语的强反义词列表
List<String> strongAntonymsOf(String text) {
  final out = <String>[];
  for (final e in kStrongAntonyms.entries) {
    if (e.key == text) {
      out.addAll(e.value);
    } else if (e.value.contains(text)) {
      out.add(e.key);
    }
  }
  return out;
}

/// 近义 / 反义配对类型
enum RelationKind {
  /// 意思相近
  synonym,

  /// 意思相反
  antonym,
}

extension RelationKindX on RelationKind {
  String get label => this == RelationKind.synonym ? '近义' : '反义';

  String get hint => this == RelationKind.synonym
      ? '下面哪个成语和它意思最接近？'
      : '下面哪个成语和它意思最相反？';
}