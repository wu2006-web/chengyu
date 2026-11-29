/// 家长周报：生成可分享的长图。
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'theme.dart';

class WeeklyReportPage extends StatefulWidget {
  const WeeklyReportPage({super.key});

  @override
  State<WeeklyReportPage> createState() => _WeeklyReportPageState();
}

class _WeeklyReportPageState extends State<WeeklyReportPage> {
  final GlobalKey _key = GlobalKey();
  Map<String, Object?> stats = {};
  List<DailyTask> tasks = [];
  List<Idiom> wrongs = [];
  bool loading = true;

  /// 统计区间：近 7 天 / 近 30 天 / 近 90 天（约一学期）
  int days = 7;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final now = DateTime.now();
    final st = await s.repo.stats(now);
    final t = await s.repo.recentTasks(days, now);
    final w = await s.repo.wrongIdioms(limit: 5);
    if (!mounted) return;
    setState(() {
      stats = st;
      tasks = t;
      wrongs = w;
      loading = false;
    });
  }

  /// 截图并分享
  Future<void> _export() async {
    try {
      final boundary =
          _key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/字有成语_周报_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      await Share.shareXFiles(
        [XFile(file.path)],
        text: '孩子这一周的学习报告',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导出失败：$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('学习周报'),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share),
            onPressed: loading ? null : _export,
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: RepaintBoundary(
                key: _key,
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _header(),
                      const SizedBox(height: 18),
                      _statRow(),
                      const SizedBox(height: 18),
                      _chart(),
                      const SizedBox(height: 18),
                      _wrongSection(),
                      const SizedBox(height: 18),
                      _advice(),
                      const SizedBox(height: 12),
                      const Divider(),
                      const SizedBox(height: 8),
                      const Text('字有成语 · 离线学习报告（数据全部来自本机）',
                          style:
                              TextStyle(fontSize: 11, color: AppColors.inkSoft)),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
  Widget _header() {
    final now = DateTime.now();
    final label = days <= 7 ? '最近 7 天' : (days <= 30 ? '最近 30 天' : '最近 90 天');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(days <= 7 ? '学习周报' : '学习阶段报告',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('${now.year} 年 ${now.month} 月 · $label',
            style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
      ],
    );
  }

  Widget _statRow() {
    final tiles = [
      ('学习天数', '${stats['activeDays'] ?? 0} 天'),
      ('新学成语', '${stats['newTotal'] ?? 0} 条'),
      ('复习次数', '${stats['reviewTotal'] ?? 0} 次'),
      ('连续打卡', '${stats['streak'] ?? 0} 天'),
    ];
    return Wrap(
      spacing: 20,
      runSpacing: 12,
      children: tiles
          .map((t) => SizedBox(
                width: 120,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.$1, style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                    Text(t.$2,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ],
                ),
              ))
          .toList(),
    );
  }

  Widget _chart() {
    if (tasks.isEmpty) {
      return const Text('最近 7 天还没有学习记录',
          style: TextStyle(fontSize: 13, color: AppColors.inkSoft));
    }
    // 区间较长时按周聚合，避免柱子过密
    final bars = days <= 7
        ? tasks
            .map((t) => {
                  'label': t.date.substring(5),
                  'value': t.newDone + t.reviewDone,
                  'checked': t.checkedIn,
                })
            .toList()
        : _aggregateByWeek(tasks);
    final maxValue = bars
        .map((e) => e['value'] as int)
        .fold<int>(0, (a, b) => a > b ? a : b)
        .clamp(1, 9999);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('每日学习量（条）',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        SizedBox(
          height: 110,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: bars.map((t) {
              final v = t['value'] as int;
              final h = 90 * v / maxValue;
              final checked = t['checked'] as bool;
              return Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('$v', style: const TextStyle(fontSize: 10)),
                    const SizedBox(height: 2),
                    Container(
                      width: 18,
                      height: h < 4 ? 4 : h,
                      decoration: BoxDecoration(
                        color: checked ? AppColors.teal : AppColors.cinnabar,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(t['label'] as String,
                        style: const TextStyle(fontSize: 9, color: AppColors.inkSoft)),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  /// 按周聚合（每 7 天一组）
  List<Map<String, Object?>> _aggregateByWeek(List<DailyTask> list) {
    final out = <Map<String, Object?>>[];
    for (var i = 0; i < list.length; i += 7) {
      final chunk = list.skip(i).take(7).toList();
      if (chunk.isEmpty) continue;
      final value = chunk.fold<int>(0, (a, t) => a + t.newDone + t.reviewDone);
      final checked = chunk.any((t) => t.checkedIn);
      out.add({
        'label': chunk.first.date.substring(5),
        'value': value,
        'checked': checked,
      });
    }
    return out;
  }

  Widget _wrongSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('需要加强的成语',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (wrongs.isEmpty)
          const Text('暂无错题，状态很好',
              style: TextStyle(fontSize: 13, color: AppColors.inkSoft))
        else
          for (final w in wrongs)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('· ${w.text}　${w.meaning}',
                  style: const TextStyle(fontSize: 13, height: 1.6)),
            ),
      ],
    );
  }

  Widget _advice() {
    final streak = (stats['streak'] as int?) ?? 0;
    final active = (stats['activeDays'] as int?) ?? 0;
    final mins = (stats['minutes'] as int?) ?? 0;
    final avg = active == 0 ? 0 : mins ~/ active;
    final buf = StringBuffer();
    if (streak >= 7) {
      buf.write('已连续 $streak 天，学习习惯正在形成，保持节奏就好。');
    } else if (active == 0) {
      buf.write('最近还没有学习记录，可以先从每天 5 条开始，降低门槛更容易坚持。');
    } else {
      buf.write('最近 7 天学习了 $active 天，平均每天 $avg 分钟。');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('给家长的建议',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(buf.toString(),
            style: const TextStyle(fontSize: 13, height: 1.7, color: AppColors.inkSoft)),
      ],
    );
  }
}