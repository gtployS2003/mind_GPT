import 'package:dio/dio.dart';
import 'api_client.dart';

class ChatApi {
  final Dio _dio;
  ChatApi(String token) : _dio = ApiClient.I.dio {
    ApiClient.I.setToken(token);
  }

  // สร้างห้องสนทนา
  Future<Map<String, dynamic>> createConversation({
    String title = '',
    String model = '',
  }) async {
    final res = await _dio.post(
      '/api/conversations',
      data: {'title': title, 'model': model},
    );
    return res.data as Map<String, dynamic>;
  }

  Future<List<dynamic>> listConversations({int limit = 50}) async {
    final res = await _dio.get(
      '/api/conversations',
      queryParameters: {'limit': limit},
    );
    return res.data as List<dynamic>;
  }

  // ส่งข้อความเข้าไปในห้อง
  Future<Map<String, dynamic>> appendMessage({
    required String conversationId,
    required String role,
    required String content,
  }) async {
    final res = await _dio.post(
      '/api/conversations/$conversationId/messages',
      data: {'role': role, 'content': content},
    );
    return res.data as Map<String, dynamic>;
  }

  // โหลดข้อความของห้อง
  Future<List<dynamic>> listMessages(String conversationId) async {
    final res = await _dio.get('/api/conversations/$conversationId/messages');
    return (res.data['items'] as List<dynamic>);
  }

  Future<void> appendSummary({
    required String conversationId,
    required Map<String, Object> summary,
  }) async {}
}
