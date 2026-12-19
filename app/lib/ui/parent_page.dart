/// 家长中心：学习数据 + 周报（口令进入）。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'parent_test_page.dart';
import 'report_page.dart';
import 'theme.dart';
import 'widgets.dart';

class ParentPage extends StatefulWidget {
  const ParentPage({super.key});

  @override
  State<ParentPage> createState() => _ParentPageState();
}

class _ParentPageState extends State<ParentPage> {
  bool unlocked = false;
  Map<String, Object?> stats = {};
  List<DailyTask> tasks = [];
  List<Idiom> wrongs = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final st = await s.repo.stats(DateTime.now());
    final t = await s.repo.recentTasks(7, DateTime.now());
    final w = await s.repo.wrongIdioms(limit: 10);
    if (!mounted) return;
    setState(() {
      stats = st;
      tasks = t;
      wrongs = w;
      loading = false;
    });
  }

  Future<void> _askPassword() async {
    final s = context.read<AppState>();
    final code = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('家长中心'),
        content: TextField(
          controller: code,
          decoration: InputDecoration(hintText: '请输入家长口令'),
          keyboardType: TextInputType.number,
          obscureText: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(code.text.trim() == s.parentPin),
            child: const Text('进入'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) setState(() => unlocked = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!unlocked) {
      return Scaffold(
        appBar: AppBar(title: const Text('家长中心')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('👨‍👩‍👧', style: TextStyle(fontSize: 46)),
                const SizedBox(height: 12),
                const Text('这里是给爸爸妈妈看的：\n学习时长、掌握情况、错题与周报。',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, height: 1.6, color: AppColors.inkSoft)),
                const SizedBox(height: 18),
                FilledButton(onPressed: _askPassword, child: const Text('输入口令进入')),
              ],
            ),
          ),
        ),
      );
    }
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('家长中心')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                _statsCard(),
                const SizedBox(height: 12),
                _testCard(),
                const SizedBox(height: 12),
                _reportCard(),
                const SizedBox(height: 12),
                _pinCard(s),
                const SizedBox(height: 12),
                _wrongCard(),
                const SizedBox(height: 12),
                _adviceCard(),
                const SizedBox(height: 12),
                _difficultyCard(),
                const SizedBox(height: 12),
                _targetCard(),
              ],
            ),
    );
  }
  /// 修改家长口令
  Widget _pinCard(AppState s) {
    return SectionCard(
      child: Row(
        children: [
          const Icon(Icons.key_outlined, size: 20),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('家长口令',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: () => _changePin(s),
            child: const Text('修改'),
          ),
        ],
      ),
    );
  }

  Future<void> _changePin(AppState s) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('修改家长口令'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: const InputDecoration(hintText: '输入 4 位数字，留空则不启用校验'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final pin = ctrl.text.trim();
    await s.setParentPin(pin.isEmpty ? '1234' : pin);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(pin.isEmpty ? '已恢复默认口令 1234' : '家长口令已更新')),
    );
  }

  Widget _testCard() {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('学习成果测试',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('从孩子已经学过的成语里，按 L1-L4 四个级别随机抽题，'
              '测试掌握程度，答错的会自动进错题本。\n'
              '还可以加入「超前挑战题」，从还没学过的 L3/L4 里抽题，检验真实水平。',
              style: TextStyle(fontSize: 13, color: AppColors.inkSoft, height: 1.6)),
          const SizedBox(height: 10),
          FilledButton.icon(
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('开始分级测试'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ParentTestPage()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _reportCard() {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('周报',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('生成一张可分享的学习周报长图，发给老师或家人。',
              style: TextStyle(fontSize: 13, color: AppColors.inkSoft, height: 1.6)),
          const SizedBox(height: 10),
          FilledButton.icon(
            icon: const Icon(Icons.ios_share),
            label: const Text('生成周报图片'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WeeklyReportPage()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statsCard() {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('最近 7 天',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              StatTile(
                  label: '学习天数',
                  value: '${stats['activeDays'] ?? 0} 天',
                  hint: '打卡 ${stats['checkedDays'] ?? 0} 天'),
              StatTile(
                  label: '新学', value: '${stats['newTotal'] ?? 0}', hint: '条成语'),
              StatTile(
                  label: '复习', value: '${stats['reviewTotal'] ?? 0}', hint: '次'),
              StatTile(
                  label: '时长', value: '${stats['minutes'] ?? 0}', hint: '分钟'),
            ],
          ),
          const SizedBox(height: 12),
          for (final t in tasks)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 80,
                    child: Text(t.date.substring(5),
                        style: const TextStyle(fontSize: 12)),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: t.progress.clamp(0, 1),
                        minHeight: 10,
                        backgroundColor: AppColors.paperDark,
                        color: t.checkedIn ? AppColors.teal : AppColors.cinnabar,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 90,
                    child: Text('新${t.newDone} 复${t.reviewDone}',
                        style: const TextStyle(fontSize: 11, color: AppColors.inkSoft)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _wrongCard() {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('最需要加强的 10 个',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (wrongs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('暂时没有错题，很棒！',
                  style: TextStyle(fontSize: 13, color: AppColors.inkSoft)),
            ),
          ...wrongs.map((i) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(i.text,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                subtitle: Text(i.meaning,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12)),
              )),
        ],
      ),
    );
  }

  Widget _adviceCard() {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('建议', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(_advice(),
              style: const TextStyle(fontSize: 13, height: 1.7)),
        ],
      ),
    );
  }

  Widget _targetCard() {
    final s = context.watch<AppState>();
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('学习量设置',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          for (final n in [10, 15, 20, 30, 40])
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              onTap: () => s.setDailyTarget(n),
              title: Text('每天新学 $n 条', style: const TextStyle(fontSize: 14)),
              trailing: Icon(
                s.dailyNewTarget == n
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: s.dailyNewTarget == n
                    ? AppColors.teal
                    : AppColors.inkSoft,
              ),
            ),
        ],
      ),
    );
  }

  /// 难度配比：每天新学的内容里掺多少更高级别的挑战题
  Widget _difficultyCard() {
    final s = context.watch<AppState>();
    const options = [0.0, 0.2, 0.4];
    const labels = ['不混入', '20%', '40%'];
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('难度配比',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            '每天新学 ${s.dailyNewTarget} 条时，其中掺入多少更高级别（L3/L4）的挑战题。\n'
            '掺入后每天的难度不再单一，孩子也能提前接触拓展内容。',
            style: const TextStyle(fontSize: 13, height: 1.6, color: AppColors.inkSoft),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < options.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              onTap: () => s.setChallengeRatio(options[i]),
              title: Text(
                labels[i] == '不混入'
                    ? '不混入（只学当前级别）'
                    : '混入 ${labels[i]}（约 ${(s.dailyNewTarget * options[i]).round()} 条挑战题）',
                style: const TextStyle(fontSize: 14),
              ),
              trailing: Icon(
                (s.challengeRatio - options[i]).abs() < 0.001
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: (s.challengeRatio - options[i]).abs() < 0.001
                    ? AppColors.teal
                    : AppColors.inkSoft,
              ),
            ),
        ],
      ),
    );
  }

  String _advice() {
    final streak = (stats['streak'] as int?) ?? 0;
    final active = (stats['activeDays'] as int?) ?? 0;
    final mins = (stats['minutes'] as int?) ?? 0;
    final avg = active == 0 ? 0 : mins ~/ active;
    final buf = StringBuffer();
    if (streak >= 7) {
      buf.write('已连续 $streak 天，习惯正在形成，保持这个节奏就好。');
    } else if (active == 0) {
      buf.write('最近 7 天还没有学习记录，先从每天 5 条开始，降低门槛更容易坚持。');
    } else {
      buf.write('最近 7 天学习了 $active 天，平均每天 $avg 分钟。');
    }
    if ((stats['masteredIdiom'] as int? ?? 0) < 20) {
      buf.write('掌握度达标（≥80）的成语还不多，复习比多学新词更重要，建议每天先做完复习。');
    }
    return buf.toString();
  }
}