// chatbot_example/lib/services/api/assessment_api.dart
import 'api_client.dart';

class AssessmentApi {
  final ApiClient _c;
  AssessmentApi(this._c);

  int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return int.tryParse(v.toString());
  }

  Future<int> startByCode(String questionnaireCode) async {
    final r = await _c.post(
      '/api/screening/start',
      body: {'questionnaireCode': questionnaireCode},
    );
    final m = (r.data as Map<String, dynamic>);
    final aid = _asInt(m['assessmentId'] ?? m['assessment_id']);
    if (aid == null) {
      throw FormatException('Missing assessmentId in /screening/start: $m');
    }
    return aid;
  }

  Future<int> answerByCode({
    required String questionnaireCode,
    required int qNo,
    int? optionId,
    String? rawText,
    int? score,
    String? provider,
    String? modelName,
    int? latencyMs,
    Map<String, dynamic>? meta,
  }) async {
    // สร้าง body แบบไม่ส่งคีย์ที่เป็น null
    final body = <String, dynamic>{
      'questionnaireCode': questionnaireCode,
      'qNo': qNo, // แน่ใจว่าเป็น int แล้ว
      if (optionId != null) 'optionId': optionId,
      if (rawText != null && rawText.isNotEmpty) 'rawText': rawText,
      'score': score,
      if (provider != null) 'provider': provider,
      if (modelName != null) 'modelName': modelName,
      if (latencyMs != null) 'latencyMs': latencyMs,
      if (meta != null) 'meta': meta,
    };

    final r = await _c.post('/api/screening/answer', body: body);
    final m = (r.data as Map<String, dynamic>);
    final aid = _asInt(m['assessmentId'] ?? m['assessment_id']);
    if (aid == null) {
      throw FormatException('Missing assessmentId in /screening/answer: $m');
    }
    return aid;
  }

  Future<Map<String, dynamic>> finish(int assessmentId) async {
    final r = await _c.post(
      '/api/screening/finish',
      body: {'assessmentId': assessmentId},
    );
    return (r.data as Map<String, dynamic>);
  }
}
