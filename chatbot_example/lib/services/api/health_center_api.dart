// chatbot_example/lib/services/api/health_center_api.dart
import 'api_client.dart';
import 'package:flutter/foundation.dart';

class HealthCenterApi {
  final ApiClient _c;
  HealthCenterApi(this._c);

  Future<List<Map<String, dynamic>>> listAll({
    int limit = 200,
    int offset = 0,
    String? q,
  }) async {
    final r = await _c.get(
      '/api/health-centers',
      query: {
        'limit': limit, // ส่งเป็น int
        'offset': offset, // ส่งเป็น int
        if (q != null && q.isNotEmpty) 'q': q,
      },
    );

    final data = Map<String, dynamic>.from(r.data as Map);
    final items = (data['items'] as List?) ?? const [];

    final out = <Map<String, dynamic>>[];
    for (final e in items) {
      final m = Map<String, dynamic>.from(e as Map);

      // ✅ บังคับให้ id เป็น int เสมอ
      final rawId = m['id'];
      final intId = (rawId is int)
          ? rawId
          : (rawId is num)
          ? rawId.toInt()
          : int.tryParse(rawId?.toString() ?? '');

      out.add({
        'id': intId, // สำคัญ
        'name': m['name']?.toString() ?? '',
        'phone': m['phone']?.toString(),
        'fb_page': m['fb_page']?.toString(),
        'address': m['address']?.toString(),
        'created_at': m['created_at']?.toString(),
      });
    }

    // (optional) ตรวจชนิดสักตัวในโหมด debug
    assert(() {
      if (out.isNotEmpty) {
        debugPrint(
          '[HC.listAll] first.id=${out.first['id']} '
          '(${out.first['id']?.runtimeType})',
        );
      }
      return true;
    }());

    return out;
  }

  Future<Map<String, dynamic>> getOne(int id) async {
    final r = await _c.get('/api/health-centers/$id');
    final m = Map<String, dynamic>.from(r.data as Map);

    // ✅ normalize ให้ id เป็น int เช่นกัน
    final rawId = m['id'];
    final intId = (rawId is int)
        ? rawId
        : (rawId is num)
        ? rawId.toInt()
        : int.tryParse(rawId?.toString() ?? '');

    return {
      'id': intId,
      'name': m['name']?.toString() ?? '',
      'phone': m['phone']?.toString(),
      'fb_page': m['fb_page']?.toString(),
      'address': m['address']?.toString(),
      'created_at': m['created_at']?.toString(),
    };
  }
}
