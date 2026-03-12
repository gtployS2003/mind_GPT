// chatbot_example/lib/services/api/insight_api.dart
import 'api_client.dart';

class InsightApi {
  final ApiClient _c;
  InsightApi(this._c);

  /// บันทึก Insight ลง public.conversation_insights
  /// - ถ้าไม่ส่ง assessmentId ฝั่ง backend จะหา assessment ล่าสุดของ user ให้เอง
  Future<Map<String, dynamic>> createInsight({
    required int userId,
    int? assessmentId,
    required String insightText,
    List<String> categories = const [],
    bool referralFlag = false,
  }) async {
    final payload = <String, dynamic>{
      'user_id': userId,
      if (assessmentId != null) 'assessment_id': assessmentId,
      'insight_text': insightText,
      'categories': categories,
      'referral_flag': referralFlag,
    };

    final r = await _c.post('/api/insights', body: payload);
    return (r.data as Map<String, dynamic>);
  }

  /// ดึงรายการ Insight ของ "ตัวฉัน" จาก token (ต้อง login แล้ว)
  Future<List<Map<String, dynamic>>> listMyInsights() async {
    final r = await _c.get('/api/insights/me');
    final data = r.data;
    if (data is List) {
      return data
          .map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    }
    return const [];
  }

  /// ดึงรายการ Insight ตาม userId (โหมด admin/ดูคนอื่น)
  Future<List<Map<String, dynamic>>> listByUser(int userId) async {
    final r = await _c.get('/api/insights/user/$userId');
    final data = r.data;
    if (data is List) {
      return data
          .map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    }
    return const [];
  }

  // ---- (ถ้าต้องการเก็บของเดิมไว้ใช้งานอื่น ๆ สามารถเปลี่ยน endpoint ให้ถูกต้อง) ----
  // เดิม: getTodayTips() / saveMood() ไปที่ /api/insight/*
  // หากยังต้องการใช้ ให้ทำ endpoint ฝั่ง backend ให้รองรับก่อน แล้วค่อยปล่อยสองเมธอดนี้
  // ตัวอย่าง (คอมเมนต์ทิ้งไว้ก่อน):
  // Future<List<String>> getTodayTips() async { ... }
  // Future<void> saveMood(String mood) async { ... }
}
