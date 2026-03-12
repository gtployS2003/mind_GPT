import '../config/env.dart';
import 'dart:convert';
import 'base_llm_client.dart';
import 'openai_client.dart';
import 'anthropic_client.dart';
import 'gemini_client.dart';
import 'deepseek_client.dart';

/// ผู้ให้บริการ LLM ที่รองรับ
enum AiProvider { openai, anthropic, gemini, deepseek }

/// เป้าหมาย LLM ปัจจุบัน: ระบุผู้ให้บริการ + ชื่อโมเดลของค่ายนั้น ๆ
class LlmTarget {
  final AiProvider provider;
  final String model;
  const LlmTarget(this.provider, this.model);
}

/// Service ตัวกลาง เลือก client ตามโมเดลที่ตั้งค่าไว้
class AiService {
  LlmCallMeta? _lastMeta; // เก็บคอลล่าสุด
  LlmCallMeta? get lastMeta => _lastMeta;
  // ===== Clients ของแต่ละค่าย =====
  late final BaseLlmClient _openai;
  late final BaseLlmClient _claude;
  late final BaseLlmClient _gemini;
  late final BaseLlmClient _deepseek;

  // เก็บคีย์ไว้เช็กเวลาส่ง
  late final String _oaiKey, _claKey, _gemKey, _dskKey;

  // ===== ค่าตั้งต้น =====
  LlmTarget _current = const LlmTarget(AiProvider.openai, 'gpt-4o-mini');
  String _systemPrompt =
      'คุณเป็นนักสุขภาพจิตที่ช่วยให้คำปรึกษาและสนับสนุนทางอารมณ์แก่ผู้ใช้ในภาษาไทย';
  double _temperature = 0.7;
  int _maxTokens = 200;

  /// สร้างด้วยคีย์จาก Env (หรือ override ผ่านพารามิเตอร์)
  AiService({
    String? openAiKey,
    String? anthropicKey,
    String? geminiKey,
    String? deepseekKey,
  }) {
    _oaiKey = (openAiKey ?? Env.openAiKey).trim();
    _claKey = (anthropicKey ?? Env.anthropicKey).trim();
    _gemKey = (geminiKey ?? Env.geminiKey).trim();
    _dskKey = (deepseekKey ?? Env.deepseekKey).trim();

    _openai = OpenAIClient(apiKey: _oaiKey);
    _claude = AnthropicClient(apiKey: _claKey);
    _gemini = GeminiClient(apiKey: _gemKey);
    _deepseek = DeepSeekClient(apiKey: _dskKey);
  }

  // ===== setters / getters =====
  void setTarget(LlmTarget target) => _current = target;

  void setSystemPrompt(String prompt) => _systemPrompt = prompt;

  void setGeneration({double? temperature, int? maxTokens}) {
    if (temperature != null) _temperature = temperature;
    if (maxTokens != null) _maxTokens = maxTokens;
  }

  /// โมเดล default สำหรับงาน JSON/Screening (ถูก-เร็ว)
  /// เลือกค่ายแรกที่มี API key พร้อมใช้งาน
  LlmTarget get screeningDefaultTarget {
    return _current;
  }

  LlmTarget get current => _current;
  String get systemPrompt => _systemPrompt;

  /// ส่งข้อความไปยังโมเดลที่ตั้งไว้
  Future<String> sendMessage(String userMessage, {String? system}) async {
    final sys = system ?? _systemPrompt;

    String out;
    switch (_current.provider) {
      case AiProvider.openai:
        _ensureKey(_oaiKey, 'OpenAI');
        out = await _openai.send(
          systemPrompt: sys,
          userMessage: userMessage,
          model: _current.model,
          temperature: _temperature,
          maxTokens: _maxTokens,
        );
        _lastMeta = _openai.lastMeta; // ← เก็บ meta
        return out;

      case AiProvider.anthropic:
        _ensureKey(_claKey, 'Anthropic');
        out = await _claude.send(
          systemPrompt: sys,
          userMessage: userMessage,
          model: _current.model,
          temperature: _temperature,
          maxTokens: _maxTokens,
        );
        _lastMeta = _claude.lastMeta;
        return out;

      case AiProvider.gemini:
        _ensureKey(_gemKey, 'Gemini');
        out = await _gemini.send(
          systemPrompt: sys,
          userMessage: userMessage,
          model: _current.model,
          temperature: _temperature,
          maxTokens: _maxTokens,
        );
        _lastMeta = _gemini.lastMeta;
        return out;

      case AiProvider.deepseek:
        _ensureKey(_dskKey, 'DeepSeek');
        out = await _deepseek.send(
          systemPrompt: sys,
          userMessage: userMessage,
          model: _current.model,
          temperature: _temperature,
          maxTokens: _maxTokens,
        );
        _lastMeta = _deepseek.lastMeta;
        return out;
    }
  }

  Future<String> generateFriendly(
    String userMessage, {
    LlmTarget? targetOverride,
    double temperature = 0.9,
    int maxTokens = 150,
  }) {
    const sys = '''
คุณช่วยรีไรต์ประโยคภาษาไทยให้เป็นกันเอง อบอุ่น กระชับ เหมือนเพื่อนคุย
- หลีกเลี่ยงโทนราชการหรือการสั่งการ
- ใช้ประโยคสั้น ๆ อ่านง่าย
- อนุญาตอีโมจิเล็กน้อย 0–1 ตัว ถ้าเหมาะสม
- ห้ามเปลี่ยนความหมายของต้นฉบับ
''';

    return sendMessageOnce(
      userMessage,
      system: sys,
      targetOverride: targetOverride ?? screeningDefaultTarget,
      temperature: temperature,
      maxTokens: maxTokens,
    );
  }

  // โยน error อ่านง่ายถ้าคีย์ว่าง
  void _ensureKey(String key, String providerName) {
    if (key.isEmpty) {
      throw Exception(
        '$providerName API key is missing. โปรดใส่ --dart-define สำหรับ $providerName',
      );
    }
  }

  /// ส่งข้อความและ "บังคับคืนค่าเป็น JSON" พร้อม retry เบา ๆ
  /// - system: ถ้าต้องการ override system prompt เป็นครั้งๆ ไป
  /// - targetOverride: ใช้โมเดล/ค่ายอื่นเฉพาะครั้งนี้ (ไม่เปลี่ยนค่า default)
  /// - temperatureForJSON: ค่า temp ที่ต่ำหน่อยเพื่อความเสถียรของ JSON
  Future<Map<String, dynamic>> completeJSON(
    String userPrompt, {
    String? system,
    LlmTarget? targetOverride,
    int retries = 1,
    double temperatureForJSON = 0.2,
    int? maxTokensForJSON,
  }) async {
    final prevTarget = _current;
    final prevTemp = _temperature;
    final prevMaxTok = _maxTokens;

    if (targetOverride != null) _current = targetOverride;
    _temperature = temperatureForJSON;
    if (maxTokensForJSON != null) _maxTokens = maxTokensForJSON;

    try {
      var prompt = userPrompt;
      for (var i = 0; i <= retries; i++) {
        final raw = await sendMessage(prompt, system: system);
        final obj = _tryParseJson(raw);
        if (obj != null) {
          // แนบ telemetry ถ้ามี
          final meta = _lastMeta;
          if (meta != null) obj['__telemetry'] = meta.toMap();
          return obj;
        }
        prompt = '$userPrompt\n\nโปรดส่งคืนเป็น JSON เท่านั้น';
      }
      return <String, dynamic>{};
    } finally {
      _current = prevTarget;
      _temperature = prevTemp;
      _maxTokens = prevMaxTok;
    }
  }

  /// parser แบบหยืดหยุ่น: ดึง JSON ก้อนแรกจากสตริงที่อาจมีข้อความเกินมา
  Map<String, dynamic>? _tryParseJson(String raw) {
    try {
      // เคสปกติ: เป็น JSON ล้วน
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // ลองดึง {...} ก้อนแรกออกมา
      final start = raw.indexOf('{');
      final end = raw.lastIndexOf('}');
      if (start >= 0 && end > start) {
        final snippet = raw.substring(start, end + 1);
        try {
          final d = jsonDecode(snippet);
          if (d is Map<String, dynamic>) return d;
        } catch (_) {}
      }
    }
    return null;
  }

  /// helper: ส่งข้อความครั้งเดียว โดยระบุ targetOverride ได้
  Future<String> sendMessageOnce(
    String userMessage, {
    String? system,
    LlmTarget? targetOverride,
    double? temperature,
    int? maxTokens,
  }) async {
    final prevTarget = _current;
    final prevTemp = _temperature;
    final prevMaxTok = _maxTokens;

    if (targetOverride != null) _current = targetOverride;
    if (temperature != null) _temperature = temperature;
    if (maxTokens != null) _maxTokens = maxTokens;

    try {
      return await sendMessage(userMessage, system: system);
    } finally {
      _current = prevTarget;
      _temperature = prevTemp;
      _maxTokens = prevMaxTok;
    }
  }
}
