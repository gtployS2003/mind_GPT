// chatbot_example/lib/services/ai/screening_orchestrator.dart
import '../lookup_service.dart';
import 'ai_service.dart';
import 'prompt_router.dart';
import '../../models/message_model.dart';
import '../api/api_client.dart';
import '../api/assessment_api.dart';
import 'package:collection/collection.dart';
import 'dart:math';

class ScreeningState {
  String setCode = ''; // 2Q | PHQ9 | 8Q | GAD7 | ST5
  final Set<int> remaining = {};
  final Set<int> asked = {};
  final Map<int, int> scores = {};
  int? currentQid;

  int? awaitingFollowupFor; // ถ้ากำลังรอคำตอบ follow-up ของข้อไหน
  final Set<int> followupAskedFor = {}; // กันถาม follow-up ข้อเดิมซ้ำ
  final List<String> pendingFollowups = [];

  String twoQEq1Policy = 'PHQ9'; // หรือ 'GAD7'
  bool didWarmSupport = false;

  final Map<int, String> rawTexts = {};

  int? expectingFreqForQid;
}

class ScreeningOrchestrator {
  final AiService ai;
  final LookupService lookup;
  final ScreeningState st = ScreeningState();

  // หน้าแคช
  final Map<String, List<Map<String, dynamic>>> _questionsBySet = {};
  final Map<int, List<Map<String, dynamic>>> _optionsByQ = {};
  late final AssessmentApi _assess = AssessmentApi(ApiClient.I);
  int? _assessmentId;
  int? _questionnaireId;
  final Random _rng = Random();

  ScreeningOrchestrator({
    required this.ai,
    required this.lookup,
    String twoQEq1Policy = 'PHQ9',
  }) {
    st.twoQEq1Policy = twoQEq1Policy;
  }

  int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return int.tryParse(v.toString());
  }

  int? _scoreFromOptionCode(List<Map<String, dynamic>> options, String code) {
    if (code.isEmpty) return null;
    final lower = code.toLowerCase().trim();

    final m = options.firstWhereOrNull((o) {
      final vc = o['value_code']?.toString().toLowerCase().trim();
      final c = o['code']?.toString().toLowerCase().trim();
      return vc == lower || c == lower;
    });

    if (m == null) return null;
    return _asInt(m['score']);
  }

  int _clampToOptionScores(List<Map<String, dynamic>> options, int s) {
    final scores =
        options.map((o) => _asInt(o['score'])).whereType<int>().toList()
          ..sort();
    if (scores.isEmpty) return s;
    final minS = scores.first;
    final maxS = scores.last;
    if (s < minS) return minS;
    if (s > maxS) return maxS;
    return s;
  }

  bool _isNoneLikeOption(String? opt) {
    if (opt == null) return false;
    final t = opt.trim().toLowerCase();
    return t == 'none' || t == 'never' || t == 'no' || t == 'n' || t == '0';
  }

  bool _looksNegativeNo(String text) {
    final t = text.trim().toLowerCase();
    const kws = ['ไม่มี', 'ไม่เคย', 'ไม่'];
    return kws.any((k) => t.contains(k));
  }

  String _pickOneRandom(List<String> items) {
    if (items.isEmpty) return '';
    return items[_rng.nextInt(items.length)];
  }

  // ---------- public APIs ----------
  Future<void> startSet(String code) async {
    // ✅ ป้องกันการรีเซ็ต state เฉพาะ 8Q ถ้ากำลังทำอยู่แล้ว
    if (code == '8Q' &&
        st.setCode == '8Q' &&
        _assessmentId != null &&
        st.remaining.isNotEmpty) {
      print(
        '[ORCH] startSet ignored (8Q already running) '
        'remaining=${st.remaining.length}',
      );
      return; // ⬅️ ไม่รีเซ็ตอะไรเลยสำหรับ 8Q ที่กำลังวิ่ง
    }
    st.setCode = code;
    st.asked.clear();
    st.scores.clear();
    st.remaining.clear();
    st.currentQid = null;

    if (!_questionsBySet.containsKey(code)) {
      final bundle = await lookup.getSetBundle(code);
      _questionsBySet[code] = bundle.questions;
      _optionsByQ.addAll(bundle.optionsByQuestionId);
    }

    final qs = _questionsBySet[code]!;
    final ids = qs.map((e) => _asInt(e['id'])).whereType<int>().toList();
    st.remaining.addAll(ids);
    if (code == '8Q') {
      const allowed8Q = {12, 13, 14, 15, 16, 17, 18, 19, 37};
      st.remaining.retainAll(allowed8Q);
    }

    final meta = await lookup.getQuestionnaireByCode(code);
    _questionnaireId = _asInt(meta['id']);
    _assessmentId = await _assess.startByCode(code);

    print(
      '[ORCH] startSet=$code -> qnrId=$_questionnaireId assessId=$_assessmentId',
    );
  }

  int? _optIdByScore(List<Map<String, dynamic>> options, int score) {
    final m = options.firstWhereOrNull((o) => _asInt(o['score']) == score);
    if (m == null) {
      print(
        '[ORCH] _optIdByScore NO MATCH for score=$score in '
        '${options.map((o) => {'id': o['id'], 'score': o['score'], 'value_code': o['value_code'], 'code': o['code']}).toList()}',
      );
      return null;
    }
    final id = m['id'];
    final out = (id is int)
        ? id
        : (id is num)
        ? id.toInt()
        : (id is String)
        ? int.tryParse(id)
        : null;
    print(
      '[ORCH] _optIdByScore -> optId=$out for score=$score '
      '(value_code=${m['value_code']}, code=${m['code']})',
    );
    return out;
  }

  int _qNoFromQuestionId(int questionId) {
    final list = _questionsBySet[st.setCode] ?? const [];
    final m = list.firstWhere(
      (e) => _asInt(e['id']) == questionId,
      orElse: () => const {},
    );
    final v = m['q_no'];
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0; // fallback ถ้าไม่พบ
  }

  Future<void> _commitAnswer({
    required int questionId,
    required int score,
    required List<Map<String, dynamic>> options,
    required String rawText,
  }) async {
    if (_assessmentId == null) {
      // กันลืม start
      _assessmentId = await _assess.startByCode(st.setCode);
    }

    final qNo = _qNoFromQuestionId(questionId);
    final optionId = _optIdByScore(options, score);
    print(
      '[ORCH] commit q=$questionId score=$score optId=$optionId raw="$rawText"',
    );

    if (optionId == null) {
      print(
        '[ORCH][WARN] optionId=null -> จะส่ง raw_text อย่างเดียว (ตรวจ options/score อีกครั้ง)',
      );
    }

    // ===== NEW: แนบข้อมูล telemetry ของคอล LLM ล่าสุดเข้าไป =====
    final m = ai.lastMeta?.toMap(); // อาจเป็น null ได้
    await _assess.answerByCode(
      questionnaireCode: st.setCode,
      qNo: qNo,
      optionId: optionId,
      rawText: rawText,
      score: score,

      // ฟิลด์ใหม่ที่ backend รอรับ
      provider: m?['provider'] as String?,
      modelName: m?['model'] as String?, // <- ใช้ 'model' ไม่ใช่ 'model_name'
      latencyMs:
          (m?['latencyMs'] as int?) ?? // <- ใช้ 'latencyMs' ไม่ใช่ 'latency_ms'
          (m?['latency_ms'] as int?), // (กันไว้ถ้าเคยมีค่าชื่อเดิม)
      meta:
          (m?['meta'] as Map<String, dynamic>?) ??
          {}, // <- ใช้ 'meta' ไม่ใช่ 'extra'
    );
  }

  Future<List<String>> askNextByLLM({
    required String lastUserAnswer,
    required List<Message> history,
  }) async {
    // ถ้ามีคิว follow-up ค้างอยู่ ให้หยิบมาส่งทีละ 1 ก่อนถามอย่างอื่น
    if (st.awaitingFollowupFor != null) {
      if (st.pendingFollowups.isNotEmpty) {
        final nextFU = st.pendingFollowups.removeAt(0);
        return [nextFU]; // ส่งทีละ 1
      }
      return const []; // ไม่มีอะไรในคิวก็เงียบ รอผู้ใช้ตอบ
    }

    if (st.remaining.isEmpty) return const [];

    // เตรียม remaining/asked ส่งให้ LLM เลือกข้อถัดไป
    final canWarmEarly = st.asked.isEmpty && st.scores.isEmpty;
    final warm = canWarmEarly
        ? await _maybeWarmSupport(lastUserAnswer, history)
        : null;
    if (warm != null) {
      return [warm]; // support 1 บับเบิล แล้วค่อยไปเลือกข้อ
    }
    final all = _allQuestions();

    var remainingQs = all.where((q) {
      final qid = _asInt(q['id']);
      return qid != null && st.remaining.contains(qid);
    }).toList();

    if (st.setCode == '8Q') {
      const core = {12, 13, 14, 15}; // แกนหลักของ 8Q
      final coreRemain = remainingQs
          .where((q) => core.contains(_asInt(q['id'])))
          .toList();
      final others = remainingQs
          .where((q) => !core.contains(_asInt(q['id'])))
          .toList();
      if (coreRemain.isNotEmpty) {
        remainingQs = [...coreRemain, ...others];
      }
    }

    final askedQs = all.where((q) {
      final qid = _asInt(q['id']);
      return qid != null && st.asked.contains(qid);
    }).toList();

    final prop = await PromptRouter.screeningProposeNext(
      ai: ai,
      setCode: st.setCode,
      transcript: _briefTranscript(history),
      lastUserAnswer: lastUserAnswer,
      remainingQuestions: remainingQs.cast<Map<String, dynamic>>(),
      askedQuestions: askedQs.cast<Map<String, dynamic>>(),
    );

    // ยืนยันว่า id ที่ได้ต้องอยู่ใน remaining
    int nextId;
    final raw = prop['next_question_id'];
    if (raw is num) {
      nextId = raw.toInt();
    } else if (raw is String) {
      nextId = int.tryParse(raw) ?? -1;
    } else {
      nextId = -1;
    }
    if (!st.remaining.contains(nextId)) {
      if (st.remaining.isNotEmpty) {
        nextId = st.remaining.first;
      } else {
        return const []; // ไม่มีอะไรจะถามจริง ๆ
      }
    }
    st.currentQid = nextId;

    // ใช้ ask_text ถ้ามี (เพื่อให้เป็นมิตรขึ้น) — ไม่แนบ follow-up ที่นี่
    final q = all.firstWhere((e) => _asInt(e['id']) == nextId);
    final askTextRaw = (prop['ask_text'] as String?)?.trim();
    String cleanAskText(String? raw, String fallback) {
      if (raw == null || raw.isEmpty) return fallback;
      var t = raw;

      // ตัดวลีที่ไม่ต้องการ
      t = t
          .replaceAll(RegExp(r'ถ้ามีอะไรที่อยากเล่า.*$', multiLine: true), '')
          .trim();

      return t.isNotEmpty ? t : fallback;
    }

    final textToAsk = cleanAskText(
      askTextRaw,
      q['text_th'] as String, // ถ้า ask_text ไม่มี ให้ fallback เป็น text_th
    );

    // debug
    print('[ORCH] propose=$raw -> use=$nextId remaining=${st.remaining}');

    // ✅ ส่งกลับเพียงข้อความคำถามเดียว
    return [textToAsk];
  }

  /// คืน (score, optionCode, outs=ข้อความที่ต้องส่งต่อให้ผู้ใช้)
  Future<({int score, String optionCode, List<String> outs})> handleUserAnswer(
    String userText,
    List<Message> history,
  ) async {
    // 1) กำลังรอคำตอบ follow-up ของคำถามเดิม
    if (st.awaitingFollowupFor != null) {
      final qid = st.awaitingFollowupFor!;
      final all = _allQuestions();
      final q = all.firstWhere(
        (e) => _asInt(e['id']) == qid,
        orElse: () => const {},
      );
      final options =
          _optionsByQ[qid] ?? await lookup.getOptionsByQuestionId(qid);

      final expectingFreq = (st.expectingFreqForQid == qid);

      // ---------- non-frequency follow-up: ไม่ให้คะแนน ----------
      if (!expectingFreq) {
        // เก็บบริบทเพิ่มให้ qid เดิม
        final prev = st.rawTexts[qid];
        st.rawTexts[qid] = (prev == null || prev.isEmpty)
            ? userText
            : '$prev\n$userText';

        // ถ้ามีคิว follow-up ต่อ ส่งทีละ 1
        if (st.pendingFollowups.isNotEmpty) {
          final next = st.pendingFollowups.removeAt(0);
          return (score: 0, optionCode: '', outs: [next]);
        }

        // หมดคิวแล้ว → จบ follow-up, เดินต่อคำถามถัดไป
        st.awaitingFollowupFor = null;
        st.currentQid = null;
        if (st.remaining.isNotEmpty) {
          final outs = await askNextByLLM(
            lastUserAnswer: userText,
            history: history,
          );
          return (score: 0, optionCode: '', outs: outs);
        }
        return (score: 0, optionCode: '', outs: const <String>[]);
      }

      // ---------- frequency follow-up: ใช้ตัดสินคะแนนของ qid หลัก ----------
      final rescored = await PromptRouter.screeningScore(
        ai: ai,
        setCode: st.setCode,
        questionText: (q['text_th'] as String?) ?? '',
        options: options.cast<Map<String, dynamic>>(),
        transcript: _briefTranscript(history, limit: 12),
        userText: userText,
      );

      // (logic เดิม) extract option_code/score/commit...
      final optCode = (rescored['option_code'] ?? rescored['option'] ?? '')
          .toString()
          .trim();
      int? finalScore = _asInt(rescored['score']);
      bool commit = (rescored['commit'] == true);

      if ((finalScore ?? 0) == 0 ||
          _isNoneLikeOption(optCode) ||
          _looksNegativeNo(userText)) {
        commit = true;
      }
      if (finalScore == null && optCode.isNotEmpty) {
        finalScore = _scoreFromOptionCode(options, optCode);
      }

      // ไม่ว่าผลจะ commit หรือไม่ ให้เลิก "รอความถี่" รอบนี้ก่อน (กันวนซ้ำ)
      st.expectingFreqForQid = null;

      if (commit && finalScore != null) {
        finalScore = _clampToOptionScores(options, finalScore);
        st.scores[qid] = finalScore;

        final rawToSave = (rescored['raw_freq_text'] as String?)?.trim();
        final toPersist = (rawToSave != null && rawToSave.isNotEmpty)
            ? rawToSave
            : userText;
        st.rawTexts[qid] = toPersist;

        await _commitAnswer(
          questionId: qid,
          score: finalScore,
          options: options,
          rawText: toPersist,
        );

        // เคลียร์สถานะ follow-up ของ qid นี้
        st.asked.add(qid);
        st.remaining.remove(qid);
        st.followupAskedFor.remove(qid);
        st.awaitingFollowupFor = null;
        st.pendingFollowups.clear();
        st.currentQid = null;

        // อาจคิว non-freq ต่อ (ถามเชิงบริบท) แต่ไม่แตะคะแนน
        final outs = <String>[];
        final nonFreq = _nonFreqFollowupsFromRouter(rescored);
        if (finalScore > 0 && nonFreq.isNotEmpty) {
          final one = _pickOneRandom(nonFreq);
          if (one.isNotEmpty) outs.add(one);
        }
        if (!st.didWarmSupport) {
          final warm = await _maybeWarmSupport(userText, history);
          if (warm != null) st.pendingFollowups.add(warm);
        }
        if (outs.isNotEmpty)
          return (score: finalScore, optionCode: optCode, outs: outs);

        // ไปคำถามถัดไป
        if (st.remaining.isNotEmpty) {
          outs.addAll(
            await askNextByLLM(lastUserAnswer: userText, history: history),
          );
        }
        return (score: finalScore, optionCode: optCode, outs: outs);
      }

      // ยังไม่มั่นใจหลังได้คำตอบความถี่: ตั้งคิวถามความถี่/บริบทเพิ่ม (ถ้าต้องการ)
      final nonFreqFus = _nonFreqFollowupsFromRouter(rescored);
      final freqQ = _freqFollowupText(st.setCode);
      final randomNonFreq = _pickOneRandom(nonFreqFus);

      if (!st.followupAskedFor.contains(qid)) {
        st.followupAskedFor.add(qid);
        st.awaitingFollowupFor = qid;
        st.pendingFollowups
          ..clear()
          ..add(freqQ); // ถามความถี่ก่อนเสมอ
        if (randomNonFreq.isNotEmpty) {
          st.pendingFollowups.add(randomNonFreq); // แล้วค่อยสุ่มอย่างมาก 1 ข้อ
        }
        st.expectingFreqForQid = qid; // ตั้งใหม่เพื่อบอกว่า "กำลังถามความถี่"
        st.rawTexts[qid] = userText;

        final first = st.pendingFollowups.removeAt(0);
        return (score: 0, optionCode: '', outs: [first]);
      }
      if (st.pendingFollowups.isNotEmpty) {
        final next = st.pendingFollowups.removeAt(0);
        return (score: 0, optionCode: '', outs: [next]);
      }
      return (score: 0, optionCode: '', outs: const <String>[]);
    }

    // 2) ยังไม่ได้ตั้งคำถามหลัก → ให้เลือกคำถามใหม่ก่อน
    if (st.currentQid == null) {
      final warm = await _maybeWarmSupport(userText, history);
      if (warm != null) return (score: 0, optionCode: '', outs: [warm]);
      final outs = await askNextByLLM(
        lastUserAnswer: userText,
        history: history,
      );
      return (score: 0, optionCode: '', outs: outs);
    }

    // 3) ให้คะแนนคำถามหลัก
    final thisQid = st.currentQid;
    if (thisQid == null) {
      // ยังไม่มีคำถามที่ active → ส่ง warm support ถ้ามี แล้วขอ LLM เลือกข้อถัดไป
      final warm = await _maybeWarmSupport(userText, history);
      if (warm != null) return (score: 0, optionCode: '', outs: [warm]);

      final outs = await askNextByLLM(
        lastUserAnswer: userText,
        history: history,
      );
      return (score: 0, optionCode: '', outs: outs);
    }
    final q = _allQuestions().firstWhere((e) => _asInt(e['id']) == thisQid);
    final options =
        _optionsByQ[thisQid] ?? await lookup.getOptionsByQuestionId(thisQid);

    final scored = await PromptRouter.screeningScore(
      ai: ai,
      setCode: st.setCode,
      questionText: q['text_th'] as String,
      options: options.cast<Map<String, dynamic>>(),
      transcript: _briefTranscript(history, limit: 12),
      userText: userText,
    );

    print('======== [ORCH] SCORE RESULT ========');
    print('[QID   ] $thisQid');
    print('[QTEXT ] ${q['text_th']}');
    print('[USER  ] $userText');
    print(
      '[OPTS  ] ${options.map((o) => {'id': o['id'], 'value_code': o['value_code'], 'label_th': o['label_th'], 'score': o['score']}).toList()}',
    );
    print('[ROUTER] obj=$scored');

    // --- ตัดสินใจตาม router ---
    final optCodeFromRouter = (scored['option_code'] ?? scored['option'] ?? '')
        .toString()
        .trim();
    int? finalScore = _asInt(scored['score']);
    final hasFollowups =
        (scored['followups'] is List) &&
        (scored['followups'] as List).isNotEmpty;
    bool commit = (scored['commit'] == true) && !hasFollowups;

    if ((finalScore ?? 0) == 0 ||
        _isNoneLikeOption(optCodeFromRouter) ||
        _looksNegativeNo(userText)) {
      commit = true;
    }

    if (finalScore == null && optCodeFromRouter.isNotEmpty) {
      finalScore = _scoreFromOptionCode(options, optCodeFromRouter);
    }

    // ====== กรณียังไม่พร้อม commit (ambiguous) ======
    if (!commit || finalScore == null) {
      final nonFreqFus = _nonFreqFollowupsFromRouter(scored);
      final freqQ = _freqFollowupText(st.setCode);
      final randomNonFreq = _pickOneRandom(nonFreqFus);

      if (!st.followupAskedFor.contains(thisQid)) {
        st.followupAskedFor.add(thisQid);
        st.awaitingFollowupFor = thisQid;
        st.pendingFollowups
          ..clear()
          ..add(freqQ); // ถามความถี่ก่อน
        if (randomNonFreq.isNotEmpty) {
          st.pendingFollowups.add(randomNonFreq); // อย่างมาก 1 ข้อ
        }
        st.expectingFreqForQid = thisQid;
        st.rawTexts[thisQid] = userText;

        final first = st.pendingFollowups.removeAt(0);
        return (score: 0, optionCode: '', outs: [first]);
      }

      if (st.pendingFollowups.isNotEmpty) {
        final next = st.pendingFollowups.removeAt(0);
        return (score: 0, optionCode: '', outs: [next]);
      }
      return (score: 0, optionCode: '', outs: const <String>[]);
    }

    // ====== commit ได้ (commit==true และมีคะแนน) ======
    finalScore = _clampToOptionScores(options, finalScore!);
    st.scores[thisQid] = finalScore;

    final rawToSave = (scored['raw_freq_text'] as String?)?.trim();
    final toPersist = (rawToSave != null && rawToSave.isNotEmpty)
        ? rawToSave
        : userText;
    st.rawTexts[thisQid] = toPersist;

    await _commitAnswer(
      questionId: thisQid,
      score: finalScore,
      options: options,
      rawText: toPersist,
    );

    st.asked.add(thisQid);
    st.remaining.remove(thisQid);
    st.followupAskedFor.remove(thisQid);
    st.awaitingFollowupFor = null;

    // 8Q skip rule (ถ้ามี)
    if (st.setCode == '8Q') {
      final r = _apply8QRules(
        st.remaining,
        lastQId: thisQid,
        lastOptionCode: optCodeFromRouter,
      );
      st.remaining
        ..clear()
        ..addAll(r.remaining);
      if (r.autoQuestionId != null) {
        st.scores[r.autoQuestionId!] = r.autoScore ?? 0;
      }
    }

    st.currentQid = null;

    final outs = <String>[];
    if (finalScore > 0) {
      final nonFreq = _nonFreqFollowupsFromRouter(scored);
      if (nonFreq.isNotEmpty) {
        final one = _pickOneRandom(nonFreq);
        if (one.isNotEmpty) outs.add(one); // ส่งแค่ 1
      }
      if (!st.didWarmSupport) {
        final warm = await _maybeWarmSupport(userText, history);
        if (warm != null) st.pendingFollowups.add(warm); // คิวไว้
      }
    }

    // ถ้ามี follow-up แล้ว หยุดรอคำตอบ
    if (outs.isNotEmpty) {
      return (score: finalScore, optionCode: optCodeFromRouter, outs: outs);
    }

    // ไม่มี follow-up → ไปข้อถัดไป
    if (st.remaining.isNotEmpty) {
      outs.addAll(
        await askNextByLLM(lastUserAnswer: userText, history: history),
      );
    }
    return (score: finalScore, optionCode: optCodeFromRouter, outs: outs);
  }

  /// จบชุด → ตัดสินชุดถัดไปตาม Flow, คืน (finishedAll, movedTo)
  Future<(bool, String?)> finishSetAndMaybeMove() async {
    // ยังมีคำถามค้างอยู่ → ยังไม่จบชุด
    if (st.remaining.isNotEmpty) return (false, null);
    // ⬇️ กันปิด 8Q ก่อน core ครบ
    if (st.setCode == '8Q' && !_is8QCoreComplete()) {
      final need = <int>{
        12,
        13,
        14,
        15,
      }.where((id) => !st.asked.contains(id)).toList();
      if (need.isNotEmpty) {
        st.remaining.addAll(need); // ใส่กลับเพื่อถามต่อ
      }
      return (false, null);
    }

    // ⬇️ commit คำตอบที่อาจถูก auto-score (เช่น 8Q ข้ามข้อ) แต่ยังไม่ได้ insert
    if (_assessmentId != null) {
      final uncommitted = st.scores.keys.where(
        (qid) => !st.asked.contains(qid),
      );
      for (final qid in uncommitted) {
        final options =
            _optionsByQ[qid] ?? await lookup.getOptionsByQuestionId(qid);
        final score = st.scores[qid] ?? 0;
        // rawText ว่าง ๆ สำหรับข้อที่ระบบเติมคะแนนให้อัตโนมัติ
        await _commitAnswer(
          questionId: qid,
          score: score,
          options: options,
          rawText: '',
        );
        st.asked.add(qid);
      }

      // ⬇️ ปิด assessment ชุดนี้ใน PG (คำนวณ total_score + finished_at)
      try {
        await _assess.finish(_assessmentId!);
        // debug ช่วยเช็ค flow
        // ignore: avoid_print
        print('[ORCH] finish assessmentId=$_assessmentId');
      } catch (e) {
        // ignore: avoid_print
        print('[ORCH] finish error: $e');
      } finally {
        _assessmentId = null;
      }
    }

    // ตัดสินว่าจะมีชุดถัดไปไหม
    final total = st.scores.values.fold<int>(0, (s, v) => s + v);
    final next = _nextSetAfter(
      st.setCode,
      total,
      twoQEq1Policy: st.twoQEq1Policy,
    );

    // ไม่มีชุดถัดไป → จบจริง
    if (next == null) return (true, null);

    // มีชุดถัดไป → เริ่มชุดใหม่
    await startSet(next);
    st.didWarmSupport = false;
    return (false, next);
  }

  // ---------- internal helpers ----------

  bool _is8QCoreComplete() {
    if (st.setCode != '8Q') return true;
    // core = 12,13,14,15 (แต่ถ้า Q14 = no อนุญาตข้าม Q15)
    final q14No =
        (st.scores[14] == 0) ||
        ((st.rawTexts[14]?.trim().toLowerCase() == 'no') ||
            (st.rawTexts[14]?.trim() == 'ไม่มี'));
    if (q14No) {
      return st.asked.contains(12) &&
          st.asked.contains(13) &&
          st.asked.contains(14);
    }
    return st.asked.contains(12) &&
        st.asked.contains(13) &&
        st.asked.contains(14) &&
        st.asked.contains(15);
  }

  List<Map<String, dynamic>> _allQuestions() =>
      _questionsBySet[st.setCode] ?? const [];

  String _briefTranscript(List<Message> history, {int limit = 8}) {
    final start = history.length > limit ? history.length - limit : 0;
    final tail = history.sublist(start);
    return tail
        .map((m) => '${m.isUser ? "user" : "assistant"}: ${m.text}')
        .join('\n');
  }

  String? _nextSetAfter(
    String setCode,
    int total, {
    String twoQEq1Policy = 'PHQ9',
  }) {
    switch (setCode.toUpperCase()) {
      case '2Q':
        if (total == 0) return 'GAD7';
        if (total == 1) return twoQEq1Policy; // 'PHQ9' or 'GAD7'
        return 'PHQ9';
      case 'PHQ9':
        return total > 7 ? '8Q' : 'GAD7';
      case '8Q':
        return 'GAD7';
      case 'GAD7':
        return 'ST5';
      case 'ST5':
        return null;
    }
    return null;
  }

  _SkipRuleResult _apply8QRules(
    Set<int> remaining, {
    required int lastQId,
    required String lastOptionCode,
  }) {
    // สำเนาไว้ก่อน ป้องกัน side-effect
    final curr = {...remaining};

    final code = _normalizeNoYes(lastOptionCode);
    if (lastQId == 14 && code == 'no' && curr.contains(15)) {
      final nr = {...curr}..remove(15);
      return _SkipRuleResult(nr, autoQuestionId: 15, autoScore: 0);
    }
    return _SkipRuleResult(curr); // ⬅️ คืนสำเนา ไม่ใช่เซ็ตเดิม
  }

  String _normalizeNoYes(String raw) {
    final t = raw.trim().toLowerCase();
    if (t == 'ไม่มี' || t == 'ไม่' || t == 'ไม่เคย') {
      return 'no';
    }
    if (t == 'มี' || t == 'ใช่') return 'yes';
    return t;
  }

  // ดึงทุก follow-up ที่ไม่ใช่คำถามความถี่ (ไม่ใช้ ask_text)
  List<String> _nonFreqFollowupsFromRouter(Map obj) {
    final List<String> fs = (obj['followups'] is List)
        ? (obj['followups'] as List)
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList()
        : <String>[];

    final seen = <String>{};
    return fs.where((q) => !_isFrequencyQuestion(q)).where((q) {
      final k = q.toLowerCase();
      if (seen.contains(k)) return false;
      seen.add(k);
      return true;
    }).toList(); // ⬅️ คืนมาทุกข้อ
  }

  bool _isFrequencyQuestion(String q) {
    final t = q.toLowerCase();
    return t.contains('บ่อย') ||
        t.contains('ความถี่') ||
        t.contains('วัน') ||
        t.contains('สัปดาห์') ||
        t.contains('ครั้ง');
  }

  /// ถ้อยคำ follow-up มาตรฐานเพื่อ “เจาะความถี่” ให้แม็ปตัวเลือกได้
  String _freqFollowupText(String setCode) {
    // ปลายเปิด: ให้ LLM ตัดสินจากคำตอบ ไม่ยัดช้อยส์ให้ผู้ใช้เห็น
    return 'ในช่วง 2 สัปดาห์ที่ผ่านมา เรื่องนี้เกิดขึ้นบ่อยแค่หรอ? ';
  }

  bool _shouldOfferWarmSupport(String userText, List<Message> history) {
    if (st.didWarmSupport) return false; // ยิงเพียงครั้งเดียว

    final hasPositiveScore = st.scores.values.any((s) => s > 0);
    if (hasPositiveScore) return true;

    final low = userText.toLowerCase();
    const kws = [
      'นอน',
      'หลับ',
      'ฝันร้าย',
      'ตื่น',
      'สะดุ้ง',
      'ไม่หลับ',
      'กังวล',
      'เครียด',
      'วิตก',
      'เศร้า',
      'กลัว',
      'เหงา',
      'หมดหวัง',
      'สิ้นหวัง',
      'คิดมาก',
      'คิดลบ',
      'คิดสั้น',
      'ฆ่าตัวตาย',
      'อยากตาย',
      'อยากจบชีวิต',
      'เจ็บปวด',
      'ทรมาน',
      'ทุกข์',
      'เหนื่อย',
      'เพลีย',
      'หมดแรง',
      'เครียด',
      'เครียดมาก',
      'แย่',
      'เสียใจ',
      'ผิดหวัง',
      'หมดหวัง',
      'โดดเดี่ยว',
    ];
    final looksEmotional = kws.any(low.contains);
    final earlyConversation = history.length <= 4;
    return looksEmotional || earlyConversation;
  }

  Future<String?> _maybeWarmSupport(
    String lastUserAnswer,
    List<Message> history,
  ) async {
    if (!_shouldOfferWarmSupport(lastUserAnswer, history)) return null;

    final support = await PromptRouter.empathicSupport(
      ai: ai,
      transcript: _briefTranscript(history, limit: 12),
      lastUserText: lastUserAnswer,
      setCode: st.setCode.isEmpty ? '-' : st.setCode,
    );

    final text = (support['text'] as String?)?.trim();
    if (text != null && text.isNotEmpty) {
      st.didWarmSupport = true;
      return text;
    }
    return null;
  }
}

class _SkipRuleResult {
  final Set<int> remaining;
  final int? autoQuestionId;
  final int? autoScore;
  _SkipRuleResult(this.remaining, {this.autoQuestionId, this.autoScore});
}
