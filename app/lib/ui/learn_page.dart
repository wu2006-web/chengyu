/// 学习页：今日新学（成语 / 古诗）。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/srs.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'idiom_card_page.dart';
import 'poem_page.dart';
import 'theme.dart';
import 'widgets.dart';

class LearnPage extends StatefulWidget {
  const LearnPage({super.key});

  @override
  State<LearnPage> createState() => _LearnPageState();
}

class _LearnPageState extends State<LearnPage> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);
  List<Idiom> idioms = [];
  List<Poem> poems = [];
  bool loading = true;

  /// 当前主学级别；比它更高级的条目就是「挑战题」
  int? idiomFrontier;
  int? poemFrontier;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final target = s.dailyNewTarget;
    // 主粮取当前级别，另配一部分更高级别的挑战题，避免每天都是同一级
    final list = await s.repo.newIdiomsMixed(target + 6,
        challengeRatio: s.challengeRatio);
    final p = await s.repo.newPoemsMixed(4, challengeRatio: s.challengeRatio);
    final iFrontier = await s.repo.frontierLevel();
    final pFrontier = await s.repo.frontierLevel(kind: ItemKind.poem);
    if (!mounted) return;
    setState(() {
      idioms = list;
      poems = p;
      idiomFrontier = iFrontier;
      poemFrontier = pFrontier;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('今日学习'),
        bottom: TabBar(
          controller: _tab,
          tabs: const [Tab(text: '成语'), Tab(text: '古诗')],
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tab,
              children: [
                _IdiomList(
                  idioms: idioms,
                  frontier: idiomFrontier,
                  onChanged: _load,
                ),
                _PoemList(
                  poems: poems,
                  frontier: poemFrontier,
                  onChanged: _load,
                ),
              ],
            ),
    );
  }
}

class _IdiomList extends StatelessWidget {
  const _IdiomList({
    required this.idioms,
    required this.onChanged,
    this.frontier,
  });

  final List<Idiom> idioms;
  final Future<void> Function() onChanged;

  /// 当前主学级别；比它更高级的条目标记为「挑战」
  final int? frontier;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (idioms.isEmpty) {
      return const EmptyState(
        icon: '🎉',
        text: '今天的新成语都学完啦！\n去复习到期内容，或者来一局练习。',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Row(
            children: [
              ProgressRing(
                value: (s.task.newDone / (s.task.targetNew == 0 ? 1 : s.task.targetNew))
                    .clamp(0, 1),
                size: 54,
                color: AppColors.cinnabar,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('今天已学 ${s.task.newDone}/${s.task.targetNew} 条',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 4),
                    const Text('点开一条，先读卡片，再答一题才算学会',
                        style: TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...idioms.map((i) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _IdiomTile(
                idiom: i,
                challenge: frontier != null && i.level > frontier!,
                onChanged: onChanged,
                queue: idioms.map((e) => e.id).toList(),
              ),
            )),
      ],
    );
  }
}

class _IdiomTile extends StatelessWidget {
  const _IdiomTile({
    required this.idiom,
    required this.onChanged,
    this.queue,
    this.challenge = false,
  });

  final Idiom idiom;
  final Future<void> Function() onChanged;

  /// 今日待学队列，用于卡片页的「下一条」
  final List<int>? queue;

  /// 是否为更高级别的挑战题
  final bool challenge;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => IdiomCardPage(idiomId: idiom.id, queue: queue),
          ),
        );
        await onChanged();
      },
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(idiom.text,
                          style: const TextStyle(
                              fontSize: 19, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 8),
                    SmallTag(idiom.levelName),
                    if (challenge) ...[
                      const SizedBox(width: 6),
                      const SmallTag('挑战', color: AppColors.amber),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(idiom.meaning,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

class _PoemList extends StatelessWidget {
  const _PoemList({
    required this.poems,
    required this.onChanged,
    this.frontier,
  });

  final List<Poem> poems;
  final Future<void> Function() onChanged;

  /// 当前主学级别；比它更高级的诗标记为「挑战」
  final int? frontier;

  @override
  Widget build(BuildContext context) {
    if (poems.isEmpty) {
      return const EmptyState(icon: '📜', text: '古诗都已安排在复习里啦，\n去复习页看看吧。');
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: poems
          .map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SectionCard(
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PoemPage(
                          poemId: p.id,
                          queue: poems.map((e) => e.id).toList(),
                        ),
                      ),
                    );
                    await onChanged();
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(p.title,
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w800)),
                          ),
                          const SizedBox(width: 8),
                          SmallTag(p.levelName),
                          if (frontier != null && p.level > frontier!) ...[
                            const SizedBox(width: 6),
                            const SmallTag('挑战', color: AppColors.amber),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text('〔${p.dynasty}〕${p.author}',
                          style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                      const SizedBox(height: 6),
                      Text(p.lines.isEmpty ? '' : p.lines.first,
                          style: const TextStyle(fontSize: 14)),
                    ],
                  ),
                ),
              ))
          .toList(),
    );
  }
}