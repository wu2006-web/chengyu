/// 启动失败兜底页：数据库打不开时给出原因与「重试 / 重置数据」操作，
/// 避免用户只看到白屏或一直转圈。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/db.dart';
import '../data/repository.dart';
import '../state/app_state.dart';
import 'app.dart';

class BootErrorApp extends StatefulWidget {
  const BootErrorApp({super.key, required this.message});

  final String message;

  @override
  State<BootErrorApp> createState() => _BootErrorAppState();
}

class _BootErrorAppState extends State<BootErrorApp> {
  bool working = false;

  Future<void> _retry({bool reset = false}) async {
    setState(() => working = true);
    try {
      if (reset) await AppDatabase.destroy();
      final db = await AppDatabase.open();
      final repo = Repository(db);
      final state = AppState(repo);
      if (!mounted) return;
      runApp(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: const ZiYouApp(),
        ),
      );
      await state.init();
    } catch (e) {
      if (!mounted) return;
      setState(() => working = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('仍然失败：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('😕', style: TextStyle(fontSize: 46)),
                const SizedBox(height: 12),
                const Text('数据没能正常打开',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(widget.message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12, color: Colors.black54, height: 1.5)),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: working ? null : () => _retry(),
                  child: Text(working ? '处理中…' : '重试'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: working ? null : () => _retry(reset: true),
                  child: const Text('重置本地数据并重试'),
                ),
                const SizedBox(height: 12),
                const Text('重置会清空本机的学习记录，\n但不会影响成语与古诗内容库。',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: Colors.black45)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}