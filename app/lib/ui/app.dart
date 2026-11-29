/// 应用外壳：主题、底部导航、登录门禁。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'collection_page.dart';
import 'home_page.dart';
import 'learn_page.dart';
import 'login_page.dart';
import 'my_page.dart';
import 'theme.dart';

class ZiYouApp extends StatelessWidget {
  const ZiYouApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, s, _) {
        return MaterialApp(
          title: '字有成语',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(scale: s.fontScale, dark: false),
          darkTheme: buildTheme(scale: s.fontScale, dark: true),
          themeMode: s.themeMode,
          home: const AppShell(),
        );
      },
    );
  }
}

/// 加载页：超过 8 秒仍未完成则给出重试入口，避免无限转圈
class _LoadingGate extends StatefulWidget {
  const _LoadingGate({required this.state});
  final AppState state;

  @override
  State<_LoadingGate> createState() => _LoadingGateState();
}

class _LoadingGateState extends State<_LoadingGate> {
  bool slow = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 8), () {
      if (mounted) setState(() => slow = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            const Text('正在准备学习内容…', style: TextStyle(fontSize: 14)),
            if (slow) ...[
              const SizedBox(height: 10),
              const Text('加载比平时久，可以重试一次',
                  style: TextStyle(fontSize: 12, color: AppColors.inkSoft)),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () async {
                  setState(() => slow = false);
                  await widget.state.init();
                },
                child: const Text('重试'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 初始化出错页
class _InitErrorView extends StatelessWidget {
  const _InitErrorView({required this.state, required this.message});
  final AppState state;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('😕', style: TextStyle(fontSize: 44)),
              const SizedBox(height: 10),
              const Text('启动时出了点问题',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.inkSoft, height: 1.5)),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () async {
                  await state.init();
                },
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 主框架：未登录时展示档案选择页，登录后展示主界面
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (s.loading) {
      return _LoadingGate(state: s);
    }
    if (s.initError != null) {
      return _InitErrorView(state: s, message: s.initError!);
    }
    if (!s.isLoggedIn) {
      return const LoginPage();
    }
    final pages = [
      const HomePage(),
      const LearnPage(),
      const CollectionPage(),
      const MyPage(),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: '今日'),
          NavigationDestination(
              icon: Icon(Icons.school_outlined),
              selectedIcon: Icon(Icons.school),
              label: '学习'),
          NavigationDestination(
              icon: Icon(Icons.grid_view_outlined),
              selectedIcon: Icon(Icons.grid_view),
              label: '图鉴'),
          NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: '我的'),
        ],
      ),
    );
  }
}