// chatbot_example/lib/services/ai/base_llm_client.dart
import 'dart:async';
import 'dart:convert';

class LlmCallMeta {
  final String provider; // 'openai' | 'anthropic' | 'gemini' | 'deepseek'
  final String modelName; // ชื่อรุ่นที่ตอบจริง ๆ
  final int latencyMs; // ระยะเวลาตอบ (ms)
  final DateTime? answeredAt; // เวลาได้คำตอบ (optional)
  final Map<String, dynamic>? extra; // usage/พารามิเตอร์อื่น ๆ (optional)
  final int? score; // คะแนนของคำถาม (optional – เติมตอน commit)

  const LlmCallMeta({
    required this.provider,
    required this.modelName,
    required this.latencyMs,
    this.answeredAt,
    this.extra,
    this.score,
  });

  /// map ให้ตรงชื่อคอลัมน์ในตาราง PG: provider, model_name, latency_ms, meta, score, answered_at
  Map<String, dynamic> toMap() => {
    'provider': provider,
    'model_name': modelName,
    'latency_ms': latencyMs,
    if (answeredAt != null) 'answered_at': answeredAt!.toIso8601String(),
    if (extra != null) 'meta': extra,
    if (score != null) 'score': score,
  };

  @override
  String toString() => jsonEncode(toMap());
}

abstract class BaseLlmClient {
  LlmCallMeta? get lastMeta;

  Future<String> send({
    required String systemPrompt,
    required String userMessage,
    required String model,
    double temperature,
    int maxTokens,
  });
}
