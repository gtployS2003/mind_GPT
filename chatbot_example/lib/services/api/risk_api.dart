// chatbot_example/lib/services/api/risk_api.dart
import 'dart:convert';
import 'package:dio/dio.dart';
import '../api/api_client.dart';

class RiskStatus {
  final bool needsAssessment;
  final DateTime? lastUpdated;
  final int? daysSinceLastAssessment;

  RiskStatus({
    required this.needsAssessment,
    this.lastUpdated,
    this.daysSinceLastAssessment,
  });

  factory RiskStatus.fromJson(Map<String, dynamic> json) {
    return RiskStatus(
      needsAssessment: json['needsAssessment'] as bool,
      lastUpdated: json['lastUpdated'] != null && json['lastUpdated'] != ''
          ? DateTime.parse(json['lastUpdated'])
          : null,
      daysSinceLastAssessment: json['daysSinceLastAssessment'] == null
          ? null
          : (json['daysSinceLastAssessment'] as num).toInt(),
    );
  }
}

class RiskApi {
  final Dio _dio = ApiClient.I.dio; // ✅ ใช้ singleton ที่คุณมีอยู่แล้ว

  Future<RiskStatus> fetchStatus({int? userId}) async {
    final String path = (userId == null || userId < 0)
        ? '/api/risk/status'
        : '/api/risk/status/$userId';

    try {
      final response = await _dio.get(path);

      if (response.statusCode == 200) {
        final data = response.data is Map<String, dynamic>
            ? response.data as Map<String, dynamic>
            : jsonDecode(response.data as String) as Map<String, dynamic>;
        return RiskStatus.fromJson(data);
      } else if (response.statusCode == 401) {
        throw Exception('Unauthorized: invalid/expired token');
      } else {
        throw Exception(
          'Failed to fetch risk status: ${response.statusCode} ${response.statusMessage}',
        );
      }
    } on DioException catch (e) {
      throw Exception('Dio error: ${e.message}');
    }
  }
}
