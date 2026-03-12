import 'api_client.dart';
import '../../models/summary_models.dart';

class SummaryApi {
  final ApiClient _c;
  SummaryApi(this._c);

  /// (LEGACY) ใช้กับระบบเดิมที่ให้ BE สรุปครบแล้ว
  Future<SummaryResponse> fetchUserSummary(
    int userId, {
    bool includeExplain = true,
  }) async {
    final r = await _c.get('/api/summary/$userId');
    return SummaryResponse.fromJson(r.data as Map<String, dynamic>);
  }

  /// (NEW) ดึง "ข้อมูลดิบ" เพื่อให้ฝั่ง FE เรียก LLM/ประเมินกฎเอง
  /// GET /api/summary/:userId/raw?upsertRisk=true|false
  /// คืน map:
  /// { scores, answersBySet, lastAssessmentIds, levels }
  Future<Map<String, dynamic>> getRaw(
    int userId, {
    bool upsertRisk = true,
    bool includeExplain = true,
  }) async {
    final r = await _c.get(
      '/api/summary/$userId/raw',
      query: {
        'upsertRisk': upsertRisk.toString(),
        'includeExplain': includeExplain.toString(), // ✅
      },
    );
    return Map<String, dynamic>.from(r.data as Map);
  }
}
