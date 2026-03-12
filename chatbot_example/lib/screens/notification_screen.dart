import 'package:flutter/material.dart';
import '../services/api/api_client.dart';
import '../services/api/referral_api.dart';
import '../services/user_service.dart';
import '../models/referral_models.dart';
import '../theme/app_theme.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  late final ReferralApi _api;
  List<CaseReferral> _all = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _api = ReferralApi(ApiClient.I); // ← สำคัญ: เวอร์ชันของคุณต้องรับ ApiClient
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await UserService.I.getCurrentUser();
      final uid = user.id;
      final all = await _api.listByUser(uid, limit: 200);

      setState(() {
        _all = all;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ===== Helpers =====
  String statusTh(String s) {
    switch (s) {
      case 'in_progress':
        return 'กำลังดำเนินการ';
      case 'acknowledged':
        return 'รับทราบแล้ว';
      case 'contacted':
        return 'ติดต่อแล้ว';
      case 'closed':
        return 'ปิดเคส';
      case 'pending':
      default:
        return 'รอดำเนินการ';
    }
  }

  Color statusColor(String s) {
    switch (s) {
      case 'pending':
        return Colors.grey;
      case 'in_progress':
        return Colors.indigo;
      case 'acknowledged':
        return Colors.blue;
      case 'contacted':
        return Colors.orange;
      case 'closed':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Widget _statusChip(String status) {
    final label = statusTh(status);
    final color = statusColor(status).withOpacity(0.15);
    return Chip(
      label: Text(label),
      backgroundColor: color,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600),
    );
  }

  Widget _emptyState(
    String title, {
    String? subtitle,
    IconData icon = Icons.notifications_none,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).hintColor),
            ),
          ],
        ],
      ),
    );
  }

  // ===== UI =====
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(
          elevation: 0,
          backgroundColor: AppTheme.bg,
          centerTitle: false,
          titleSpacing: 20,
          title: const Text(
            'ประวัติการแจ้งเตือน',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: Colors.black,
            ),
          ),
          foregroundColor: Colors.black,
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _emptyState(
                'เกิดข้อผิดพลาด',
                subtitle: _error,
                icon: Icons.error_outline,
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: AppTheme.bg,
        centerTitle: false,
        titleSpacing: 20,
        title: const Text(
          'ประวัติการแจ้งเตือน',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: Colors.black,
          ),
        ),
        foregroundColor: Colors.black,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ===== ประวัติทั้งหมด =====
            if (_all.isEmpty) _emptyState('ยังไม่มีประวัติแจ้งเตือน'),
            ..._all.map(
              (r) => Padding(
                padding: const EdgeInsets.only(
                  bottom: 12,
                ), // 🔹 ระยะห่างใต้การ์ด
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      // TODO: ไปหน้า detail ถ้ามี
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: const Color(0xFFEAEAEA),
                            child: Text(
                              (r.healthCenterName ?? 'ศูนย์')[0],
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.healthCenterName ?? 'ศูนย์ไม่ระบุ',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                    color: Colors.black,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${_fmtDateTime(r.createdAt)}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: Colors.black54,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _statusChip(r.status),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtDateTime(DateTime dt) {
    // แปลงเป็น local แล้วฟอร์แมตย่อ ๆ
    final d = dt.toLocal();
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '$y-$m-$day $hh:$mm';
  }
}
