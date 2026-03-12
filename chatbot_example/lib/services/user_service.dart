// chatbot_example/lib/services/user_service.dart
import 'dart:io';
import 'package:dio/dio.dart';
import 'api/api_client.dart';

/// DTO เบา ๆ สำหรับผู้ใช้ปัจจุบัน
class CurrentUser {
  final int id;
  final String? name;
  final String? email;
  final String? avatarUrl;

  CurrentUser({required this.id, this.name, this.email, this.avatarUrl});

  factory CurrentUser.fromJson(Map<String, dynamic> j) {
    // รองรับได้หลายคีย์: id | user_id | uid
    final rawId = j['id'] ?? j['user_id'] ?? j['uid'];
    final id = rawId is int ? rawId : int.tryParse('$rawId') ?? -1;

    return CurrentUser(
      id: id,
      name: j['name'] ?? j['display_name'] ?? j['username'],
      email: j['email'],
      avatarUrl: j['avatar_url'] ?? j['avatarUrl'],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    if (name != null) 'name': name,
    if (email != null) 'email': email,
    if (avatarUrl != null) 'avatar_url': avatarUrl,
  };
}

/// ใช้แบบ singleton: เรียก UserService.I หรือ UserService.instance()
class UserService {
  // ✅ ให้เรียกได้แบบ UserService.I
  static final UserService I = UserService._();

  // ยังรองรับ instance() ตามที่คุณมีเดิม
  UserService._();
  static final UserService _inst = I;
  factory UserService.instance() => _inst;

  final Dio _dio = ApiClient.I.dio;

  /// ดึงผู้ใช้ปัจจุบันจาก /api/users/me
  /// ถ้า backend คุณใช้ path อื่น เช่น /api/auth/me ให้แก้ตรงนี้
  Future<CurrentUser> getCurrentUser() async {
    final res = await _dio.get('/api/users/me');
    final data = Map<String, dynamic>.from(res.data as Map);
    return CurrentUser.fromJson(data);
  }

  /// ดึงโปรไฟล์ตัวเองแบบ Map (สำรองไว้ ถ้าจำเป็น)
  Future<Map<String, dynamic>?> getMe() async {
    final res = await _dio.get('/api/users/me');
    if (res.data is Map<String, dynamic>) {
      return res.data as Map<String, dynamic>;
    }
    return null;
  }

  /// อัปเดตโปรไฟล์ (age, gender_id) → PATCH /api/users/me
  Future<Map<String, dynamic>?> updateProfile({int? age, int? genderId}) async {
    final body = <String, dynamic>{};
    if (age != null) body['age'] = age;
    if (genderId != null) body['gender_id'] = genderId;

    final res = await _dio.patch('/api/users/me', data: body);
    return (res.data is Map<String, dynamic>)
        ? res.data as Map<String, dynamic>
        : null;
  }

  /// อัปโหลดรูป avatar → POST /api/users/me/avatar (multipart)
  /// คืนค่าเป็น URL ที่ backend เซฟไว้ (avatar_url)
  Future<String> uploadAvatar(File file) async {
    final form = FormData.fromMap({
      'avatar': await MultipartFile.fromFile(file.path),
    });

    final res = await _dio.post(
      '/api/users/me/avatar',
      data: form,
      // Dio จะตั้ง Content-Type เป็น multipart/form-data อัตโนมัติเมื่อใช้ FormData
    );

    final data = res.data;
    if (data is Map<String, dynamic>) {
      return (data['avatar_url'] as String?) ??
          (data['avatarUrl'] as String?) ??
          '';
    }
    return '';
  }
}
