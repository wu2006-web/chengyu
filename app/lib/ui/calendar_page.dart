/// 打卡日历：月视图热力图 + 某天回看。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/srs.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  DateTime month = DateTime.now();
  Map<String, DailyTask> tasks = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final from = DateTime(month.year, month.month, 1);
    final to = DateTime(month.year, month.month + 1, 0);
    final list = await s.repo.tasksBetween(from, to);
    if (!mounted) return;
    setState(() {
      tasks = {for (final t in list) t.date: t};
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final days = daysInMonth(month);
    final firstWeekday = DateTime(month.year, month.month, 1).weekday % 7;
    final checked = tasks.values.where((t) => t.checkedIn).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('打卡日历'),
        actions: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () {
              setState(() => month = DateTime(month.year, month.month - 1, 1));
              _load();
            },
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () {
              setState(() => month = DateTime(month.year, month.month + 1, 1));
              _load();
            },
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SectionCard(
                  child: Column(
                    children: [
                      Text('${month.year} 年 ${month.month} 月',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (final w in ['日', '一', '二', '三', '四', '五', '六'])
                            Expanded(
                              child: Center(
                                child: Text(w,
                                    style: TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: firstWeekday + days,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 7,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                        ),
                        itemBuilder: (context, i) {
                          if (i < firstWeekday) return const SizedBox();
                          final day = i - firstWeekday + 1;
                          final key = dateKey(DateTime(month.year, month.month, day));
                          final t = tasks[key];
                          final count = t?.newDone ?? 0;
                          final isToday = key == dateKey(DateTime.now());
                          return GestureDetector(
                            onTap: () => _showDay(key, t),
                            child: Container(
                              decoration: BoxDecoration(
                                color: _color(count, t?.checkedIn ?? false),
                                borderRadius: BorderRadius.circular(8),
                                border: isToday
                                    ? Border.all(color: AppColors.cinnabar, width: 2)
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text('$day',
                                      style: const TextStyle(
                                          fontSize: 13, fontWeight: FontWeight.w700)),
                                  if (count > 0)
                                    Text('$count',
                                        style: const TextStyle(fontSize: 10)),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      const Text('格子里的数字 = 当天学会的条数',
                          style: TextStyle(fontSize: 11, color: AppColors.inkSoft)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      StatTile(label: '本月打卡', value: '$checked 天'),
                      StatTile(label: '当前连胜', value: '${s.streak.current} 天'),
                      StatTile(label: '最长连胜', value: '${s.streak.longest} 天'),
                      StatTile(label: '护盾', value: '${s.streak.shieldCount}'),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Color _color(int count, bool checked) {
    if (count == 0 && !checked) return AppColors.paperDark;
    if (count >= 15) return AppColors.cinnabar.withValues(alpha: 0.75);
    if (count >= 8) return AppColors.cinnabar.withValues(alpha: 0.5);
    if (count >= 3) return AppColors.cinnabar.withValues(alpha: 0.28);
    return AppColors.cinnabar.withValues(alpha: 0.15);
  }

  void _showDay(String key, DailyTask? t) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(key),
        content: t == null
            ? const Text('这一天没有学习记录')
            : Text('新学 ${t.newDone} 条\n复习 ${t.reviewDone} 条\n'
                '闯关 ${t.gameDone} 次\n学习 ${t.minutes} 分钟\n'
                '${t.checkedIn ? '已打卡 ✓' : '未打卡'}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }
}