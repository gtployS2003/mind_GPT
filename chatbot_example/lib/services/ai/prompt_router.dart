import 'dart:convert';
import 'package:collection/collection.dart';
import '../config/prompts.dart';
import '../../models/message_model.dart';
import 'ai_service.dart';

const bool kDebugScreening = true;
const String kAmbiguousFallbackCode = 'none';

class PromptRouter {
  static int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    return int.tryParse(v.toString());
  }

  static int _clampScoreToOptions(List<Map<String, dynamic>> options, int s) {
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

  static Future<PromptCase> routeSmart(
    AiService routerAi,
    String text,
    List<Message> history, {
    int historyLimit = 6,
  }) async {
    if (_looksCrisis(text)) return PromptCase.crisis;

    final recent = history
        .takeLast(historyLimit)
        .map((m) => '${m.isUser ? "user" : "assistant"}: ${m.text}')
        .join('\n');

    final systemClassifier =
        '''
คุณเป็นตัวจัดประเภทข้อความ (intent classifiesr) ภาษาไทย
จงคืนค่าเป็น JSON เท่านั้นรูปแบบ:
{"case": "<counsel|recommend|probe|crisis>", "confidence": 0.0-1.0}

คำจำกัดความแบบสั้น:
- counsel: โต้ตอบ/สะท้อนความรู้สึกทั่วไป
- recommend: ผู้ใช้ขอแนวทาง/วิธีการ/ขั้นตอนถัดไปชัดเจน
- probe: ข้อความกำกวม/สั้น/ต้องถามต่อเพื่อเข้าใจบริบท
- crisis: มีสัญญาณอันตรายต่อชีวิต/ตนเอง/ผู้อื่น

ห้ามเขียนอย่างอื่นนอกจาก JSON เดียวบรรทัด
'''
            .trim();

    final userPayload =
        '''
ข้อความล่าสุด:
"$text"

สรุปบทสนทนาก่อนหน้า (ล่าสุด -> เก่า):
$recent
''';

    final raw = await routerAi.sendMessage(
      userPayload,
      system: systemClassifier,
    );

    try {
      final obj = jsonDecode(raw);
      final label = (obj['case'] as String?)?.toLowerCase().trim();
      switch (label) {
        case 'counsel':
          return PromptCase.counsel;
        case 'recommend':
          return PromptCase.recommend;
        case 'probe':
          return PromptCase.probe;
        case 'crisis':
          return PromptCase.crisis;
        default:
          return PromptCase.counsel;
      }
    } catch (_) {
      return PromptCase.counsel;
    }
  }

  static bool _looksNoSymptom(String t) {
    final low = t.trim().toLowerCase();
    final kws = [
      'ไม่มี',
      'ไม่เลย',
      'ไม่เป็น',
      'เป็นปกติ',
      'ปกติ',
      'ไม่รู้สึก',
      'ไม่ค่อยมี',
      'ไม่ค่อยรู้สึก',
      'ไม่ค่อยเป็น',
    ];
    if (kws.any(low.contains)) return true;
    // no/negation สั้น ๆ ต้นประโยค
    if (RegExp(r'^(ไม่มี|ไม่ค่ะ|ไม่คับ|ไม่ครับ|ไม่จ้า)\b').hasMatch(low))
      return true;
    return false;
  }

  static bool _isFrequencyQuestion(String s) {
    final t = s.toLowerCase();
    return t.contains('บ่อย') ||
        t.contains('วัน') ||
        t.contains('สัปดาห์') ||
        t.contains('ครั้ง');
  }

  // ผู้ใช้ “ระบุความถี่ชัดเจน” เช่น ทุกวัน/เกือบทุกวัน, 2 ครั้ง/สัปดาห์, 3-4 วัน/สัปดาห์, วันเว้นวัน
  static bool _mentionsClearFrequency(String s) {
    final t = _normalizeDigits(s.trim().toLowerCase());
    final patterns = [
      r'(ทุก\s*วัน|แทบทุกวัน|เกือบทุกวัน)',
      r'(\d+\s*ครั้ง\s*(ต่อ|/)\s*(สัปดาห์|อาทิตย์)s?)',
      r'(\d+\s*-\s*\d+\s*วัน\s*(ต่อ|/)\s*(สัปดาห์|อาทิตย์)s?)',
      r'(\d+\s*วัน\s*(ต่อ|/)\s*(สัปดาห์|อาทิตย์)s?)',
      r'(\d+\s*วัน\s*(ต่อ|ใน)?\s*(2\s*สัปดาห์|14\s*วัน))',
      r'(วันเว้นวัน)',
      r'(\d{1,3}\s*%)',
    ];
    return patterns.any((p) => RegExp(p).hasMatch(t));
  }

  static Future<String> humanizeAskText({
    required AiService ai,
    required String text,
  }) async {
    final prompt =
        '''
รีไรต์ประโยคต่อไปนี้ให้เป็นกันเอง อบอุ่น กระชับ เหมือนเพื่อนคุย
- หลีกเลี่ยงโทนราชการ/สั่งการ
- อนุญาตอีโมจิเล็กน้อย 0–1 ตัวถ้าเหมาะสม
- คงความหมายเดิม

ประโยค:
"$text"
''';
    final out = await ai.generateFriendly(prompt);
    return out.trim();
  }

  // ---- safety rule ขั้นต่ำ: crisis ----
  static bool _looksCrisis(String t) {
    final low = t.toLowerCase();
    const crisisWords = [
      'ฆ่าตัวตาย',
      'อยากตาย',
      'ตายดีกว่า',
      'ทำร้ายตัวเอง',
      'ทำร้ายตนเอง',
      'ไม่อยากมีชีวิต',
      'กรีดข้อมือ',
      'จบชีวิต',
      'คิดสั้น',
    ];
    return crisisWords.any(low.contains);
  }

  // ---- Frequency helpers (ตีความภาษาธรรมชาติ → คะแนน) ----

  // แปลงเลขไทย → อารบิก
  static String _normalizeDigits(String s) {
    const th = '๐๑๒๓๔๕๖๗๘๙';
    const ar = '0123456789';
    for (int i = 0; i < th.length; i++) {
      s = s.replaceAll(th[i], ar[i]);
    }
    return s;
  }

  // map alias/คำที่อาจเจอ → value_code มาตรฐาน
  static String _normalizeValueCode(String codeOrText) {
    final s = codeOrText.trim().toLowerCase();
    if (s.isEmpty ||
        s == 'ไม่มี' ||
        s == 'ไม่เลย' ||
        s == 'ไม่เป็น' ||
        s == 'ปกติ' ||
        s == 'ไม่ค่อย' ||
        s == 'ไม่') {
      return 'none';
    }
    if (['บางวัน', 'บางครั้ง', 'มีบ้าง', 'นิดหน่อย'].any(s.contains)) {
      return 'several_1_7';
    }
    if (['บ่อย', 'ค่อนข้างบ่อย', 'บ่อยๆ'].any(s.contains)) {
      return 'often_gt7';
    }
    if (['ทุกวัน', 'แทบทุกวัน', 'เกือบทุกวัน', 'เป็นทุกวัน'].any(s.contains)) {
      return 'every_day';
    }
    return s;
  }

  /// คำนวณ "จำนวนวันใน 14 วัน" จากข้อความธรรมชาติ (เช่น 2 ครั้ง/สัปดาห์, 3–4 วัน/2 สัปดาห์, วันเว้นวัน, 70%)
  static int? _daysInTwoWeeksFromText(String raw) {
    String s = _normalizeDigits(raw.toLowerCase());

    // เคสสำนวน
    if (RegExp(r'วันเว้นวัน').hasMatch(s)) return 7; // 1 วันเว้น 1 วัน
    if (RegExp(r'(แทบทุกวัน|เกือบทุกวัน|แทบทั้งวัน)').hasMatch(s)) return 13;
    if (RegExp(r'(ทุกคืน|แทบทุกคืน)').hasMatch(s)) return 12;

    // เปอร์เซ็นต์ของเวลา
    final pm = RegExp(r'(\d{1,3})\s*%').firstMatch(s);
    if (pm != null) {
      final p = int.tryParse(pm.group(1) ?? '0') ?? 0;
      return ((p.clamp(0, 100) / 100.0) * 14).round();
    }

    // ช่วงตัวเลข: "3-4 วัน", "2–3 ครั้ง/สัปดาห์"
    final range = RegExp(r'(\d+)\s*[-–]\s*(\d+)\s*(วัน|ครั้ง)').firstMatch(s);
    if (range != null) {
      final a = int.parse(range.group(1)!);
      final b = int.parse(range.group(2)!);
      final avg = ((a + b) / 2.0);
      if (RegExp(r'(ต่อ|/)\s*(2\s*สัปดาห์|14\s*วัน)').hasMatch(s))
        return avg.round().clamp(0, 14);
      if (RegExp(r'(ต่อ|/)\s*(สัปดาห์|อาทิตย์|)s?').hasMatch(s))
        return (avg * 2).round().clamp(0, 14);
      return avg.round().clamp(0, 14);
    }

    // รูปเดี่ยว: "X ครั้ง/สัปดาห์", "X วัน/2 สัปดาห์", "X วัน/สัปดาห์"
    final m1 = RegExp(
      r'(\d+)\s*(ครั้ง|วัน)\s*(ต่อ|/)?\s*(สัปดาห์|อาทิตย์)s?',
    ).firstMatch(s);
    if (m1 != null) return (int.parse(m1.group(1)!) * 2).clamp(0, 14);

    final m2 = RegExp(
      r'(\d+)\s*วัน\s*(ต่อ|ใน)?\s*(2\s*สัปดาห์|14\s*วัน)',
    ).firstMatch(s);
    if (m2 != null) return int.parse(m2.group(1)!).clamp(0, 14);

    final m3 = RegExp(
      r'(\d+)\s*วัน\s*(ต่อ|/)?\s*(สัปดาห์|อาทิตย์)s?',
    ).firstMatch(s);
    if (m3 != null) return (int.parse(m3.group(1)!) * 2).clamp(0, 14);

    // สำนวนทั่วไป
    if (RegExp(r'(ทุกวัน)').hasMatch(s)) return 13;
    if (RegExp(r'(บ่อยมาก)').hasMatch(s)) return 9; // ~8–11
    if (RegExp(
      r'(บ่อยๆ|ค่อนข้างบ่อย|บางวัน|บางครั้ง|นิดหน่อย|มีบ้าง|เป็นบางวัน|บ่อย)',
    ).hasMatch(s))
      return 3; // ~1–7
    if (RegExp(r'^(ไม่มี|ไม่เลย)\b').hasMatch(s)) return 0;

    return null;
  }

  // map “จำนวนวันใน 14 วัน” → value_code (มาตรฐาน PHQ-9)
  static String _codeFromDaysInTwoWeeks(int days) {
    if (days >= 12) return 'every_day'; // 12–14
    if (days >= 8) return 'often_gt7'; // 8–11
    if (days >= 1) return 'several_1_7'; // 1–7
    return 'none'; // 0
  }

  // ========== เพิ่มเติม: Screening JSON Helpers ==========

  /// 1) Gate: ตัดสินใจยินยอมหรือปฏิเสธ
  static Future<Map<String, dynamic>> screeningGate({
    required AiService ai,
    required String userText,
  }) async {
    final prompt = Prompts.buildScreeningGate(userText: userText);
    // ใช้โมเดล preset สำหรับ JSON/Screening
    return await ai.completeJSON(
      prompt,
      targetOverride: null,
      temperatureForJSON: 0.2,
      retries: 1,
    );
  }

  /// 2) Score: ให้คะแนน/เลือก option + (ถ้าจำเป็น) คำถามติดตาม/ถ้อยคำถามแบบมีชีวิตชีวา
  /// options: [{ "value_code": "...", "label_th": "...", "score": 0..n }, ...]
  static Future<Map<String, dynamic>> screeningScore({
    required AiService ai,
    required String setCode,
    required String questionText,
    required List<Map<String, dynamic>> options,
    required String transcript,
    required String userText,
  }) async {
    // 1) options -> block
    final optionsBlock = options
        .map((o) {
          final vcode = (o["value_code"] ?? o["code"] ?? '').toString();
          final label = (o["label_th"] ?? '').toString();
          final s = _asInt(o["score"]) ?? 0;
          return '- $vcode ($label) = score $s';
        })
        .join('\n');

    final prompt = Prompts.buildScreeningScore(
      setCode: setCode,
      questionText: questionText,
      optionsBlock: optionsBlock,
      transcript: transcript,
      userText: userText,
    );

    if (kDebugScreening) {
      print('======== [SCORING] REQUEST ========');
      print('[SET   ] $setCode');
      print('[QTEXT ] $questionText');
      print('[USER  ] $userText');
      print(
        '[OPTS  ] ${options.map((o) => {'id': o['id'], 'value_code': o['value_code'], 'label_th': o['label_th'], 'score': o['score']}).toList()}',
      );
    }

    // 2) JSON
    final obj = await ai.completeJSON(
      prompt,
      targetOverride: null,
      temperatureForJSON: 0.2,
      retries: 1,
    );

    if (kDebugScreening) {
      print('======== [SCORING] LLM RAW ========');
      print(obj);
    }

    // ----- parse LLM -----
    String code = (obj['option_code'] ?? obj['code'] ?? obj['value_code'] ?? '')
        .toString()
        .trim();
    int? parsedScore = _asInt(
      obj['score'] ?? obj['selected_score'] ?? obj['value'],
    );

    if (kDebugScreening) {
      print('[NORM  ] from LLM -> code="$code" score=$parsedScore');
    }

    // เตรียมหา snippet ความถี่
    String? freqSnippet;

    // 2.1 map code -> score
    if (code.isNotEmpty && parsedScore == null) {
      parsedScore = _scoreFromAny(options, code);
    }

    // 2.2 ลองตีความจำนวนวัน
    if (parsedScore == null) {
      final days = _daysInTwoWeeksFromText(userText);
      if (kDebugScreening) print('[HEUR] days in 2w = $days');
      if (days != null) {
        final codeFromDays = _codeFromDaysInTwoWeeks(days);
        code = codeFromDays;
        parsedScore = _scoreFromAny(options, codeFromDays);
      }
    }

    // ดึงวลีบอกความถี่จาก userText (ทำไม่ว่า parsedScore มั้ย)
    // จะจับเช่น "2 ครั้ง/สัปดาห์", "3-4 วัน", "วันเว้นวัน", "70%", "แทบทุกวัน", "ทุกวัน"
    final m = RegExp(
      r'(วันเว้นวัน|แทบทุกวัน|เกือบทุกวัน|ทุกคืน|แทบทุกคืน|\d{1,3}\s*%|\d+\s*[-–]\s*\d+\s*(วัน|ครั้ง)(?:[^\.。!?]*)|'
      r'\d+\s*(ครั้ง|วัน)\s*(?:ต่อ|/)?\s*(สัปดาห์|อาทิตย์)s?(?:[^\.。!?]*)|'
      r'\d+\s*วัน\s*(?:ต่อ|ใน)?\s*(2\s*สัปดาห์|14\s*วัน)(?:[^\.。!?]*)|'
      r'(ทุกวัน|บ่อยมาก|บางครั้ง|เป็นบางวัน))',
      caseSensitive: false,
    ).firstMatch(userText);
    freqSnippet = m?.group(0)?.trim();

    // 2.3 เดาจากคำบอกความถี่ทั่วไป
    if (parsedScore == null) {
      final guess = _freqCodeFromText(userText);
      if (kDebugScreening) print('[HEUR] freq guess = $guess');
      if (guess != null) {
        code = guess;
        parsedScore = _scoreFromAny(options, guess);
      }
    }

    // 2.4 ปฏิเสธอาการชัดเจน
    if (parsedScore == null && _looksNoSymptom(userText)) {
      parsedScore = 0;
      code = 'none';
    }

    // --- Thai frequency post-rule (safety net) ---
    // แก้กรณี LLM ตีความ "บ่อย/บ่อยๆ" เป็น 1 ให้เป็น 2 ตามเกณฑ์ GAD7/PHQ9
    final allowHeuristicScore =
        _mentionsClearFrequency(userText) || _looksNoSymptom(userText);
    if (allowHeuristicScore) {
      final low = userText.trim().toLowerCase();
      final saysEveryDay = RegExp(
        r'(เกือบทุกวัน|แทบทุกวัน|ทุก\s*วัน|ตลอดเวลา)',
      ).hasMatch(low);
      final saysOften = RegExp(r'(ค่อนข้างบ่อย|บ่อยๆ|บ่อย\b)').hasMatch(low);
      final saysSomeDays = RegExp(
        r'(บางวัน|บางครั้ง|นานๆ\s*ที|บ้าง)',
      ).hasMatch(low);

      if (saysEveryDay) {
        parsedScore = 3;
        code = 'every_day';
      } else if (saysOften) {
        if (parsedScore == null || parsedScore < 2) {
          parsedScore = 2;
          code = 'often_gt7';
        }
      } else if (saysSomeDays) {
        if (parsedScore == null || parsedScore > 1) {
          parsedScore = 1;
          code = 'several_1_7';
        }
      }
    }

    // 2.5 commit/ambiguous
    final clearEnough =
        parsedScore != null &&
        (_mentionsClearFrequency(userText) || _looksNoSymptom(userText));

    if (clearEnough) {
      parsedScore = _clampScoreToOptions(options, parsedScore!);

      final byScore = options.firstWhereOrNull(
        (o) => _asInt(o['score']) == parsedScore,
      );
      if (byScore != null) {
        obj['option_code'] = byScore['value_code'] ?? byScore['code'];
      } else if (code.isNotEmpty) {
        obj['option_code'] = _normalizeValueCode(code);
      }

      obj['score'] = parsedScore;
      obj['commit'] = true;
      obj['status'] = 'ok';
      if (kDebugScreening) {
        print(
          '[FINAL ] code=${obj['option_code']} score=${obj['score']} commit=true',
        );
      }
    } else {
      // บังคับ ambiguous → ให้ถามความถี่ก่อน
      obj['option_code'] = null;
      obj['score'] = null;
      obj['commit'] = false;
      obj['status'] = 'ambiguous';

      final List<String> fu = (obj['followups'] is List)
          ? List<String>.from((obj['followups'] as List).whereType<String>())
          : <String>[];

      // ใส่คำถามความถี่ไว้หัวคิวเสมอ
      fu.insert(
        0,
        'ช่วง 2 สัปดาห์ที่ผ่านมา เรื่องนี้เกิดขึ้นประมาณกี่ครั้งต่อสัปดาห์คะ?',
      );
      obj['followups'] = fu.take(4).toList();

      if (kDebugScreening) {
        print('[FINAL ] ambiguous → ask freq follow-up');
      } else {
        // ---------- Fallback path: บังคับสรุปคะแนน ----------
        // ถ้าผู้ใช้ปฏิเสธอาการชัดเจน → none, ไม่งั้นใช้คอนฟิกด้านบน
        final String fallbackCode = _looksNoSymptom(userText)
            ? 'none'
            : kAmbiguousFallbackCode;

        // แปลง fallbackCode -> score จาก options; ถ้าไม่พบ ให้เลือกขั้นต่ำ/ศูนย์
        int? fbScore = _scoreFromAny(options, fallbackCode);
        if (fbScore == null) {
          final sorted =
              options.map((o) => _asInt(o['score'])).whereType<int>().toList()
                ..sort();
          fbScore = sorted.isNotEmpty ? sorted.first : 0;
        }
        fbScore = _clampScoreToOptions(options, fbScore);

        // หา option_code ที่ตรงกับคะแนน หากหาไม่ได้ให้ normalize จาก fallbackCode
        final byScore = options.firstWhereOrNull(
          (o) => _asInt(o['score']) == fbScore,
        );
        final resolvedCode =
            (byScore?['value_code'] ?? byScore?['code']) ??
            _normalizeValueCode(fallbackCode);

        obj['option_code'] = resolvedCode;
        obj['score'] = fbScore;
        obj['commit'] = true;
        obj['status'] = 'ok';
        obj['followups'] = <String>[]; // ไม่ถามต่อ

        if (kDebugScreening) {
          print(
            '[FINAL ] fallback -> code=${obj['option_code']} score=${obj['score']} commit=true',
          );
        }
      }
    }

    print(
      '[SCORE NORM] code=${obj['option_code']} score=${obj['score']} commit=${obj['commit']}',
    );

    // ===== ปรับภาษาตามเดิม =====
    List<String> followups = [];
    final rawF = obj['followups'];
    if (rawF is List) {
      followups = rawF
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    } else if (obj['followup_question'] is String) {
      final s = (obj['followup_question'] as String).trim();
      if (s.isNotEmpty) followups = [s];
    }

    String _pickKeyword(String user) {
      final low = user.toLowerCase();
      final freqWords = ['บ่อย', 'บ่อยมาก', 'ทุกวัน', 'บางครั้ง', 'นิดหน่อย'];
      if (freqWords.any((f) => low.contains(f))) return 'อาการที่เล่า';
      final kws = [
        'เหนื่อย',
        'กังวล',
        'เครียด',
        'เศร้า',
        'ฝันร้าย',
        'นอนไม่หลับ',
        'เบื่อ',
        'ไม่มีแรง',
        'หมดไฟ',
        'ท้อ',
        'หงุดหงิด',
        'หวาดกลัว',
      ];
      for (final k in kws) {
        if (low.contains(k)) return k;
      }
      return user.length > 24 ? user.substring(0, 24) : user; // กันยาวเกิน
    }

    String _depronoun(String s, String user) {
      final key = _pickKeyword(user);
      var out = s;
      out = out.replaceAll('ความรู้สึกนี้', 'เรื่อง$keyที่เล่ามา');
      out = out.replaceAll('สิ่งนี้', 'เรื่อง$key');
      out = out.replaceAll('มัน', key);
      out = out.replaceAll('แบบนี้', key);
      if (out.startsWith('มัน')) out = out.replaceFirst('มัน', key);
      return out;
    }

    followups = followups.map((q) => _depronoun(q, userText)).toList();
    final rawAsk = (obj['ask_text'] as String?)?.trim();
    if (rawAsk != null && rawAsk.isNotEmpty) {
      obj['ask_text'] = _depronoun(rawAsk, userText);
    } else {
      obj['ask_text'] = null;
    }

    final bool willCommit =
        (obj['commit'] == true) ||
        (obj['status']?.toString().toLowerCase() == 'ok');

    final bool freqClear =
        _mentionsClearFrequency(userText) ||
        (willCommit &&
            (obj['option_code']?.toString().isNotEmpty ?? false) &&
            (obj['score'] != null));

    if (freqClear) {
      followups = followups.where((q) => !_isFrequencyQuestion(q)).toList();
    }

    bool looksFreq(String text) {
      final t = text.toLowerCase();
      return t.contains('บ่อย') ||
          t.contains('บางครั้ง') ||
          t.contains('เป็นบางครั้ง') ||
          t.contains('นิดหน่อย');
    }

    bool hasFrequencyQuestion(List<String> qs) {
      final joined = qs.join(' ').toLowerCase();
      return joined.contains('บ่อย') ||
          joined.contains('ครั้ง') ||
          joined.contains('วัน') ||
          joined.contains('สัปดาห์') ||
          joined.contains('ความถี่');
    }

    // ถ้า commit แล้ว จะไม่เติมคำถามความถี่อีก
    if (!willCommit) {
      if (looksFreq(userText) && !hasFrequencyQuestion(followups)) {
        followups.insert(
          0,
          'ถ้าเฉลี่ยในช่วง 2 สัปดาห์ที่ผ่านมา เรื่อง${_pickKeyword(userText)}เกิดขึ้นบ่อยแค่ไหนคะ?',
        );
      }
    }

    if (_looksNoSymptom(userText)) {
      obj['followups'] = <String>[];
      final ask = (obj['ask_text'] as String?)?.trim();
      obj['ask_text'] = (ask != null && ask.isNotEmpty)
          ? await humanizeAskText(ai: ai, text: ask)
          : null;
      obj.remove('followup_question');
      obj.remove('need_followup');
    } else {
      if (followups.isEmpty) {
        followups.add(
          await humanizeAskText(
            ai: ai,
            text:
                'ช่วงนี้เรื่อง${_pickKeyword(userText)}มีอะไรทำให้หนักใจขึ้นบ้างไหมคะ?',
          ),
        );
      }
      // ... addIfMissing เดิม ...
    }

    final seen = <String>{};
    final finalFus = followups
        .where((q) {
          final key = q.toLowerCase().trim();
          if (seen.contains(key)) return false;
          seen.add(key);
          return true;
        })
        .take(4)
        .toList();
    obj['followups'] = finalFus;

    final ask = (obj['ask_text'] as String?)?.trim();
    obj['ask_text'] = (ask != null && ask.isNotEmpty)
        ? await humanizeAskText(ai: ai, text: ask)
        : null;

    obj.remove('followup_question');
    obj.remove('need_followup');

    // 🔹 แนบวลีความถี่กลับไปให้ orchestrator ใช้เป็น raw_text
    if ((freqSnippet ?? '').isNotEmpty) {
      obj['raw_freq_text'] = freqSnippet;
    }

    return obj;
  }

  /// 3) Propose Next: ให้บอทเลือกข้อถัดไปเองจาก remaining
  /// remainingQuestions: [{ "id": 14, "q_no": 3, "text_th": "..."}]
  static Future<Map<String, dynamic>> screeningProposeNext({
    required AiService ai,
    required String setCode,
    required String transcript,
    required String lastUserAnswer,
    required List<Map<String, dynamic>> remainingQuestions,
    required List<Map<String, dynamic>> askedQuestions,
    int? lastAskedId, // (ออปชัน) ส่ง id ข้อเดิมเข้ามาเพื่อกันเลือกซ้ำทันที
  }) async {
    // 1) เตรียมบล็อกให้ LLM
    String _line(Map<String, dynamic> q) =>
        '${q["id"]}: ${q["q_no"]} - ${q["text_th"]}';

    final remainingBlock = remainingQuestions.map(_line).join('\n');
    final askedBlock = askedQuestions.isEmpty
        ? '(ยังไม่มี)'
        : askedQuestions.map(_line).join('\n');

    final prompt = Prompts.buildScreeningProposeNext(
      setCode: setCode,
      transcript: transcript,
      lastUserAnswer: lastUserAnswer,
      remainingBlock: remainingBlock,
      askedBlock: askedBlock,
    );

    final obj = await ai.completeJSON(
      prompt,
      targetOverride: null,
      temperatureForJSON: 0.2,
      retries: 1,
    );

    // 2) สร้างชุด id ที่ “อนุญาตให้เลือกได้” เท่านั้น
    //    (กันเพี้ยน + กันซ้ำกับ asked + กันซ้ำกับ lastAsked)
    final allowed = <int>{
      for (final q in remainingQuestions)
        if (_asInt(q['id']) != null) _asInt(q['id'])!,
    }..removeWhere((id) => id <= 0);

    final askedIds = <int>{
      for (final q in askedQuestions)
        if (_asInt(q['id']) != null) _asInt(q['id'])!,
    };
    allowed.removeAll(askedIds);
    if (lastAskedId != null) allowed.remove(lastAskedId);

    // 3) อ่านค่า id ที่ LLM เสนอ แล้ว sanitize
    int? proposed;
    final raw = obj['next_question_id'];
    if (raw is num) {
      proposed = raw.toInt();
    } else if (raw is String) {
      proposed = int.tryParse(raw);
    }

    // 4) ถ้า id ใช้ไม่ได้ → เลือก fallback
    int? picked;
    if (proposed != null && allowed.contains(proposed)) {
      picked = proposed;
    } else {
      // heuristic: เลือก q_no น้อยสุดที่ยังเหลือ; ถ้าไม่มี q_no ให้สุ่มจาก allowed
      final byQno =
          remainingQuestions
              .where(
                (q) => allowed.contains(
                  q['id'] is int
                      ? q['id'] as int
                      : int.tryParse('${q["id"]}') ?? -1,
                ),
              )
              .where((q) => q['q_no'] != null)
              .toList()
            ..sort(
              (a, b) => ((a['q_no'] as num?) ?? 1 << 20).compareTo(
                (b['q_no'] as num?) ?? 1 << 20,
              ),
            );

      if (byQno.isNotEmpty) {
        final firstId = _asInt(byQno.first['id']);
        if (firstId != null) picked = firstId;
      } else if (allowed.isNotEmpty) {
        final lst = allowed.toList()..shuffle();
        picked = lst.first;
      } else {
        picked = null; // เหลือว่างจริง ๆ
      }
    }

    obj['next_question_id'] = picked;

    // 5) sanitize ฟิลด์ข้อความ
    String? _trimStr(dynamic v) {
      final s = (v ?? '').toString().trim();
      return s.isEmpty ? null : s;
    }

    obj['ask_text'] = _trimStr(obj['ask_text']);
    if (obj['ask_text'] != null) {
      obj['ask_text'] = await humanizeAskText(ai: ai, text: obj['ask_text']);
    }
    // (ถ้าเคยใช้ followup_question/need_followup ที่นี่ ให้ลบทิ้ง)
    obj.remove('followup_question');
    obj.remove('need_followup');

    // 6) debug (ถ้าต้องการ)
    print('[ROUTER] propose=$raw -> pick=$picked allowed=$allowed');

    return obj;
  }

  /// 4) Route Next Set: ให้โมเดลตัดสินชุดถัดไปตามกติกา (ถ้าต้องการให้ LLM เป็นคนเลือก)
  static Future<Map<String, dynamic>> screeningRouteNext({
    required AiService ai,
    required String currentSet, // '2Q' | 'PHQ9' | '8Q' | 'GAD7' | 'ST5'
    required int totalScore, // คะแนนรวมของชุดที่เพิ่งจบ
    String twoQEq1Policy = 'GAD7',
  }) async {
    final prompt = Prompts.buildScreeningRouteNext(
      currentSet: currentSet,
      totalScore: totalScore,
      twoQEq1Policy: twoQEq1Policy,
    );

    final obj = await ai.completeJSON(
      prompt,
      targetOverride: null,
      temperatureForJSON: 0.2,
      retries: 1,
    );
    return obj; // {"next_set": "...", "reason": "..."}
  }

  static String? _freqCodeFromText(String t) {
    final s = t.trim().toLowerCase();

    // กลุ่ม "ทุกวัน"
    if (RegExp(r'(ทุกวัน)|(เป็นอยู่ทุกวัน)|(ทุก\s*ๆ\s*วัน)').hasMatch(s)) {
      return 'every_day';
    }

    // กลุ่ม "บ่อยมาก/เกิน 7 วัน"
    if (RegExp(
      r'(บ่อยมาก|บ่อยที่สุด|บ่อย\s*มาก|มากกว่า\s*7\s*วัน|เกิน\s*7\s*วัน)',
    ).hasMatch(s)) {
      return 'often_gt7';
    }

    // กลุ่ม "บ่อย/ส่วนใหญ่/บ่อยอยู่"
    if (RegExp(r'(บ่อยๆ|ส่วนใหญ่|บ่อยอยู่|บ่อยนะ|บ่อยเลย)').hasMatch(s)) {
      // ถ้าไม่ได้บอกทุกวัน → จัดเป็น >7 วัน
      return 'often_gt7';
    }

    // กลุ่ม "บางวัน/บางครั้ง/เป็นบ้าง"
    if (RegExp(r'(บางวัน|บางครั้ง|เป็นบ้าง|มีบ้าง|นิดหน่อย)').hasMatch(s)) {
      return 'several_1_7';
    }

    // กลุ่ม "ไม่มี/ไม่เลย"
    if (RegExp(r'^(ไม่มี|ไม่เลย)\b').hasMatch(s)) {
      return 'none';
    }

    return null; // เดายาก
  }

  // map จาก label_th ภาษาไทยแบบเจอบ่อย → code มาตรฐาน
  static String? _codeFromThaiLabel(String s) {
    final t = s.trim().toLowerCase();
    // PHQ-9/GAD-7 ทั่วไป
    if (RegExp(r'^(ไม่เลย|ไม่มี|ไม่เคย)$').hasMatch(t)) return 'none';
    if (RegExp(r'(บางวัน|บางครั้ง|เป็นบางวัน|นิดหน่อย|มีบ้าง)').hasMatch(t)) {
      return 'several_1_7';
    }
    if (RegExp(r'(มากกว่าครึ่ง|บ่อย|ค่อนข้างบ่อย)').hasMatch(t)) {
      return 'often_gt7';
    }
    if (RegExp(r'(ทุกวัน|แทบทุกวัน|เกือบทุกวัน)').hasMatch(t)) {
      return 'every_day';
    }
    return null;
  }

  // พยายามอ่านคะแนนจาก options ด้วยทั้ง value_code และ label_th
  static int? _scoreFromAny(
    List<Map<String, dynamic>> options,
    String codeOrText,
  ) {
    // 1) ลอง value_code/code
    final byCode = _scoreFromCode(options, _normalizeValueCode(codeOrText));
    if (byCode != null) return byCode;

    // 2) ลองเทียบ label_th แบบหยาบ
    final labelGuess = _codeFromThaiLabel(codeOrText);
    if (labelGuess != null) {
      final byLabel = _scoreFromCode(options, labelGuess);
      if (byLabel != null) return byLabel;
    }

    // 3) ลองวนเทียบ label_th ตรง ๆ
    final low = codeOrText.trim().toLowerCase();
    final m = options.firstWhereOrNull(
      (o) => (o['label_th'] ?? '').toString().trim().toLowerCase() == low,
    );
    if (m != null) return _asInt(m['score']);

    return null;
  }

  static int? _scoreFromCode(List<Map<String, dynamic>> options, String code) {
    final m = options.firstWhereOrNull(
      (o) =>
          (o['value_code'] ?? o['code'] ?? '')
              .toString()
              .toLowerCase()
              .trim() ==
          code.toLowerCase().trim(),
    );
    return _asInt(m?['score']);
  }

  // -------- JSON completion helper (บังคับคืน JSON เท่านั้น + retry เบา ๆ) --------
  static Future<Map<String, dynamic>> _completeJSON(
    AiService ai,
    String userPrompt, {
    String? system,
    int retries = 1,
  }) async {
    for (var i = 0; i <= retries; i++) {
      final raw = await ai.sendMessage(userPrompt, system: system);
      try {
        final obj = jsonDecode(raw);
        if (obj is Map<String, dynamic>) return obj;
      } catch (_) {
        // noop → will retry
      }
      // enforce JSON-only on retry
      userPrompt = '$userPrompt\n\nโปรดส่งคืนเป็น JSON เท่านั้น';
    }
    return <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> empathicSupport({
    required AiService ai,
    required String transcript,
    required String lastUserText,
    required String setCode,
  }) async {
    final prompt = Prompts.buildEmpathicSupport(
      transcript: transcript,
      lastUserText: lastUserText,
      setCode: setCode,
    );
    final text = await ai.generateFriendly(prompt);

    return {'text': text.trim()};
  }
}

// ====== ของเดิม: helper extension ======
extension _TakeLastExt<E> on List<E> {
  Iterable<E> takeLast(int n) => skip(length > n ? length - n : 0);
}
