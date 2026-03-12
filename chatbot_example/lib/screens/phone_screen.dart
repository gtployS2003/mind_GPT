import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/emergency_contact.dart';
import '../services/api/phone_api.dart';

class PhoneScreen extends StatefulWidget {
  static const routeName = '/phone';
  final String token;
  final int userId; // เผื่ออนาคตอยากใช้
  const PhoneScreen({super.key, required this.token, required this.userId});

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  late PhoneApi _api;
  bool _loading = true;
  List<EmergencyContact> _items = [];

  @override
  void initState() {
    super.initState();
    _api = PhoneApi(widget.token);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await _api.list(country: 'TH');
      if (!mounted) return;
      setState(() => _items = data);
    } catch (e, st) {
      debugPrint('phone list error: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('โหลดเบอร์ฉุกเฉินไม่สำเร็จ: $e')));
    } finally {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final res = await showDialog<_ContactFormResult>(
      context: context,
      builder: (_) => const _ContactFormDialog(title: 'เพิ่มเบอร์ฉุกเฉิน'),
    );
    if (res == null) return;

    try {
      await _api.create(name: res.name, phone: res.phone, note: res.note);
      if (!mounted) return;
      await _load();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('เพิ่มเรียบร้อย')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เพิ่มไม่สำเร็จ: $e')));
    }
  }

  Future<void> _edit(EmergencyContact c) async {
    final res = await showDialog<_ContactFormResult>(
      context: context,
      builder: (_) => _ContactFormDialog(
        title: 'แก้ไข',
        initialName: c.name,
        initialPhone: c.phone,
      ),
    );
    if (res == null) return;
    try {
      await _api.update(c.id, name: res.name, phone: res.phone, note: res.note);
      if (!mounted) return;
      await _load();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('แก้ไขเรียบร้อย')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('แก้ไขไม่สำเร็จ: $e')));
    }
  }

  Future<void> _delete(EmergencyContact c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันการลบ'),
        content: Text('ต้องการลบ “${c.name}” ใช่ไหม?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ลบ', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await _api.remove(c.id);
      if (!mounted) return;
      await _load();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ลบเรียบร้อย')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('ลบไม่สำเร็จ: $e')));
    }
  }

  // เปิดโทรศัพท์
  Future<void> _call(String phone) async {
    // final uri = Uri.parse('tel:$phone');
    // if (await canLaunchUrl(uri)) {
    //   await launchUrl(uri);
    //   return;
    // }
    // ถ้ายังไม่ติดตั้ง url_launcher: คัดลอกเบอร์แทน
    await Clipboard.setData(ClipboardData(text: phone));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('คัดลอกเบอร์แล้ว')));
  }

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFFF2F2F2);
    const accentPink = Color(0xFFFB7677);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: bg,
        centerTitle: false,
        titleSpacing: 20,
        title: const Text(
          'เบอร์ฉุกเฉิน',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: Colors.black,
          ),
        ),
        foregroundColor: Colors.black,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _items.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 160),
                        Center(child: Text('ยังไม่มีข้อมูล')),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (ctx, i) {
                        final c = _items[i];
                        final isUser = c.source == 'user';
                        return _ContactCard(
                          contact: c,
                          onTap: () => _call(c.phone),
                          onEdit: isUser ? () => _edit(c) : null,
                          onDelete: isUser ? () => _delete(c) : null,
                        );
                      },
                    ),
            ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: accentPink,
        onPressed: _create,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  final EmergencyContact contact;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _ContactCard({
    required this.contact,
    required this.onTap,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final menuAvailable = onEdit != null || onDelete != null;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 20,
                backgroundColor: Color(0xFFEAEAEA),
                child: Icon(Icons.phone, color: Colors.black54),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.name,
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
                      contact.phone,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.black54,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              if (menuAvailable)
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'edit' && onEdit != null) onEdit!();
                    if (v == 'delete' && onDelete != null) onDelete!();
                  },
                  itemBuilder: (ctx) => [
                    if (onEdit != null)
                      const PopupMenuItem(value: 'edit', child: Text('แก้ไข')),
                    if (onDelete != null)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('ลบ', style: TextStyle(color: Colors.red)),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactFormResult {
  final String name;
  final String phone;
  final String? note;
  _ContactFormResult(this.name, this.phone, this.note);
}

class _ContactFormDialog extends StatefulWidget {
  final String title;
  final String? initialName;
  final String? initialPhone;
  final String? initialNote;

  const _ContactFormDialog({
    required this.title,
    this.initialName,
    this.initialPhone,
    this.initialNote,
  });

  @override
  State<_ContactFormDialog> createState() => _ContactFormDialogState();
}

class _ContactFormDialogState extends State<_ContactFormDialog> {
  final _form = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.initialName ?? '';
    _phoneCtrl.text = widget.initialPhone ?? '';
    _noteCtrl.text = widget.initialNote ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.of(context).pop(
      _ContactFormResult(
        _nameCtrl.text.trim(),
        _phoneCtrl.text.trim(),
        _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      ),
    );
  }

  @override
  @override
  Widget build(BuildContext context) {
    const accentPink = Color(0xFFFB7677);

    InputDecoration _input(String label) => InputDecoration(
      labelText: label,
      // สี label
      labelStyle: const TextStyle(color: Colors.black87),
      // เติมพื้นหลังกล่องข้อความให้ดูนุ่มตา
      filled: true,

      // เส้นขอบตอนปกติ
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: accentPink, width: 1.2),
      ),
      // เส้นขอบตอนโฟกัส
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: const BorderSide(color: accentPink, width: 1.8),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );

    return AlertDialog(
      title: Text(
        widget.title,
        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20),
      ),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameCtrl,
              cursorColor: accentPink,
              decoration: _input('ชื่อ'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'กรอกชื่อ' : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              cursorColor: accentPink,
              decoration: _input('เบอร์โทรศัพท์'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'กรอกเบอร์' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: accentPink, // สีตัวอักษรปุ่ม
          ),
          child: const Text('ยกเลิก'),
        ),
        TextButton(
          onPressed: _submit,
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: accentPink, // ปุ่มบันทึกเป็นสีหลัก
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text('บันทึก'),
        ),
      ],
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
  }
}
