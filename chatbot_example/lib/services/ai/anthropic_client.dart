import 'dart:convert';
import 'package:http/http.dart' as http;
import 'base_llm_client.dart';

class AnthropicClient implements BaseLlmClient {
  final String apiKey;
  final String baseUrl; // ปกติ: https://api.anthropic.com
  final String apiVersion; // ใช้ใน header: anthropic-version
  AnthropicClient({
    required this.apiKey,
    this.baseUrl = 'https://api.anthropic.com',
    this.apiVersion = '2023-06-01',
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
    final url = Uri.parse('$baseUrl/v1/messages');

    final res = await http
        .post(
          url,
          headers: {
            'x-api-key': apiKey,
            'anthropic-version': apiVersion,
            'content-type': 'application/json',
          },
          body: jsonEncode({
            'model': model,
            'max_tokens': maxTokens,
            'system': systemPrompt,
            'messages': [
              {'role': 'user', 'content': userMessage},
            ],
            'temperature': temperature,
          }),
        )
        .timeout(const Duration(seconds: 40));
    sw.stop();

    final answeredAt = DateTime.now();

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      // เก็บเมตาให้ตรง schema ใหม่
      _lastMeta = LlmCallMeta(
        provider: 'anthropic',
        modelName: (data['model'] ?? model).toString(),
        latencyMs: sw.elapsedMilliseconds,
        answeredAt: answeredAt,
        extra: {
          'usage': data['usage'], // ถ้ามี
          'temperature': temperature,
          'max_tokens': maxTokens,
        },
      );
      return (data['content'][0]['text'] as String).trim();
    }

    _lastMeta = LlmCallMeta(
      provider: 'anthropic',
      modelName: model,
      latencyMs: sw.elapsedMilliseconds,
      answeredAt: answeredAt,
      extra: {'http_status': res.statusCode, 'body': res.body},
    );

    throw Exception('Anthropic error ${res.statusCode}: ${res.body}');
  }
}
