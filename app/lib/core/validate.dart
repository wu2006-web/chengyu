/// 数据校验：内容入库前必须通过（PRD §4.4 第 3 步）。
library;

import 'pinyin_util.dart';

/// 校验问题
class ValidationIssue {
  const ValidationIssue(this.severity, this.target, this.message);
  final String severity; // error / warning
  final String target;
  final String message;

  @override
  String toString() => '[$severity] $target：$message';
}

/// 校验报告
class ValidationReport {
  ValidationReport(this.issues, this.checked);
  final List<ValidationIssue> issues;
  final int checked;

  List<ValidationIssue> get errors =>
      issues.where((e) => e.severity == 'error').toList();

  List<ValidationIssue> get warnings =>
      issues.where((e) => e.severity == 'warning').toList();

  bool get ok => errors.isEmpty;

  String get summary => '共检查 $checked 条，发现 ${errors.length} 个错误、${warnings.length} 个警告';
}

/// 数据校验器
class DataValidator {
  static const Set<String> validTones = {'褒义', '贬义', '中性'};

  /// 校验一批成语
  static ValidationReport validateIdioms(List<Map<String, Object?>> rows) {
    final issues = <ValidationIssue>[];
    final seen = <String>{};
    for (final r in rows) {
      final text = (r['text'] ?? '') as String;
      void err(String field, String msg) =>
          issues.add(ValidationIssue('error', text.isEmpty ? '(空词条)' : text, '$field：$msg'));
      void warn(String field, String msg) =>
          issues.add(ValidationIssue('warning', text, '$field：$msg'));

      if (text.isEmpty) {
        err('词条', '不能为空');
        continue;
      }
      if (seen.contains(text)) err('词条', '重复词条');
      seen.add(text);

      final chars = text.split('');
      if (chars.length < 3 || chars.length > 6) warn('词条', '字数异常（${chars.length} 字）');

      final pinyin = (r['pinyin'] ?? '') as String;
      if (pinyin.isEmpty) {
        err('拼音', '不能为空');
      } else {
        final syllables = pinyin.split(' ').where((e) => e.isNotEmpty).length;
        if (syllables != chars.length) {
          err('拼音', '音节数 $syllables 与字数 ${chars.length} 不一致');
        }
      }

      final meaning = (r['meaning'] ?? '') as String;
      if (meaning.isEmpty) {
        err('释义', '不能为空');
      } else if (meaning.length > 40) {
        warn('释义', '超过 40 字（${meaning.length}）');
      }

      if (((r['example1'] ?? '') as String).isEmpty) err('例句1', '不能为空');
      if (((r['story'] ?? '') as String).isEmpty) err('记忆故事', '不能为空');
      if (((r['source_quote'] ?? '') as String).isEmpty) warn('出处', '建议补全');

      final level = (r['level'] as int?) ?? 0;
      if (level < 1 || level > 4) err('难度', '必须是 1-4，实际 $level');

      final tone = (r['tone'] ?? '') as String;
      if (!validTones.contains(tone)) err('色彩', '必须是褒义/贬义/中性，实际 "$tone"');

      final keywords = (r['keywords'] ?? '') as String;
      if (keywords.isEmpty) warn('画面关键词', '建议补全');
    }
    return ValidationReport(issues, rows.length);
  }

  /// 校验一批古诗
  static ValidationReport validatePoems(List<Map<String, Object?>> rows) {
    final issues = <ValidationIssue>[];
    for (final r in rows) {
      final title = (r['title'] ?? '') as String;
      void err(String field, String msg) =>
          issues.add(ValidationIssue('error', title, '$field：$msg'));
      void warn(String field, String msg) =>
          issues.add(ValidationIssue('warning', title, '$field：$msg'));

      if (title.isEmpty) {
        err('标题', '不能为空');
        continue;
      }
      if (((r['author'] ?? '') as String).isEmpty) err('作者', '不能为空');
      if (((r['dynasty'] ?? '') as String).isEmpty) err('朝代', '不能为空');
      final lines = ((r['lines'] ?? '') as String).split('|').where((e) => e.isNotEmpty).toList();
      if (lines.isEmpty) err('正文', '不能为空');
      if (((r['translation'] ?? '') as String).isEmpty) err('译文', '不能为空');
      if (((r['notes'] ?? '') as String).isEmpty) warn('注释', '建议补全');
      final level = (r['level'] as int?) ?? 0;
      if (level < 1 || level > 4) err('难度', '必须是 1-4，实际 $level');
    }
    return ValidationReport(issues, rows.length);
  }

  /// 校验一组字符串是否都能转成拼音（用于导入扩展包）
  static bool convertible(String text) => isPinyinConvertible(text);
}