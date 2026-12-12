/// 平台服务：朗读、离线语音包、本地提醒、备份导入导出。
/// 全部在本机完成，不产生任何网络请求。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/backup.dart' show kBackupExtension;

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
///
/// 注意：备份的**学习数据**由 [LearningBackup]（data/backup.dart）负责，
/// 这里只做平台相关的文件选择、保存与分享。
class BackupService {
  BackupService._();
  static final BackupService instance = BackupService._();

  /// 临时工作目录（分享备份文件时先落盘到这里）
  Future<Directory> backupDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/backups');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// 导出学习数据并保存到**用户指定的位置**。
  ///
  /// 走系统文件选择器（SAF），用户可存到「文件」、网盘、微信收藏等
  /// 应用私有目录之外的位置 —— 这样卸载重装后备份文件依然存在。
  ///
  /// 返回保存路径；用户取消则返回 null。
  Future<String?> exportToUserLocation(String json, {String? suggestedName}) async {
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('.', '')
        .substring(0, 15);
    final name = suggestedName ?? '字有成语_学习备份_$stamp.$kBackupExtension';
    final path = await FilePicker.saveFile(
      dialogTitle: '保存学习数据备份',
      fileName: name,
      type: FileType.any,
      allowedExtensions: [kBackupExtension],
      bytes: Uint8List.fromList(utf8.encode(json)),
    );
    return path;
  }

  /// 让用户选择一个备份文件，返回其路径
  Future<String?> pickBackupFile() async {
    final res = await FilePicker.pickFiles(
      dialogTitle: '选择备份文件',
      type: FileType.custom,
      allowedExtensions: [kBackupExtension],
    );
    if (res == null || res.files.isEmpty) return null;
    return res.files.first.path;
  }

  /// 通过系统分享发送备份内容。
  ///
  /// 分享出去的文件落在用户选择的应用里（微信收藏、网盘、邮件…），
  /// 这些位置不在 App 私有目录内，重装后依然存在。
  Future<void> shareJson(String json) async {
    final dir = await backupDir();
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('.', '')
        .substring(0, 15);
    final target = File('${dir.path}/字有成语_学习备份_$stamp.$kBackupExtension');
    await target.writeAsString(json, flush: true);
    await Share.shareXFiles(
      [XFile(target.path)],
      subject: '字有成语 · 学习数据备份',
    );
  }
}