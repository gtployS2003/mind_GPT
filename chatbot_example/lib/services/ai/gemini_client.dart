import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_llm_client.dart';

class GeminiClient implements BaseLlmClient {
  final String apiKey;
  final String baseUrl;
  GeminiClient({
    required this.apiKey,
    this.baseUrl = 'https://generativelanguage.googleapis.com',
  });

  LlmCallMeta? _lastMeta;
  @override
  LlmCallMeta? get lastMeta => _lastMeta;

  @override
  Future<String> send({
    required String systemPrompt,
    required String userMessage,
    required String model,
    double temperature = 0.7,
    int maxTokens = 200,
  }) async {
    final sw = Stopwatch()..start();
    final modelPath = model.startsWith('models/') ? model : 'models/$model';
    final url = Uri.parse(
      '$baseUrl/v1beta/$modelPath:generateContent?key=$apiKey',
    );

    final res = await http
        .post(
          url,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'system_instruction': {
              'parts': [
                {'text': systemPrompt},
              ],
            },
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': userMessage},
                ],
              },
            ],
            'generationConfig': {
              'temperature': temperature,
              'maxOutputTokens': maxTokens,
            },
          }),
        )
        .timeout(const Duration(seconds: 40));
    sw.stop();

    final answeredAt = DateTime.now();

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);

      _lastMeta = LlmCallMeta(
        provider: 'gemini',
        modelName: model, // API ไม่คืนชื่อรุ่นเสมอไป ใช้ค่าที่ส่งเข้าไป
        latencyMs: sw.elapsedMilliseconds,
        answeredAt: answeredAt,
        extra: {
          // Gemini บางรุ่นไม่มี usage -> เก็บ promptFeedback ไว้ดูภายหลัง
          'usage': data['usage'] ?? data['promptFeedback'],
          'temperature': temperature,
          'max_tokens': maxTokens,
        },
      );

      final candidates = data['candidates'] as List?;
      if (candidates != null && candidates.isNotEmpty) {
        final parts = candidates[0]['content']?['parts'] as List?;
        if (parts != null && parts.isNotEmpty) {
          final text = (parts[0]['text'] as String?)?.trim();
          if (text != null && text.isNotEmpty) return text;
        }
      }
      return 'No response';
    }

    _lastMeta = LlmCallMeta(
      provider: 'gemini',
      modelName: model,
      latencyMs: sw.elapsedMilliseconds,
      answeredAt: answeredAt,
      extra: {'http_status': res.statusCode, 'body': res.body},
    );
    throw Exception('Gemini error ${res.statusCode}: ${res.body}');
  }
}
