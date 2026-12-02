/// 首页：今日任务、连胜、每日一成语、快捷入口。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'calendar_page.dart';
import 'daily_test_page.dart';
import 'idiom_card_page.dart';
import 'learn_page.dart';
import 'games_page.dart';
import 'quiz_page.dart';
import 'review_page.dart';
import 'search_page.dart';
import 'theme.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Idiom? daily;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final d = await s.repo.dailyIdiom(DateTime.now());
    if (mounted) setState(() => daily = d);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (s.justCheckedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _celebrate(s));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('字有成语'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SearchPage()),
            ),
          ),
        ],
      ),
      body: s.loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                StreakBar(streak: s.streak.current, shields: s.streak.shieldCount),
                const SizedBox(height: 14),
                _TaskCard(state: s),
                const SizedBox(height: 14),
                if (daily != null) _DailyCard(idiom: daily!, onOpen: _openDaily),
                const SizedBox(height: 14),
                if (daily != null) _ChainCard(idiom: daily!, onOpen: _openChain),
                const SizedBox(height: 14),
                _TestCard(state: s),
                const SizedBox(height: 14),
                const _QuickGrid(),
                const SizedBox(height: 14),
                _TipCard(state: s),
              ],
            ),
    );
  }

  /// 打卡庆祝
  Future<void> _celebrate(AppState s) async {
    s.clearUnlocked();
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('🎉 今日打卡成功'),
        content: Text('三项任务全部完成！\n已经连续 ${s.streak.current} 天啦。\n明天见，连胜有护盾保护。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('太棒了'),
          ),
        ],
      ),
    );
  }

  void _openDaily() {
    if (daily == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => IdiomCardPage(idiomId: daily!.id)),
    );
  }

  /// 直接进入接龙，并以今日成语为第一条
  void _openChain() {
    if (daily == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GamesPage(initialTab: 0, chainStartId: daily!.id),
      ),
    );
  }
}

/// 接龙直达入口：用今日成语的末字开始接
class _ChainCard extends StatelessWidget {
  const _ChainCard({required this.idiom, required this.onOpen});

  final Idiom idiom;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final tail =
        idiom.text.isEmpty ? '' : idiom.text.substring(idiom.text.length - 1);
    return SectionCard(
      onTap: onOpen,
      child: Row(
        children: [
          const Text('🐉', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('成语接龙',
                    style: TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                const SizedBox(height: 2),
                Text(
                  tail.isEmpty ? '接下去，看你能接多长' : '从「$tail」接下去',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                const Text('末字读音相同就能接上',
                    style: TextStyle(fontSize: 12, color: AppColors.inkSoft)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

/// 生疏条目提示条
class _UnfamiliarBar extends StatelessWidget {
  const _UnfamiliarBar({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => showUnfamiliarSheet(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.amber.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Text('⚠️', style: TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(' 条生疏内容待加强，明天会优先出现在任务里',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600, height: 1.4)),
            ),
            const Icon(Icons.chevron_right, size: 20),
          ],
        ),
      ),
    );
  }
}

/// 今日任务卡
class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = state.task;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('今日任务',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ),
              if (t.checkedIn)
                const SmallTag('今日已打卡 ✓', color: AppColors.teal)
              else
                const SmallTag('完成三项即可打卡', color: AppColors.cinnabar),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _TaskItem(
                label: '学新',
                done: t.newDone,
                target: t.targetNew,
                color: AppColors.cinnabar,
                onTap: () => _go(context, const LearnPage()),
              ),
              _TaskItem(
                label: '复习',
                done: t.reviewDone,
                target: t.targetReview,
                color: AppColors.teal,
                onTap: () => _go(context, const ReviewPage()),
              ),
              _TaskItem(
                label: '闯关',
                done: t.gameDone,
                target: t.targetGame,
                color: AppColors.amber,
                onTap: () => _go(context, const QuizPage(practiceMode: true)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (state.unfamiliarCount > 0) ...[
            _UnfamiliarBar(count: state.unfamiliarCount),
            const SizedBox(height: 12),
          ],
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: t.progress.clamp(0, 1),
              minHeight: 10,
              backgroundColor: AppColors.cinnabar.withValues(alpha: 0.12),
              color: AppColors.cinnabar,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '今天已学习 ${t.minutes} 分钟 · 目标 ${t.targetNew} 条新词 + ${t.targetReview} 条复习',
            style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
          ),
        ],
      ),
    );
  }

  void _go(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }
}
class _TaskItem extends StatelessWidget {
  const _TaskItem({
    required this.label,
    required this.done,
    required this.target,
    required this.color,
    required this.onTap,
  });

  final String label;
  final int done;
  final int target;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final value = target <= 0 ? (done > 0 ? 1.0 : 0.0) : done / target;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Column(
          children: [
            ProgressRing(value: value.clamp(0, 1), size: 62, color: color, label: '$done'),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            Text('/$target', style: const TextStyle(fontSize: 11, color: AppColors.inkSoft)),
          ],
        ),
      ),
    );
  }
}

/// 每日一成语
class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.idiom, required this.onOpen});

  final Idiom idiom;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      onTap: onOpen,
      child: Row(
        children: [
          const Text('🎯', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('每日一成语',
                    style: TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                const SizedBox(height: 2),
                Text(idiom.text,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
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

/// 快捷入口
class _QuickGrid extends StatelessWidget {
  const _QuickGrid();

  @override
  Widget build(BuildContext context) {
    final items = <List<dynamic>>[
      ['🔎', '查成语', const SearchPage()],
      ['📅', '打卡日历', const CalendarPage()],
      ['🧩', '练习场', const GamesPage()],
      ['⚡', '每日一练', const QuizPage(practiceMode: true)],
    ];
    return Row(
      children: items.map((e) {
        // 用 Expanded 均分宽度，避免固定宽度在窄屏上溢出显示不全
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => e[2] as Widget)),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  children: [
                    Text(e[0] as String, style: const TextStyle(fontSize: 22)),
                    const SizedBox(height: 4),
                    // 文字随宽度自适应，杜绝溢出
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(e[1] as String,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// 鼓励提示
class _TipCard extends StatelessWidget {
  const _TipCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = state.task;
    String text;
    if (t.checkedIn) {
      text = '今天已经点亮啦！明天见，连续打卡有护盾保护。';
    } else if (t.newDone >= t.targetNew && t.reviewDone >= t.targetReview) {
      text = '还差一次闯关就能打卡了，去练习场玩一局吧！';
    } else if (t.newDone >= t.targetNew) {
      text = '新词学完啦，别忘了把到期的复习做完。';
    } else {
      text = '每天一点点，滴水穿石。今天先从 5 条开始吧。';
    }
    return SectionCard(
      child: Row(
        children: [
          const Text('💡', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.inkSoft)),
          ),
        ],
      ),
    );
  }
}
/// 生疏内容列表弹层
Future<void> showUnfamiliarSheet(BuildContext context) async {
  final s = context.read<AppState>();
  final idioms = await s.repo.unfamiliarIdioms();
  final poems = await s.repo.unfamiliarPoems();
  if (!context.mounted) return;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (ctx, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.all(16),
        children: [
          const Text('生疏内容',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('这些内容自测或复习时出过错，明天会优先出现在任务和自测里；连续答对 2 次后自动移出。',
              style: TextStyle(fontSize: 12, color: AppColors.inkSoft, height: 1.5)),
          const SizedBox(height: 12),
          if (idioms.isEmpty && poems.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text('目前没有生疏内容，很棒！')),
            ),
          ...idioms.map((i) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(i.text,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                subtitle: Text(i.meaning,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12)),
                trailing: SmallTag(i.levelName),
              )),
          ...poems.map((p) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('《${p.title}》',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                subtitle: Text('〔${p.dynasty}〕${p.author}',
                    style: const TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.chevron_right, size: 18),
              )),
        ],
      ),
    ),
  );
}

/// 每日自测卡片
class _TestCard extends StatelessWidget {
  const _TestCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final done = state.testDoneToday;
    final score = state.testScore;
    return SectionCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const DailyTestPage()),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: (done ? AppColors.teal : AppColors.cinnabar)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(done ? '✓' : '📝',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('每日自测',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  done
                      ? '今天已测完，得分 $score 分'
                      : '今天还没自测 · ${state.passLine} 分及格',
                  style: TextStyle(
                    fontSize: 12,
                    color: done ? AppColors.teal : AppColors.inkSoft,
                    fontWeight: done ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}