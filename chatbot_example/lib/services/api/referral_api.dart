import 'package:flutter/material.dart';

import 'api_client.dart';
import '../../models/referral_models.dart';

class ReferralApi {
  final ApiClient _c;
  ReferralApi(this._c);

  Future<int> create({
    int? assessmentId,
    int? questionnaireId,
    String? triggeredBy, // ถ้าไม่ส่ง backend จะ default เป็น 'rules'
    Object? reasons, // string | List | Map → จะถูกแปลงเป็น List<String>
    int? healthCenterId,
  }) async {
    final body = _stripNulls({
      'assessment_id': assessmentId,
      'questionnaire_id': questionnaireId,
      'triggered_by': triggeredBy,
      'reasons': _toReasonsList(reasons), // ⭐ สำคัญ: เป็น List<String>
      'health_center_id': healthCenterId,
    });

    // DEBUG: ตรวจ payload และชนิดข้อมูล
    assert(() {
      // ดูชนิดของ id ต่าง ๆ
      final aId = body['assessment_id'] ?? body['assessmentId'];
      final qId = body['questionnaire_id'] ?? body['questionnaireId'];
      final hcId = body['health_center_id'] ?? body['healthCenterId'];
      debugPrint('[ReferralApi.create] payload=$body');
      debugPrint(
        '[ReferralApi.create] types: '
        'assessment_id=${aId?.runtimeType}, '
        'questionnaire_id=${qId?.runtimeType}, '
        'health_center_id=${hcId?.runtimeType}',
      );
      return true;
    }());

    final res = await _c.post('/api/referrals', body: body);
    final data = Map<String, dynamic>.from(res.data as Map);
    final id = data['id'] ?? data['referral_id'] ?? data['ref_id'];
    if (id is int) return id;
    if (id is String) return int.tryParse(id) ?? _throwIdError(data);
    return _throwIdError(data);
  }

  /// สร้างเคสจาก Insight ที่ถูกปักธง referral_flag = true
  /// POST /api/referrals/from-insight
  /// body: { insight_id }
  /// คืน: payload ของเคสที่สร้าง (อย่างน้อยมี id)
  Future<Map<String, dynamic>> createFromInsight({
    required int insightId,
  }) async {
    final res = await _c.post(
      '/api/referrals/from-insight',
      body: {'insight_id': insightId},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  /// กำหนดหน่วยงานให้เคสที่สร้างไว้แล้ว
  /// PUT /api/referrals/:id/center  body: { healthCenterId }
  Future<void> assignCenter({
    required int referralId,
    required int healthCenterId,
  }) async {
    assert(() {
      debugPrint(
        '[ReferralApi.assignCenter] referralId=$referralId (${referralId.runtimeType}), '
        'healthCenterId=$healthCenterId (${healthCenterId.runtimeType})',
      );
      return true;
    }());

    await _c.put(
      '/api/referrals/$referralId/center',
      body: {'healthCenterId': healthCenterId},
    );
  }

  /// รายการเคสของผู้ใช้จาก token
  /// GET /api/referrals/mine?limit=&offset=
  Future<List<Map<String, dynamic>>> listMine({
    int limit = 50,
    int offset = 0,
  }) async {
    final r = await _c.get(
      '/api/referrals/mine',
      query: {'limit': '$limit', 'offset': '$offset'},
    );
    final data = Map<String, dynamic>.from(r.data as Map);
    final items = (data['items'] as List?) ?? const [];
    return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// ดึงเคสตาม id
  /// GET /api/referrals/:id
  Future<Map<String, dynamic>> getOne(int id) async {
    final r = await _c.get('/api/referrals/$id');
    return Map<String, dynamic>.from(r.data as Map);
  }

  /// อัปเดตสถานะเคส
  /// PATCH /api/referrals/:id/status  body: { status }
  /// status: 'pending' | 'acknowledged' | 'contacted' | 'closed'
  Future<Map<String, dynamic>> updateStatus({
    required int id,
    required String status,
  }) async {
    final r = await _c.patch(
      '/api/referrals/$id/status',
      body: {'status': status},
    );
    return Map<String, dynamic>.from(r.data as Map);
  }

  List<String> _toReasonsList(Object? reasons) {
    if (reasons == null) return const <String>[];
    if (reasons is String) return <String>[reasons];
    if (reasons is List) return reasons.map((e) => e.toString()).toList();
    // เช่น ส่งมาเป็น Map -> เก็บเป็นข้อความ JSON เดียว
    return <String>[reasons.toString()];
  }

  Map<String, dynamic> _stripNulls(Map<String, dynamic> m) {
    final out = <String, dynamic>{};
    m.forEach((k, v) {
      if (v != null) out[k] = v;
    });
    return out;
  }

  /// ดึง "รายการเคสทั้งหมด" ของ userId (ใช้บนหน้า Notification – แท็บประวัติ)
  /// GET /api/referrals?userId=7&limit=&offset=
  /// หมายเหตุ: backend ของคุณส่ง "array ตรง ๆ" หรือ "{items: []}" ได้ทั้งคู่ → รองรับทั้งสองแบบ
  Future<List<CaseReferral>> listByUser(
    int userId, {
    int limit = 100,
    int offset = 0,
  }) async {
    final r = await _c.get(
      '/api/referrals',
      query: {'userId': '$userId', 'limit': '$limit', 'offset': '$offset'},
    );

    final raw = r.data;
    final List list = raw is List
        ? raw
        : (raw is Map && raw['items'] is List
              ? raw['items'] as List
              : const []);
    return list
        .map((e) => CaseReferral.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// ดึง "แถวล่าสุดต่อศูนย์" (สรุปผลบนหัวหน้า Notification)
  /// GET /api/referrals/latest-per-center?userId=7
  /// backend ส่งเป็น array ตรง ๆ
  Future<List<CaseReferral>> latestPerCenter(int userId) async {
    final r = await _c.get(
      '/api/referrals/latest-per-center',
      query: {'userId': '$userId'},
    );

    final raw = r.data;
    final List list = raw is List ? raw : const [];
    return list
        .map((e) => CaseReferral.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Never _throwIdError(Object data) => throw StateError(
    'ReferralApi.create: backend ไม่คืน id ที่อ่านได้: $data',
  );
}
