import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_llm_client.dart';

class DeepSeekClient implements BaseLlmClient {
  final String apiKey;
  final String baseUrl;
  DeepSeekClient({
    required this.apiKey,
    this.baseUrl = 'https://api.deepseek.com',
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

      _lastMeta = LlmCallMeta(
        provider: 'deepseek',
        modelName: (data['model'] ?? model).toString(),
        latencyMs: sw.elapsedMilliseconds,
        answeredAt: answeredAt,
        extra: {
          'usage':
              data['usage'], // {prompt_tokens, completion_tokens, total_tokens}
          'temperature': temperature,
          'max_tokens': maxTokens,
        },
      );

      return (data['choices'][0]['message']['content'] as String).trim();
    }

    _lastMeta = LlmCallMeta(
      provider: 'deepseek',
      modelName: model,
      latencyMs: sw.elapsedMilliseconds,
      answeredAt: answeredAt,
      extra: {'http_status': res.statusCode, 'body': res.body},
    );

    throw Exception('DeepSeek error ${res.statusCode}: ${res.body}');
  }
}
