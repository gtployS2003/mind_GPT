import 'package:flutter/material.dart';

class AppTheme {
  // โทนสีให้ออกพาสเทลตามตัวอย่าง
  static const Color primary = Color(0xFFAEC4FF); // ปุ่มฟ้าอ่อน
  static const Color primaryDark = Color(0xFF8FA8F0);
  static const Color bg = Color(0xFFF2F2F2); // พื้นหลังจอ
  static const Color text = Colors.black;

  static final light = ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: bg,
    fontFamily: 'Sarabun',
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      onPrimary: bg,
      background: bg,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppTheme.bg,
      hintStyle: const TextStyle(color: Colors.black54),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide(color: primary.withOpacity(.6)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide(color: primary.withOpacity(.6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: const BorderSide(color: primaryDark, width: 2),
      ),
    ),
  );
}
