# 字有成语 · Ziyou Chengyu

面向小学四年级左右孩子的**完全离线**成语与古诗学习 App（Android 首发，Flutter）。
每天十分钟：学新 → 复习 → 闯关 → 打卡。

---

## 先读这些（按需）

需求与设计见 @docs/01-设计需求方案.md
工程结构与内容扩充流程见 @docs/02-开发说明.md
出包流程与踩过的坑见 @docs/03-构建与出包说明.md
线上故障排查见 @docs/04-线上问题排查手册.md
批量加内容操作手册见 @docs/05-内容批量扩充指南.md
开发协作约束见 @.codebuddy/rules/workflow.md

---

## 常用命令

```bash
cd app
flutter pub get
flutter analyze          # 期望 No issues found!
flutter test             # 期望 All tests passed!
dart run tool/stats.dart # 内容存量统计（成语/古诗分级条数）
```

出包见 `docs/03` 与 `.codebuddy/rules/release.md`，**不要凭记忆拼命令**。

---

## 目录结构

```
app/                Flutter 工程
├─ lib/core/        纯 Dart 逻辑：间隔重复、判分、出题、组卷、近反义关系
├─ lib/data/        数据模型、SQLite、仓储层、种子内容与导入管道
├─ lib/services/    朗读、离线语音包、本地提醒、备份
├─ lib/state/       全局状态（ChangeNotifier）
├─ lib/ui/          页面层
├─ test/            单元测试 + SQLite 集成测试
└─ tool/            内容导入管道与统计工具
docs/               设计需求方案、开发说明、构建出包、问题排查、内容扩充
dist/               交付说明（安装包不入库，只 README-交付说明.md 入库）
```

---

## 关键不变量（改代码前先确认没破坏）

| 不变量 | 依据 |
|---|---|
| **不申请 INTERNET 权限**——APK 只能有 `POST_NOTIFICATIONS`、`VIBRATE`、`DYNAMIC_RECEIVER_NOT_EXPORTED` 三条 | `docs/04`、实测 `aapt2 dump badging` |
| **内容库唯一来源是 `app/lib/data/seed/`**，只能由 `tool/` 管道生成 | `.codebuddy/rules/content.md` |
| **词条重复会导致启动崩溃**（`idiom.text` / `poem.title` 是 UNIQUE） | `app/lib/data/db.dart` |
| **已学判定是 `review_state.reps > 0`**，不是「有行就算学过」 | `app/lib/data/repository.dart` |
| **升版本号要同步四处**：pubspec.yaml、app_info.dart 回退值、local.properties、dart-defines | `.codebuddy/rules/release.md` |
| **学习数据本地存储且按 profile_id 隔离**；备份以词条文本为键，跨版本不错位 | `app/lib/data/backup.dart` |
| **难度分层 1~4**，成语与古诗各自独立计算前沿级别 | `app/lib/data/models.dart` |

---

## 技术栈

Flutter 3.44.1 / Dart 3.12 · sqflite · provider · flutter_tts · flutter_local_notifications ·
share_plus · file_picker · audioplayers · archive · pinyin

无网络权限、无账号、无服务器。内容与学习数据全部留在本机。
