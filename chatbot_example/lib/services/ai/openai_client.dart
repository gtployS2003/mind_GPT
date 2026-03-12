import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_llm_client.dart';

class OpenAIClient implements BaseLlmClient {
  final String apiKey;
  final String baseUrl; // ปกติ: https://api.openai.com
  OpenAIClient({required this.apiKey, this.baseUrl = 'https://api.openai.com'});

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
    final url = Uri.parse('$baseUrl/v1/chat/completions');

    final res = await http
        .post(
          url,
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': model,
            'messages': [
              {'role': 'system', 'content': systemPrompt},
              {'role': 'user', 'content': userMessage},
            ],
            'temperature': temperature,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(const Duration(seconds: 40));
    sw.stop();

    final answeredAt = DateTime.now();

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);

      final content =
          (data['choices'] is List && (data['choices'] as List).isNotEmpty)
          ? (data['choices'][0]['message']['content'] as String).trim()
          : 'No response';

      // เก็บเมตาของ call ล่าสุด (ให้ตรงกับสัญญา LlmCallMeta)
      _lastMeta = LlmCallMeta(
        provider: 'openai',
        modelName: (data['model'] ?? model).toString(), // เดิม model:
        latencyMs: sw.elapsedMilliseconds,
        answeredAt: answeredAt,
        extra: {
          // เดิม meta:
          'usage': data['usage'],
          'temperature': temperature,
          'max_tokens': maxTokens,
        },
      );

      return content;
    }

    // บันทึก meta เคส error ด้วย
    _lastMeta = LlmCallMeta(
      provider: 'openai',
      modelName: model, // เดิม model:
      latencyMs: sw.elapsedMilliseconds,
      answeredAt: answeredAt,
      extra: {'http_status': res.statusCode, 'body': res.body}, // เดิม meta:
    );
    throw Exception('OpenAI error ${res.statusCode}: ${res.body}');
  }
}
