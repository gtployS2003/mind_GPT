import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;

class Env {
  /// เรียกครั้งเดียวใน main() เพื่อโหลด .env (ถ้ามี)
  static Future<void> load() async {
    try {
      // ป้องกัน production เผลอแพ็ค .env จริง (ถ้าอยากเข้มงวด)
      if (!kReleaseMode) {
        await dotenv.load(fileName: ".env");
      }
    } catch (_) {
      // ถ้าไม่พบไฟล์ก็ปล่อยผ่าน จะไปใช้ --dart-define แทน
    }
  }

  static String _fromDefine(String k) =>
      String.fromEnvironment(k, defaultValue: '');

  static String _get(String key) {
    // ถ้ามี --dart-define มา ให้สิทธิ์สูงสุด
    final v = _fromDefine(key);
    if (v.isNotEmpty) return v;

    // ถ้าไม่มี ให้ลองดูใน .env (dev เท่านั้น)
    return dotenv.maybeGet(key) ?? '';
  }

  static const String apiBaseUrl = "http://10.0.2.2:4000";
  static String get openAiKey => _get('OPENAI_KEY');
  static String get anthropicKey => _get('ANTHROPIC_KEY');
  static String get geminiKey => _get('GEMINI_KEY');
  static String get deepseekKey => _get('DEEPSEEK_KEY');
}
