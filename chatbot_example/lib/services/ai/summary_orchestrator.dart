// chatbot_example/lib/services/ai/summary_orchestrator.dart
import 'dart:convert';

import 'package:flutter/material.dart';

import '../api/summary_api.dart';
import '../api/referral_api.dart';
import '../ai/ai_service.dart';
import '../config/prompts.dart';

class SummaryOrchestrator {
  final SummaryApi summaryApi;
  final AiService ai;
  final ReferralApi? referralApi;

  SummaryOrchestrator(this.summaryApi, this.ai, {this.referralApi});

  /// entrypoint หลัก
  Future<Map<String, dynamic>> buildForUser({
    required int userId,
    String? dialogText,
    bool autoCreateReferral = true,
  }) async {
    // 1) raw summary จาก backend (ไม่ผ่าน LLM)
    final rawResp = await summaryApi.getRaw(userId, includeExplain: true);
    final scores = Map<String, dynamic>.from(rawResp['scores'] ?? {});
    final answersBySet = Map<String, dynamic>.from(
      rawResp['answersBySet'] ?? {},
    );
    final lastAssessmentIds = Map<String, dynamic>.from(
      rawResp['lastAssessmentIds'] ?? {},
    );
    final levels = Map<String, dynamic>.from(rawResp['levels'] ?? {});
    final explanations = Map<String, dynamic>.from(
      rawResp['explanations'] ?? {},
    );

    // 2) LLM: สรุปบทสนทนา (ถ้ามี dialogText)
    final insight = await _llmSummarizeConversation(dialogText);

    // 4) ประเมินกฎส่งต่อ/อนุญาตใช้แชทบอท (ฝั่ง FE)
    final decision = _evaluateReferral(scores, answersBySet);
    assert(() {
      debugPrint(
        '[DECISION] shouldRefer=${decision['shouldRefer']} '
        'allowChatbot=${decision['allowChatbot']} '
        'reasons=${decision['reasons']} '
        '(reasonsType=${decision['reasons']?.runtimeType})',
      );
      return true;
    }());

    // DEBUG: ตรวจ raw ที่ได้จาก backend + ชนิดข้อมูลคร่าว ๆ (ทำงานเฉพาะ debug)
    assert(() {
      debugPrint('[SUM] raw.scores.keys = ${scores.keys.toList()}');
      debugPrint('[SUM] raw.answersBySet.keys = ${answersBySet.keys.toList()}');
      debugPrint('[SUM] raw.lastAssessmentIds = $lastAssessmentIds');
      // ตัวอย่างดูชนิดค่า PHQ9/ST5 ถ้ามี
      final phq9 = scores['PHQ9'];
      final st5 = scores['ST5'];
      debugPrint(
        '[SUM] PHQ9 total=${phq9?['total']} (type=${phq9?['total']?.runtimeType})',
      );
      debugPrint(
        '[SUM] ST5  total=${st5?['total']} (type=${st5?['total']?.runtimeType})',
      );
      return true;
    }());

    // 5) (ออปชัน) ถ้าควรส่งต่อ → สร้าง referral ไว้ก่อน (ผู้ใช้เลือกศูนย์ภายหลัง)
    int? referralId;
    if (decision['shouldRefer'] == true &&
        autoCreateReferral &&
        referralApi != null) {
      referralId = await _maybeCreateReferral(
        userId: userId,
        lastAssessmentIds: lastAssessmentIds,
        decision: decision,
      );
    }

    return {
      'scores': scores,
      'answersBySet': answersBySet,
      'lastAssessmentIds': lastAssessmentIds,
      'levels': levels,
      'explanations': explanations,
      'scoreNarratives': {},
      'insight': insight,
      'decision': decision,
      'referralId': referralId,
    };
  }

  // ----------------- LLM prompts -----------------

  Future<Map<String, dynamic>> _llmSummarizeConversation(
    String? dialogText,
  ) async {
    // ถ้าไม่ส่งบทสนทนามา ก็คืนค่าว่าง ๆ เพื่อให้การ์ดแสดงส่วนคะแนนได้
    if (dialogText == null || dialogText.trim().isEmpty) {
      return {'highlights': [], 'concerns': [], 'summaryText': ''};
    }

    final prompt = Prompts.buildSummaryConversation(dialogText: dialogText);

    return await _completeJson(
      prompt,
      fallback: {'highlights': [], 'concerns': [], 'summaryText': ''},
    );
  }

  Future<Map<String, dynamic>> _completeJson(
    String prompt, {
    required Map<String, dynamic> fallback,
  }) async {
    try {
      // ขอให้โมเดลตอบเป็น JSON เท่านั้น (ถ้ามี system prompt ก็ส่งได้)
      final raw = await ai.sendMessage(prompt);

      // 1) ลอง parse ทั้งสตริง
      final parsed = _tryParseMap(raw);
      if (parsed != null) return parsed;

      // 2) ถ้าโมเดลเผลอพิมพ์ข้อความแถม หา JSON ก้อนแรก ({} หรือ [])
      final m = RegExp(r'(\{[\s\S]*\}|\[[\s\S]*\])').firstMatch(raw);
      if (m != null) {
        final sub = m.group(0)!;
        final parsed2 = _tryParseMap(sub);
        if (parsed2 != null) return parsed2;
      }
    } catch (_) {
      // no-op → ใช้ fallback ด้านล่าง
    }
    return fallback;
  }

  Map<String, dynamic>? _tryParseMap(String s) {
    try {
      final x = jsonDecode(s);
      if (x is Map<String, dynamic>) return x;
    } catch (_) {}
    return null;
  }
  // ----------------- Decision rules (FE) -----------------

  /// ตรรกะตามที่คุณกำหนด:
  /// - ส่งต่อ (shouldRefer = true) เมื่อ:
  ///   A) PHQ9 ข้อ 2 = 3 หรือ ข้อ 6 = 3 หรือ ข้อ 9 = 3
  ///   B) PHQ9 >= 7 และ 8Q >= 17
  ///   C) GAD7 > 9 หรือ GAD7 ข้อ 1 = 3 หรือ ข้อ 2 = 3
  ///   D) ST5 > 7
  ///
  /// - อนุญาตใช้แชทบอท (allowChatbot = true) เมื่อ **เงื่อนไขเสี่ยงทั้งหมดเป็น false**:
  ///   (2Q < 1) && (ไม่มี PHQ9 red flag) && (GAD7 <= 9 และ ข้อ 1/2 != 3) && (ST5 <= 7)
  Map<String, dynamic> _evaluateReferral(
    Map<String, dynamic> scores,
    Map<String, dynamic> answersBySet,
  ) {
    final reasons = <String>[];

    int _total(String k) =>
        (scores[k]?['total'] is num) ? (scores[k]['total'] as num).toInt() : -1;
    int _ans(String k, int qNo) {
      final set = answersBySet[k];
      if (set is Map && set[qNo] is num) return (set[qNo] as num).toInt();
      return -1;
    }

    // A) PHQ-9 red flags (ข้อ 2/6/9 = 3)
    if ([2, 6, 9].any((q) => _ans('PHQ9', q) == 3)) {
      reasons.add('PHQ9 red flag (ข้อ 2/6/9 = 3)');
    }

    // B) PHQ9 >= 7 && 8Q >= 17
    if (_total('PHQ9') >= 7 && _total('EIGHTQ') >= 17) {
      reasons.add('PHQ9 ≥ 7 และ 8Q ≥ 17');
    }

    // C) GAD-7 > 9 หรือ ข้อ 1/2 = 3
    if (_total('GAD7') > 9 || _ans('GAD7', 1) == 3 || _ans('GAD7', 2) == 3) {
      reasons.add('GAD-7 สูง หรือข้อ 1/2 = 3');
    }

    // D) ST-5 > 7
    if (_total('ST5') > 7) {
      reasons.add('ST-5 > 7');
    }

    final shouldRefer = reasons.isNotEmpty;

    // allowChatbot: ทุกเงื่อนไขเสี่ยงต้อง false + 2Q < 1
    final allowChatbot =
        (_total('TWOQ') < 1) &&
        ![2, 6, 9].any((q) => _ans('PHQ9', q) == 3) &&
        !(_total('GAD7') > 9 || _ans('GAD7', 1) == 3 || _ans('GAD7', 2) == 3) &&
        !(_total('ST5') > 7);

    return {
      'shouldRefer': shouldRefer,
      'reasons': reasons,
      'allowChatbot': allowChatbot,
    };
  }

  // ----------------- Referral helper -----------------

  /// สร้าง referral เมื่อ shouldRefer = true
  /// - จะเลือก assessment อิงตามลำดับความสำคัญ: PHQ9 > GAD7 > ST5 > TWOQ > EIGHTQ
  Future<int?> _maybeCreateReferral({
    required int
    userId, // <- คงอยู่ได้ เผื่อใช้ log/analytics แต่จะไม่ส่งไป backend
    required Map<String, dynamic> lastAssessmentIds,
    required Map<String, dynamic> decision,
  }) async {
    if (referralApi == null) return null;

    final reasons = (decision['reasons'] as List?)?.cast<String>() ?? const [];
    int? pick(String key) {
      final v = lastAssessmentIds[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      return null;
    }

    final assessmentId =
        pick('PHQ9') ??
        pick('GAD7') ??
        pick('ST5') ??
        pick('TWOQ') ??
        pick('EIGHTQ');

    // ✅ แก้ให้ ST-5 = 6 (ถูกต้องตาม DB)
    final questionnaireId = assessmentId == pick('PHQ9')
        ? 2
        : assessmentId == pick('GAD7')
        ? 4
        : assessmentId == pick('ST5')
        ? 6
        : assessmentId == pick('TWOQ')
        ? 1
        : assessmentId == pick('EIGHTQ')
        ? 3
        : null;

    assert(() {
      debugPrint('[REF] lastAssessmentIds=$lastAssessmentIds');
      debugPrint(
        '[REF] chosen assessmentId=$assessmentId (type=${assessmentId.runtimeType}), '
        'questionnaireId=$questionnaireId (type=${questionnaireId?.runtimeType})',
      );
      debugPrint('[REF] reasons=$reasons (type=${reasons.runtimeType})');
      return true;
    }());
    try {
      // ✅ ไม่ต้องส่ง userId แล้ว (backend อ่านจาก token)
      final id = await referralApi!.create(
        assessmentId: assessmentId,
        questionnaireId: questionnaireId,
        triggeredBy: 'rule',
        reasons: reasons, // ต้องเป็น List<String> (เราเตรียมไว้แล้ว)
        // healthCenterId ไม่ต้องส่งตอนนี้ ให้ผู้ใช้เลือกทีหลัง
      );
      return id;
    } catch (_) {
      return null;
    }
  }
}
