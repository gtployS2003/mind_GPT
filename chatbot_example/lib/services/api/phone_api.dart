import 'package:dio/dio.dart';
import 'api_client.dart';
import '../../models/emergency_contact.dart';

class PhoneApi {
  final Dio _dio;

  // เหมือน ChatApi: ใช้ singleton + setToken
  PhoneApi(String token) : _dio = ApiClient.I.dio {
    ApiClient.I.setToken(token);
  }

  Future<List<EmergencyContact>> list({String country = 'TH'}) async {
    final res = await _dio.get(
      '/api/phone',
      queryParameters: {'country': country},
    );
    final items = (res.data['items'] as List).cast<Map<String, dynamic>>();
    return items.map(EmergencyContact.fromJson).toList();
  }

  Future<EmergencyContact> create({
    required String name,
    required String phone,
    String? note,
  }) async {
    final res = await _dio.post(
      '/api/phone',
      data: {'name': name, 'phone': phone, 'note': note},
    );
    final map = (res.data as Map<String, dynamic>)
      ..putIfAbsent('source', () => 'user');
    return EmergencyContact.fromJson(map);
  }

  Future<EmergencyContact> update(
    int id, {
    String? name,
    String? phone,
    String? note,
  }) async {
    final res = await _dio.put(
      '/api/phone/$id',
      data: {'name': name, 'phone': phone, 'note': note},
    );
    final map = (res.data as Map<String, dynamic>)
      ..putIfAbsent('source', () => 'user');
    return EmergencyContact.fromJson(map);
  }

  Future<void> remove(int id) async {
    await _dio.delete('/api/phone/$id');
  }
}
