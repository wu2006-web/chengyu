# 字有成语 · Ziyou Chengyu

面向小学四年级左右孩子的**完全离线**成语与古诗学习 App（Android 首发）。

每天十分钟：学新 → 复习 → 闯关 → 打卡，把成语和古诗真正记住。

---

## 开发协作约束（强制）

> 本节对所有在本仓库上改动的人生效——人工开发与 AI 助手同等适用。
> AI 助手侧的可执行版本在 `.codebuddy/rules/`，由 IDE 自动加载。

**不要拿到需求就直接改代码。** 必须按下面三步走：

1. **先弄懂需求**：读代码、读 `docs/`，把需求落到具体的功能点、数据口径与边界条件上；
   有歧义先问清楚，不要靠猜补全。
2. **再出方案**：给出可执行的实现方案——改哪些文件、数据怎么流转、
   兼容性怎么处理、用什么口径验证。多种可行做法时给选项 + 推荐，让你来选。
3. **请我确认**：方案先给我看，**拿到明确同意后**才动手写代码、改文件、建分支或出包。

未经确认不得进入第 3 步。方案需要调整时，同步更新方案再确认，不要「边做边改方案」。

### 可以直接执行的情况

- **只读操作**：查阅代码、检索内容、看日志、`git status` / `git diff` / `git log`。
- **已明确指定执行内容的指令**：用户已经说清「改哪里、改成什么」时视为已确认，
  直接执行（例如「把这条约束写进 README.md」「把这个函数重命名为 xxx」）。

### 改动收尾

- 改完必须自检：`flutter analyze` + `flutter test`，并**如实**报告结果（有失败就说失败）。
- 涉及产品行为的改动，同步更新 `docs/01-设计需求方案.md`、`docs/02-开发说明.md`。
- 不擅自改版本号、不擅自出包、不擅自提交；需要时先说明，等指示。

完整规则（含红线操作清单、验证纪律）见 `.codebuddy/rules/workflow.md`。

---

## 特点

- **完全离线**：无账号、无服务器、无广告、无内购；应用不申请 `INTERNET` 权限
- **多档案**：家庭内多个孩子各自建档，学习数据按 `profile_id` 完全隔离
- **间隔重复**：SM-2 变体，阶梯 1/2/4/8/15/30/60 天，掌握度量化评估
- **每日自测**：只抽已学内容，80 分及格；不及格进入生疏库，次日加强，连对 2 次才移出
- **近义/反义成对记忆**：库内关系自动双向化，配对游戏把「成对记忆」变成可玩的形式
- **默写判分**：LCS 对齐 + 声调校验 + 同音字提示 + 漏字/多字识别
- **难度混合学习**：每天新学以「主粮 + 挑战题」组卷，挑战题从更高级别轮转抽取，L3/L4 提前出现，比例可配；家长测试可加「超前挑战题」检验真实水平
- **14 种题型**：看义选词、缺字填空、拼音选词、排序成句、听音识义、默写成语、诗句填空、听写诗句、作者是谁、下一句是什么、这是什么诗、近义选词、反义选词、例句填空

## 目录结构

```
app/                Flutter 工程（Android）
├─ lib/core/        纯 Dart 逻辑：间隔重复、判分、出题、组卷、近反义关系
├─ lib/data/        数据模型、SQLite、仓储层、种子内容与导入管道
├─ lib/services/    朗读、离线语音包、本地提醒、备份
├─ lib/state/       全局状态（ChangeNotifier）
├─ lib/ui/          页面层
├─ test/            单元测试 + SQLite 集成测试（156 项）
└─ tool/            内容导入管道与统计工具
docs/               设计需求方案、开发说明、构建出包、线上问题排查手册、内容批量扩充指南
dist/               交付说明（安装包不入库）
```

## 开发

```bash
cd app
flutter pub get
flutter analyze     # 静态检查
flutter test        # 156 项测试
```

> **Windows 测试的 sqlite3 原生库**：测试用的 `sqflite_common_ffi` 需要 `sqlite3.dll`。
> 本仓库已配置 `hooks: user_defines: sqlite3: source: system`，把官方 `sqlite3.dll`
> 放到 `app/` 目录即可（例如从任意 Python 安装的 `DLLs/sqlite3.dll` 复制）。
> 该 dll 不入库（见 `.gitignore`）。Android 生产包不依赖它 —— `dart:sqlite3`
> 只在 dev 依赖中，构建正式包时该 hook 不会执行。

## 图标

```bash
cd app
python tool/icon_gen.py     # 生成全部 mipmap 资源与品牌图
```

- **主推方案**：`assets/branding/icon_zi_seal.png` —— 米白底 + 华文行楷「字」+ 朱砂印
- **备选方案**：`assets/branding/icon_libaishen.png` —— 诗人剪影（斗笠、侧影、酒杯）
- 输出到 `android/app/src/main/res/mipmap-*/`（含自适应图标前景与传统图标）

换图标只需改 `android/app/src/main/AndroidManifest.xml` 里的 `android:icon` 指向。

### 内容扩充

```bash
# 1) 按模板准备管道分隔文本（字段顺序见 tool/import_idioms.dart 的 fields）
# 2) 校验并生成 Dart 数据文件（字段缺失/难度越界/词条重复会拒绝生成）
dart run tool/import_idioms.dart 新增批次.txt lib/data/seed/batch8.dart
# 3) 在 lib/data/seed/loader.dart 中挂载
# 4) 查看近义/反义配对数量
dart run tool/stat_pairs.dart
```

## 出包

需要 JDK 17 与 Android SDK，详见 `docs/03-构建与出包说明.md`。

```bash
flutter build apk --release                                        # 通用版
cd android && ./gradlew assembleRelease -PabiFilters=arm64-v8a -Ptarget-platform=android-arm64 --no-configuration-cache
flutter build appbundle --release                                   # AAB
```

> 签名密钥与口令**不入库**，需自行配置 `android/key.properties` 与 keystore。

## IDE 使用（Git 图标与右键菜单）

本仓库根目录即 Git 仓库根（`.git/`）。要让 IDE 正确显示 Git 状态图标与右键菜单：

1. **用仓库根打开项目**：双击 `chengyu.code-workspace`，或在 IDE 里选择「打开文件夹」选 `test/`（不要只开 `app/`）
2. **让 IDE 重新加载**：`Ctrl+Shift+P` → `Developer: Reload Window`
3. **确认 Git 扩展已启用**：扩展面板搜 `Git`，确保 `vscode.git` 已启用；Dart 支持搜 `Dart Code`
4. **查看改动**：左侧活动栏的「源代码管理」图标（`Ctrl+Shift+G`），默认树状视图
5. 文件树里的 `M`（已修改）/`U`（未跟踪）标记即由 Git 扩展提供

项目已内置 `.vscode/settings.json`（显式开启 `git.enabled`、固定 git 可执行路径、
允许检测子目录仓库、显式显示 `.git`）与 `.vscode/extensions.json`（推荐扩展）。

> 若 IDE 仍不显示，按下面顺序自查：
>
> 1. **重新加载窗口**：`Ctrl+Shift+P` → `Developer: Reload Window`
>    （新加的 `.vscode/settings.json` 必须重载后才生效）
> 2. **确认工作区是仓库根**：命令面板执行 `Git: Set Repository`，
>    应指向 `C:\Users\Administrator\CodeBuddy\test`
> 3. **看扩展日志**（最直接）：`%APPDATA%\CodeBuddy CN\logs\<最新时间戳>\window1\exthost\vscode.git\Git.log`
>    - 出现 `git status -z -uall` / `git for-each-ref` → 扩展**已正常工作**，只是界面没刷新
>    - 出现 `fatal: not a git repository` → 打开的目录不是仓库根
> 4. **Git 扩展是内置的**（`git` / `git-base` / `github`），无需额外安装；
>    若被禁用，在扩展面板搜 `Git` 启用
>
> 本项目已把 `git.enabled`、`git.path`、仓库自动检测、SCM 树状视图等同时写入
> `.vscode/settings.json`（项目级）与 IDE 用户级设置，对所有项目生效。

## 文档

| 文档 | 内容 |
|---|---|
| [docs/01-设计需求方案.md](docs/01-设计需求方案.md) | 需求与设计：功能需求、算法、数据模型、验收标准 |
| [docs/02-开发说明.md](docs/02-开发说明.md) | 工程结构、运行方式、内容扩充流程、已知限制 |
| [docs/03-构建与出包说明.md](docs/03-构建与出包说明.md) | 从零搭环境、12 个踩过的坑与解法、签名与瘦身 |
| [docs/04-线上问题排查手册.md](docs/04-线上问题排查手册.md) | 故障排查路径与标准动作 |
| [docs/05-内容批量扩充指南.md](docs/05-内容批量扩充指南.md) | **批量加内容到 2000+ 的完整操作手册** |