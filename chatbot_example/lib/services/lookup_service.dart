import 'package:dio/dio.dart';
import 'api/api_client.dart';
import '../models/gender.dart';
import 'package:collection/collection.dart';

class LookupService {
  final Dio _dio = ApiClient.I.dio;

  // ---------- Caches (in-memory) ----------
  final Map<String, Map<String, dynamic>> _qnrCache = {};
  final Map<String, List<Map<String, dynamic>>> _questionsCache = {};
  final Map<int, List<Map<String, dynamic>>> _optionsCache = {};

  // ---------- helpers ----------
  int _asInt(dynamic v, {String? field}) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) {
      final n = int.tryParse(v.trim());
      if (n != null) return n;
    }
    throw Exception(
      'รูปแบบตัวเลขไม่ถูกต้อง${field != null ? " ($field=$v)" : ""}',
    );
  }

  String? _extractMsg(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['message'] is String)
      return data['message'] as String;
    if (data is Map && data['error'] is String) return data['error'] as String;
    return e.message;
  }

  // ---------- ใช้งานเดิม ----------
  Future<List<Gender>> getGenders() async {
    try {
      final res = await _dio.get('/api/genders');
      final data = res.data;
      if (data is! List) {
        throw Exception('รูปแบบข้อมูลไม่ถูกต้อง (คาดว่าเป็น List)');
      }
      return data
          .map<Gender>((e) => Gender.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      final msg = _extractMsg(e) ?? 'โหลดรายการเพศไม่สำเร็จ';
      throw Exception(msg);
    }
  }

  // ---------- Screening Endpoints ----------

  /// meta ของแบบสอบถาม: {id, code, name_th, description}
  Future<Map<String, dynamic>> getQuestionnaireByCode(
    String code, {
    bool useCache = true,
  }) async {
    final key = code.toUpperCase();
    if (useCache && _qnrCache.containsKey(key)) return _qnrCache[key]!;

    try {
      final res = await _dio.get('/api/screening/qnr/$key');
      final data = res.data;
      if (data is! Map) {
        throw Exception('รูปแบบข้อมูลไม่ถูกต้อง (คาดว่าเป็น Map)');
      }
      final map = Map<String, dynamic>.from(data as Map);
      _qnrCache[key] = map;
      return map;
    } on DioException catch (e) {
      final msg = _extractMsg(e) ?? 'โหลดข้อมูลแบบสอบถาม $key ไม่สำเร็จ';
      throw Exception(msg);
    }
  }

  /// รายการคำถามของชุด: [{id, q_no, text_th}, ...]
  Future<List<Map<String, dynamic>>> getQuestionsByCode(
    String code, {
    bool useCache = true,
  }) async {
    final key = code.toUpperCase();
    if (useCache && _questionsCache.containsKey(key)) {
      return _questionsCache[key]!;
    }
    try {
      final res = await _dio.get('/api/screening/qnr/$key/questions');
      final data = res.data;
      if (data is! Map || data['rows'] is! List) {
        throw Exception('รูปแบบข้อมูลไม่ถูกต้อง (คาดว่าเป็น { rows: List })');
      }
      final rows = (data['rows'] as List).map<Map<String, dynamic>>((e) {
        final m = Map<String, dynamic>.from(e as Map);
        // ✅ normalize ให้ id/q_no เป็น int เสมอ
        m['id'] = _asInt(m['id'], field: 'id');
        if (m.containsKey('q_no')) m['q_no'] = _asInt(m['q_no'], field: 'q_no');
        return m;
      }).toList();
      _questionsCache[key] = rows;
      return rows;
    } on DioException catch (e) {
      final msg = _extractMsg(e) ?? 'โหลดคำถามของ $key ไม่สำเร็จ';
      throw Exception(msg);
    }
  }

  /// ตัวเลือกของคำถาม: [{id, label_th, value_code, score, order_no}, ...]
  Future<List<Map<String, dynamic>>> getOptionsByQuestionId(
    int questionId, {
    bool useCache = true,
  }) async {
    if (useCache && _optionsCache.containsKey(questionId)) {
      return _optionsCache[questionId]!;
    }
    try {
      final res = await _dio.get('/api/screening/question/$questionId/options');
      final data = res.data;
      if (data is! Map || data['rows'] is! List) {
        throw Exception('รูปแบบข้อมูลไม่ถูกต้อง (คาดว่าเป็น { rows: List })');
      }
      final rows = (data['rows'] as List).map<Map<String, dynamic>>((e) {
        final m = Map<String, dynamic>.from(e as Map);
        if (m.containsKey('id')) m['id'] = _asInt(m['id'], field: 'option.id');
        if (m.containsKey('score'))
          m['score'] = _asInt(m['score'], field: 'option.score');
        if (m.containsKey('order_no'))
          m['order_no'] = _asInt(m['order_no'], field: 'option.order_no');
        return m;
      }).toList();

      _optionsCache[questionId] = rows;
      return rows;
    } on DioException catch (e) {
      final msg =
          _extractMsg(e) ?? 'โหลดตัวเลือกของคำถาม #$questionId ไม่สำเร็จ';
      throw Exception(msg);
    }
  }

  /// (ออปชัน) โหลดทั้งชุด + แคช: meta + questions + options ของทุกคำถาม
  Future<ScreeningSetBundle> getSetBundle(String code) async {
    final meta = await getQuestionnaireByCode(code);
    final questions = await getQuestionsByCode(code);
    final Map<int, List<Map<String, dynamic>>> optionsByQ = {};
    for (final q in questions) {
      final qid = _asInt(q['id'], field: 'question.id'); // ✅ ปลอดภัย
      optionsByQ[qid] = await getOptionsByQuestionId(qid);
    }
    return ScreeningSetBundle(
      code: meta['code'] as String,
      nameTh: meta['name_th'] as String?,
      description: meta['description'] as String?,
      questions: questions,
      optionsByQuestionId: optionsByQ,
    );
  }

  Future<int?> findOptionIdByAnswer(int questionId, String answer) async {
    // โหลดตัวเลือกของคำถามนี้ (มีแคชอยู่แล้ว)
    final rows = await getOptionsByQuestionId(questionId);

    String norm(String? s) => (s ?? '').trim().toLowerCase();
    final a = norm(answer);

    // 1) match แบบตรงตัวกับ label_th
    final hit = rows.firstWhereOrNull((o) {
      final lbl = norm(o['label_th']?.toString());
      final code = norm(o['value_code']?.toString()); // กันกรณีมี value_code
      return lbl == a || (code.isNotEmpty && code == a);
    });

    if (hit == null) return null;

    // id ถูก normalize เป็น int แล้วใน getOptionsByQuestionId
    return (hit['id'] as int);
  }
}

/// โครง bundle ง่าย ๆ สำหรับ preload ทั้งชุด (ใช้เป็น optional helper)
class ScreeningSetBundle {
  final String code;
  final String? nameTh;
  final String? description;
  final List<Map<String, dynamic>> questions;
  final Map<int, List<Map<String, dynamic>>> optionsByQuestionId;

  ScreeningSetBundle({
    required this.code,
    required this.nameTh,
    required this.description,
    required this.questions,
    required this.optionsByQuestionId,
  });
}
