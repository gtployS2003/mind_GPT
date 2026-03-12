// lib/services/auth_service.dart
import 'dart:io';
import 'package:dio/dio.dart';
import '../models/auth_models.dart';
import 'api/api_client.dart';

class AuthService {
  final _dio = ApiClient.I.dio;

  Future<AuthResponse> signupWithProfile({
    required String username,
    required String password,
    required int age,
    required int genderId,
    File? avatarFile,
  }) async {
    try {
      Response res;
      if (avatarFile != null) {
        // มีไฟล์ -> ส่ง multipart/form-data
        final form = FormData.fromMap({
          'username': username,
          'password': password,
          'age': age,
          'gender_id': genderId,
          'avatar': await MultipartFile.fromFile(avatarFile.path),
        });
        res = await _dio.post('/api/auth/signup', data: form);
      } else {
        // ไม่มีไฟล์ -> ส่ง JSON ปกติ
        res = await _dio.post(
          '/api/auth/signup',
          data: {
            'username': username,
            'password': password,
            'age': age,
            'gender_id': genderId,
          },
        );
      }

      // แปลงผลลัพธ์
      final auth = AuthResponse.fromJson(res.data as Map<String, dynamic>);
      return auth; // ตั้ง token ภายนอกตามที่คุณทำอยู่แล้ว
    } on DioException catch (e) {
      final msg = e.response?.data is Map && e.response!.data['message'] != null
          ? e.response!.data['message'] as String
          : (e.message ?? 'Signup failed');
      throw Exception(msg);
    }
  }

  Future<AuthResponse> signup(String username, String password) async {
    try {
      final res = await _dio.post(
        '/api/auth/signup',
        data: {'username': username, 'password': password},
      );
      final auth = AuthResponse.fromJson(res.data as Map<String, dynamic>);
      ApiClient.I.setToken(auth.token);
      return auth;
    } on DioException catch (e) {
      throw Exception(e.response?.data?['message'] ?? 'Signup failed');
    }
  }

  Future<AuthResponse> login(String username, String password) async {
    try {
      final res = await _dio.post(
        '/api/auth/login',
        data: {'username': username, 'password': password},
      );
      final auth = AuthResponse.fromJson(res.data as Map<String, dynamic>);
      ApiClient.I.setToken(auth.token);
      return auth;
    } on DioException catch (e) {
      throw Exception(e.response?.data?['message'] ?? 'Login failed');
    }
  }
}
