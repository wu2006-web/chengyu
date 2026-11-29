/// 平台服务：朗读、离线语音包、本地提醒、备份导入导出。
/// 全部在本机完成，不产生任何网络请求。
library;

import 'dart:io';

import 'package:archive/archive.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 朗读服务：优先使用离线语音包，缺失时回退系统 TTS。
class SpeechService {
  SpeechService._();
  static final SpeechService instance = SpeechService._();

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();
  bool _ready = false;

  /// 已安装的离线语音包类型：idiom / poem
  final Set<String> installedPacks = {};

  Future<void> init() async {
    if (_ready) return;
    try {
      await _tts.setLanguage('zh-CN');
      await _tts.setSpeechRate(0.42);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(false);
    } catch (_) {
      // 部分设备无中文引擎时静默降级
    }
    _ready = true;
  }

  /// 朗读一段文字：优先播放离线语音包，没有则回退系统 TTS
  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    final audio = await localAudio(text);
    if (audio != null) {
      try {
        await _player.stop();
        await _player.play(DeviceFileSource(audio.path));
        return;
      } catch (_) {
        // 播放失败则回退 TTS
      }
    }
    await init();
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  /// 离线语音包目录
  Future<Directory> packDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/voice_packs');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// 检查本地已导入的语音包（目录形式的包 + 单条 mp3 集合）
  Future<Set<String>> scanPacks() async {
    installedPacks.clear();
    try {
      final dir = await packDir();
      for (final e in dir.listSync()) {
        if (e is Directory) {
          installedPacks.add(e.uri.pathSegments.last);
        } else if (e is File && e.path.endsWith('.zpk')) {
          installedPacks.add(e.uri.pathSegments.last.split('.').first);
        }
      }
    } catch (_) {}
    return installedPacks;
  }

  /// 导入本地语音包文件（单条 mp3，文件名即词条）
  Future<String> importPack(String sourcePath, String packName) async {
    final dir = await packDir();
    final audioDir = Directory('${dir.path}/audio');
    if (!audioDir.existsSync()) audioDir.createSync(recursive: true);
    final target = File('${audioDir.path}/$packName.mp3');
    await File(sourcePath).copy(target.path);
    installedPacks.add('audio');
    return target.path;
  }

  /// 导入 zip 语音包：解压到 voice_packs/<包名>/
  ///
  /// 包内结构约定：manifest.json（可选）+ audio/*.mp3，mp3 文件名即词条。
  Future<String> importPackZip(String sourcePath, String packName) async {
    final dir = await packDir();
    final target = Directory('${dir.path}/$packName');
    if (target.existsSync()) target.deleteSync(recursive: true);
    target.createSync(recursive: true);
    final bytes = await File(sourcePath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final out = File('${target.path}/${entry.name}');
      out.parent.createSync(recursive: true);
      final content = entry.content;
      out.writeAsBytesSync(content as List<int>);
    }
    installedPacks.add(packName);
    return target.path;
  }

  /// 查找某个词条的离线音频
  Future<File?> localAudio(String text) async {
    try {
      final dir = await packDir();
      final safe = text.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final candidates = [
        File('${dir.path}/audio/$safe.mp3'),
      ];
      // zip 语音包里的 audio 目录
      for (final pack in installedPacks) {
        candidates.add(File('${dir.path}/$pack/audio/$safe.mp3'));
      }
      for (final f in candidates) {
        if (f.existsSync()) return f;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 离线包是否包含该词条
  Future<bool> hasOfflineVoice(String text) async =>
      (await localAudio(text)) != null;

  /// 删除语音包以回收空间
  Future<void> deletePack(String packName) async {
    final dir = await packDir();
    final d = Directory('${dir.path}/$packName');
    if (d.existsSync()) d.deleteSync(recursive: true);
    final f = File('${dir.path}/$packName.zpk');
    if (f.existsSync()) f.deleteSync();
    installedPacks.remove(packName);
  }

  /// 语音包占用的空间（字节）
  Future<int> packSize() async {
    try {
      final dir = await packDir();
      var total = 0;
      for (final e in dir.listSync()) {
        if (e is File) total += e.lengthSync();
      }
      return total;
    } catch (_) {
      return 0;
    }
  }
}

/// 备份服务：导出/导入学习数据（家长中心与设置页使用）
class BackupService {
  BackupService._();
  static final BackupService instance = BackupService._();

  Future<Directory> backupDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/backups');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// 列出本机已有的备份文件
  Future<List<File>> listBackups() async {
    final dir = await backupDir();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.zybak'))
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  /// 导出数据库副本并返回文件
  Future<File> exportDb(String dbPath) async {
    final dir = await backupDir();
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('.', '')
        .substring(0, 15);
    final target = File('${dir.path}/学习备份_$stamp.zybak');
    await File(dbPath).copy(target.path);
    return target;
  }

  /// 通过系统分享发送备份文件
  Future<void> share(File file) async {
    await Share.shareXFiles(
      [XFile(file.path)],
      subject: '字有成语 · 学习数据备份',
    );
  }
}