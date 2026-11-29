/// 练习场：成语接龙 / 成语连消 / 近义配对 / 反义配对 / 飞花令（PRD FR-6）。
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/relations.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

class GamesPage extends StatefulWidget {
  const GamesPage({super.key});

  @override
  State<GamesPage> createState() => _GamesPageState();
}

class _GamesPageState extends State<GamesPage> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('练习场'),
          bottom: const TabBar(
            tabs: [
              Tab(text: '接龙'),
              Tab(text: '连消'),
              Tab(text: '近义'),
              Tab(text: '反义'),
              Tab(text: '飞花令'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            ChainGame(),
            MatchGame(),
            RelationGame(kind: RelationKind.synonym),
            RelationGame(kind: RelationKind.antonym),
            FeihuaGame(),
          ],
        ),
      ),
    );
  }
}

/// 成语接龙：上一条的末字，接出下一条
class ChainGame extends StatefulWidget {
  const ChainGame({super.key});

  @override
  State<ChainGame> createState() => _ChainGameState();
}

class _ChainGameState extends State<ChainGame> {
  final Random _rng = Random();
  List<Idiom> all = [];
  Idiom? current;
  List<String> options = [];
  String? answer;
  int score = 0;
  int combo = 0;
  int mistakes = 0;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final s = context.read<AppState>();
    final list = await s.repo.allIdioms();
    if (!mounted) return;
    setState(() {
      all = list;
      score = 0;
      combo = 0;
      mistakes = 0;
      ready = true;
    });
    _nextRound();
  }

  /// 生成下一轮：给出一个成语，展示末字，4 选 1
  void _nextRound() {
    if (all.isEmpty) return;
    final pool = all.where((e) => e.text.length >= 2).toList();
    final base = pool[_rng.nextInt(pool.length)];
    final lastChar = base.text.substring(base.text.length - 1);
    final candidates =
        all.where((e) => e.text.startsWith(lastChar)).toList();
    if (candidates.isEmpty) {
      // 该字没有可接的成语，换一个起始成语
      final alt = pool[_rng.nextInt(pool.length)];
      setState(() {
        current = alt;
        answer = null;
        options = const [];
      });
      return;
    }
    final correct = candidates[_rng.nextInt(candidates.length)];
    final wrong = <String>{};
    var guard = 0;
    while (wrong.length < 3 && guard < 200) {
      guard++;
      final w = pool[_rng.nextInt(pool.length)];
      if (w.text == correct.text) continue;
      if (w.text.startsWith(lastChar)) continue;
      wrong.add(w.text);
    }
    final opts = <String>[correct.text, ...wrong]..shuffle(_rng);
    setState(() {
      current = base;
      answer = correct.text;
      options = opts;
    });
  }

  void _pick(String option) {
    if (answer == null) return;
    if (option == answer) {
      combo += 1;
      score += 10 + combo * 2;
      if (combo % 5 == 0) {
        context.read<AppState>().recordGameDone();
      }
    } else {
      combo = 0;
      mistakes += 1;
      score = max(0, score - 5);
    }
    setState(() {});
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) _nextRound();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Center(child: CircularProgressIndicator());
    }
    final c = current;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              StatTile(label: '得分', value: '$score'),
              StatTile(label: '连击', value: '$combo'),
              StatTile(label: '失误', value: '$mistakes'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (c != null) ...[
          SectionCard(
            child: Column(
              children: [
                const Text('请接出下面这个字的成语',
                    style: TextStyle(fontSize: 13, color: AppColors.inkSoft)),
                const SizedBox(height: 10),
                Text(c.text.substring(c.text.length - 1),
                    style: const TextStyle(
                        fontSize: 46, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('上一个成语：${c.text}',
                    style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TapOption(
                text: o,
                color: answer == null
                    ? AppColors.ink
                    : (o == answer ? AppColors.teal : AppColors.inkSoft),
                onTap: () => _pick(o),
              ),
            ),
        ],
      ],
    );
  }
}

/// 通用可点选项
class _TapOption extends StatelessWidget {
  const _TapOption({required this.text, required this.onTap, this.color});
  final String text;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.line, width: 1.5),
        ),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: color ?? AppColors.ink)),
      ),
    );
  }
}
/// 成语连消：翻开两张能配成一对的成语牌
class MatchGame extends StatefulWidget {
  const MatchGame({super.key});

  @override
  State<MatchGame> createState() => _MatchGameState();
}

class _MatchGameState extends State<MatchGame> {
  final Random _rng = Random();
  List<Idiom> deck = [];
  List<bool> opened = [];
  List<bool> removed = [];
  int? firstIndex;
  int matched = 0;
  int combo = 0;
  int score = 0;
  int tries = 0;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final s = context.read<AppState>();
    final all = await s.repo.allIdioms();
    final synIndex = await s.repo.synonymIndex();
    if (!mounted) return;
    setState(() {
      deck = _buildDeck(all, 8, synIndex);
      opened = List<bool>.filled(deck.length, false);
      removed = List<bool>.filled(deck.length, false);
      firstIndex = null;
      matched = 0;
      combo = 0;
      score = 0;
      tries = 0;
      ready = true;
    });
  }

  /// 8 对牌：优先使用「互为近义」的两个成语，其次退化为同一成语两张牌
  List<Idiom> _buildDeck(List<Idiom> all, int pairs, Map<int, int> synIndex) {
    final pool = all.toList()..shuffle(_rng);
    final cards = <Idiom>[];
    final used = <int>{};
    final byId = <int, Idiom>{for (final i in all) i.id: i};

    // 先组近义对
    var made = 0;
    for (final i in pool) {
      if (made >= pairs) break;
      if (!used.add(i.id)) continue;
      final otherId = synIndex[i.id];
      final other = otherId == null ? null : byId[otherId];
      if (other == null || used.contains(other.id)) continue;
      used.add(other.id);
      cards.add(i);
      cards.add(other);
      made++;
    }

    // 不足的部分用同一成语两张牌补齐
    for (final i in pool) {
      if (made >= pairs) break;
      if (!used.add(i.id)) continue;
      cards.add(i);
      cards.add(i);
      made++;
    }
    cards.shuffle(_rng);
    return cards;
  }

  /// 是否可以配对：同一词条，或互为近义词
  bool _isPair(Idiom a, Idiom b) {
    if (a.text == b.text) return true;
    final synA = a.synonyms.split(',').map((e) => e.trim()).toSet();
    final synB = b.synonyms.split(',').map((e) => e.trim()).toSet();
    return synA.contains(b.text) || synB.contains(a.text);
  }

  void _tap(int index) {
    if (opened[index] || removed[index]) return;
    setState(() {
      opened[index] = true;
      tries++;
    });
    if (firstIndex == null) {
      firstIndex = index;
      return;
    }
    final a = deck[firstIndex!];
    final b = deck[index];
    final isPair = _isPair(a, b);
    if (isPair) {
      combo += 1;
      score += 10 + combo * 2;
      Future.delayed(const Duration(milliseconds: 320), () {
        if (!mounted) return;
        setState(() {
          removed[firstIndex!] = true;
          removed[index] = true;
          opened[firstIndex!] = false;
          opened[index] = false;
          firstIndex = null;
          matched += 1;
        });
        context.read<AppState>().recordGameDone();
      });
    } else {
      combo = 0;
      Future.delayed(const Duration(milliseconds: 700), () {
        if (!mounted) return;
        setState(() {
          opened[firstIndex!] = false;
          opened[index] = false;
          firstIndex = null;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Center(child: CircularProgressIndicator());
    }
    final done = matched * 2 >= deck.length && deck.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              StatTile(label: '得分', value: '$score'),
              StatTile(label: '已配对', value: '$matched/${deck.length ~/ 2}'),
              StatTile(label: '翻牌', value: '$tries'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (done)
          SectionCard(
            child: Column(
              children: [
                const Text('🎉 全部配对成功！',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('本次得分 $score，翻牌 $tries 次',
                    style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
                const SizedBox(height: 12),
                FilledButton(onPressed: _start, child: const Text('再来一局')),
              ],
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: deck.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.1,
            ),
            itemBuilder: (context, i) {
              final show = opened[i] && !removed[i];
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _tap(i),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: show ? Colors.white : AppColors.teal.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: show ? AppColors.cinnabar : AppColors.line, width: 1.4),
                  ),
                  child: removed[i]
                      ? const Icon(Icons.check, color: AppColors.teal)
                      : Text(
                          show ? deck[i].text : '?',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: show ? 12 : 22,
                            fontWeight: FontWeight.w700,
                            color: show ? AppColors.ink : AppColors.inkSoft,
                          ),
                        ),
                ),
              );
            },
          ),
        const SizedBox(height: 12),
        const SectionCard(
          child: Row(
            children: [
              Icon(Icons.lightbulb_outline, color: AppColors.amber),
              SizedBox(width: 10),
              Expanded(
                child: Text('翻开两张能配成一对的成语牌即可消除：可以完全一样，也可以是意思相近的一对（例如「胸有成竹」与「成竹在胸」）。',
                    style: TextStyle(fontSize: 12, color: AppColors.inkSoft, height: 1.5)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
/// 飞花令：按意象出题，考验对古诗意象的敏感度
class FeihuaGame extends StatefulWidget {
  const FeihuaGame({super.key});

  @override
  State<FeihuaGame> createState() => _FeihuaGameState();
}

class _FeihuaGameState extends State<FeihuaGame> {
  final Random _rng = Random();
  List<Poem> poems = [];
  Map<String, List<_PoemLine>> byImagery = {};
  List<String> imagery = [];
  String? topic;
  List<_PoemLine> candidates = [];
  _PoemLine? answer;
  int score = 0;
  int combo = 0;
  int round = 0;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final s = context.read<AppState>();
    final list = await s.repo.allPoems();
    final index = <String, List<_PoemLine>>{};
    for (final p in list) {
      for (var i = 0; i < p.lines.length; i++) {
        final line = _PoemLine(p, i, p.lines[i]);
        for (final tag in p.imagery) {
          index.putIfAbsent(tag, () => []).add(line);
        }
      }
    }
    final usable = index.keys.where((k) => (index[k] ?? []).length >= 2).toList()
      ..sort((a, b) => index[b]!.length.compareTo(index[a]!.length));
    if (!mounted) return;
    setState(() {
      poems = list;
      byImagery = index;
      imagery = usable;
      ready = true;
    });
    if (usable.isNotEmpty) _newRound();
  }

  void _newRound() {
    if (imagery.isEmpty) return;
    final tag = imagery[_rng.nextInt(imagery.length)];
    final pool = byImagery[tag]!;
    final right = pool[_rng.nextInt(pool.length)];
    final others = <_PoemLine>[];
    final allLines = <_PoemLine>[];
    for (final p in poems) {
      for (var i = 0; i < p.lines.length; i++) {
        allLines.add(_PoemLine(p, i, p.lines[i]));
      }
    }
    var guard = 0;
    while (others.length < 3 && guard < 300) {
      guard++;
      final cand = allLines[_rng.nextInt(allLines.length)];
      if (cand.text == right.text) continue;
      if (pool.any((e) => e.text == cand.text)) continue;
      others.add(cand);
    }
    final opts = <_PoemLine>[right, ...others]..shuffle(_rng);
    setState(() {
      topic = tag;
      answer = right;
      candidates = opts;
      round++;
    });
  }

  void _pick(_PoemLine line) {
    if (answer == null) return;
    final ok = line.text == answer!.text;
    if (ok) {
      combo += 1;
      score += 10 + combo * 2;
      if (combo % 5 == 0) {
        context.read<AppState>().recordGameDone();
      }
    } else {
      combo = 0;
    }
    setState(() {});
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) _newRound();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Center(child: CircularProgressIndicator());
    }
    if (imagery.isEmpty) {
      return const EmptyState(icon: '📜', text: '古诗库还没有意象数据');
    }
    final ans = answer;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              StatTile(label: '得分', value: '$score'),
              StatTile(label: '连击', value: '$combo'),
              StatTile(label: '第', value: '$round 轮'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          child: Column(
            children: [
              Text('本轮飞花令：「$topic」',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('选出下面含有该意象的一句古诗',
                  style: TextStyle(fontSize: 13, color: AppColors.inkSoft)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final c in candidates)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _TapOption(
              text: c.text,
              color: ans == null
                  ? AppColors.ink
                  : (c.text == ans.text ? AppColors.teal : AppColors.inkSoft),
              onTap: () => _pick(c),
            ),
          ),
        const SizedBox(height: 4),
        if (topic != null)
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('飞花令·$topic 合集',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                for (final l in byImagery[topic]!.take(10))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('${l.text}　——${l.poem.title}',
                        style: const TextStyle(fontSize: 13, height: 1.6)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 诗句 + 出处
class _PoemLine {
  _PoemLine(this.poem, this.index, this.text);
  final Poem poem;
  final int index;
  final String text;
}
/// 近义 / 反义配对挑战：四选一，判断哪个成语与题干意思相近或相反
class RelationGame extends StatefulWidget {
  const RelationGame({super.key, required this.kind});

  final RelationKind kind;

  @override
  State<RelationGame> createState() => _RelationGameState();
}

class _RelationGameState extends State<RelationGame> {
  final Random _rng = Random();
  Map<String, List<String>> pairs = {};
  List<String> question = [];
  List<String> options = [];
  String? answer;
  String? picked;
  int score = 0;
  int combo = 0;
  int mistakes = 0;
  int round = 0;
  bool answered = false;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final s = context.read<AppState>();
    final map = widget.kind == RelationKind.synonym
        ? await s.repo.synonymPairs()
        : await s.repo.antonymPairs();
    if (!mounted) return;
    setState(() {
      pairs = map;
      score = 0;
      combo = 0;
      mistakes = 0;
      round = 0;
      ready = true;
    });
    _next();
  }

  void _next() {
    if (pairs.isEmpty) return;
    final keys = pairs.keys.toList();
    final stem = keys[_rng.nextInt(keys.length)];
    final right = pairs[stem]![_rng.nextInt(pairs[stem]!.length)];

    // 干扰项：从其他配对里取，且与正确答案不同
    final others = <String>{};
    var guard = 0;
    while (others.length < 3 && guard < 200) {
      guard++;
      final k = keys[_rng.nextInt(keys.length)];
      final v = pairs[k]!;
      final cand = v[_rng.nextInt(v.length)];
      if (cand == right || cand == stem) continue;
      others.add(cand);
    }
    final opts = <String>[right, ...others]..shuffle(_rng);
    setState(() {
      question = [stem, right];
      options = opts;
      answer = right;
      picked = null;
      answered = false;
      round++;
    });
  }

  void _pick(String option) {
    if (answered) return;
    final ok = option == answer;
    setState(() {
      picked = option;
      answered = true;
      if (ok) {
        combo++;
        score += 10 + combo * 2;
      } else {
        combo = 0;
        mistakes++;
        score = max(0, score - 5);
      }
    });
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) _next();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Center(child: CircularProgressIndicator());
    }
    if (pairs.isEmpty) {
      return EmptyState(
        icon: widget.kind == RelationKind.synonym ? '🔗' : '⚖️',
        text: '暂时没有可配对的${widget.kind.label}成语',
      );
    }
    final stem = question.isEmpty ? '' : question.first;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              StatTile(label: '得分', value: '$score'),
              StatTile(label: '连击', value: '$combo'),
              StatTile(label: '失误', value: '$mistakes'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          child: Column(
            children: [
              SmallTag('配对', color: AppColors.teal),
              const SizedBox(height: 10),
              Text(stem,
                  style: const TextStyle(
                      fontSize: 34, fontWeight: FontWeight.w800, height: 1.3)),
              const SizedBox(height: 8),
              Text(widget.kind.hint,
                  style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _TapOption(
              text: o,
              color: answered
                  ? (o == answer ? AppColors.teal : AppColors.inkSoft)
                  : AppColors.ink,
              onTap: () => _pick(o),
            ),
          ),
        const SizedBox(height: 4),
        SectionCard(
          child: Row(
            children: [
              const Icon(Icons.lightbulb_outline, color: AppColors.amber),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.kind == RelationKind.synonym
                      ? '近义配对：像「${question.isEmpty ? '举一反三' : question.first} ≈ 触类旁通」这样意思接近的词，可以互相印证记忆。'
                      : '反义配对：像「${question.isEmpty ? '一丝不苟' : question.first} ↔ 粗心大意」这样意思相反的词，成对记最快。',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.inkSoft, height: 1.6),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}