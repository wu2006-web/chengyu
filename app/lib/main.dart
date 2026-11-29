/// 字有成语 · 离线成语与古诗学习 App
/// 启动流程：初始化数据库 → 写入种子内容 → 恢复设置与打卡状态。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/db.dart';
import 'data/repository.dart';
import 'state/app_state.dart';
import 'ui/app.dart';
import 'ui/boot_error_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppDatabase db;
  try {
    db = await AppDatabase.open();
  } catch (e) {
    // 数据库打开失败时给出可操作的界面，而不是白屏
    runApp(BootErrorApp(message: ''));
    return;
  }
  final repo = Repository(db);
  final state = AppState(repo);
  runApp(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: const ZiYouApp(),
    ),
  );
  // 异步恢复设置、结算护盾与今日任务（异常已在 AppState 内兜底）
  await state.init();
}