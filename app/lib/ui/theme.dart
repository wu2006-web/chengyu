/// 视觉规范：米白卡纸 + 墨黑 + 朱砂红，适配四年级阅读。
library;

import 'package:flutter/material.dart';

class AppColors {
  static const ink = Color(0xFF1F2328);
  static const inkSoft = Color(0xFF4A5158);
  static const paper = Color(0xFFFBF7EF);
  static const paperDark = Color(0xFFF3EDE1);
  static const cinnabar = Color(0xFFC0392B);
  static const teal = Color(0xFF2E7D77);
  static const amber = Color(0xFFE08E0B);
  static const line = Color(0xFFE3DACA);
  static const night = Color(0xFF16181C);
  static const nightCard = Color(0xFF23262B);
}

/// 字号档位（PRD FR-11）
enum FontScale { standard, large, xlarge, xxlarge }

extension FontScaleValue on FontScale {
  double get value => const {
        FontScale.standard: 1.0,
        FontScale.large: 1.15,
        FontScale.xlarge: 1.3,
        FontScale.xxlarge: 1.45,
      }[this]!;

  String get label => const {
        FontScale.standard: '标准',
        FontScale.large: '大',
        FontScale.xlarge: '特大',
        FontScale.xxlarge: '超大',
      }[this]!;
}

ThemeData buildTheme({FontScale scale = FontScale.standard, bool dark = false}) {
  final base = dark ? ThemeData.dark() : ThemeData.light();
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.cinnabar,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? AppColors.night : AppColors.paper,
    textTheme: base.textTheme.apply(fontSizeFactor: scale.value),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? AppColors.night : AppColors.paper,
      foregroundColor: dark ? Colors.white : AppColors.ink,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        color: dark ? Colors.white : AppColors.ink,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: dark ? AppColors.nightCard : Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: dark ? Colors.white10 : AppColors.line),
      ),
      margin: EdgeInsets.zero,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? AppColors.nightCard : Colors.white,
      indicatorColor: AppColors.cinnabar.withValues(alpha: 0.12),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 12 * scale.value, fontWeight: FontWeight.w600),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: TextStyle(fontSize: 16 * scale.value, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: TextStyle(fontSize: 16 * scale.value, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? Colors.white10 : AppColors.paperDark,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  );
}