import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_screen.dart';
import '../widgets/primary_button.dart';
import '../services/lookup_service.dart';
import '../models/gender.dart';
import '../services/auth_service.dart';
import '../services/api/api_client.dart';

class CreateProfileScreen extends StatefulWidget {
  static const routeName = '/create-profile';
  const CreateProfileScreen({super.key});

  @override
  State<CreateProfileScreen> createState() => _CreateProfileScreenState();
}

class _CreateProfileScreenState extends State<CreateProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _ageCtrl = TextEditingController();

  late String _username;
  String _password = ''; // ต้องมีเพื่อ signup (INSERT)

  Uint8List? _avatarBytes; // preview
  XFile? _picked; // ไฟล์จริง

  bool _isSaving = false;

  bool _loadingGenders = true;
  List<Gender> _genders = [];
  int? _genderId;

  @override
  void initState() {
    super.initState();
    _fetchGenders();
  }

  Future<void> _fetchGenders() async {
    try {
      final items = await LookupService().getGenders();
      setState(() {
        _genders = items;
        _loadingGenders = false;
      });
    } catch (e) {
      setState(() => _loadingGenders = false);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('โหลดรายการเพศไม่สำเร็จ: $e')));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      _username = (args['username'] as String?) ?? 'Username';
      _password = (args['password'] as String?) ?? '';
    } else if (args is String) {
      // เผื่อถูกเรียกมาผิด flow (จาก login เดิม)
      _username = args;
      _password = '';
    } else {
      _username = 'Username';
      _password = '';
    }
  }

  @override
  void dispose() {
    _ageCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color.fromRGBO(242, 242, 242, 1),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo),
              title: const Text('เลือกจากแกลเลอรี'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 600,
      maxHeight: 600,
      imageQuality: 85,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    setState(() {
      _picked = file;
      _avatarBytes = bytes;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSaving) return;

    // กันกรณีถูกเรียกมาผิด flow (ไม่มี password)
    if (_password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('เกิดข้อผิดพลาด: ไม่มีรหัสผ่านจากขั้นสมัคร'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final auth = AuthService();

      // สมัคร + โปรไฟล์ (INSERT users ทีเดียว; รูป "ไม่บังคับ")
      final authRes = await auth.signupWithProfile(
        username: _username,
        password: _password,
        age: int.parse(_ageCtrl.text),
        genderId: _genderId!, // ผ่าน validator มาแล้ว ไม่ null
        avatarFile: _picked != null ? File(_picked!.path) : null,
      );

      // ตั้ง token ให้ dio และเก็บไว้ใช้ต่อ
      ApiClient.I.setToken(authRes.token);
      final sp = await SharedPreferences.getInstance();
      await sp.setString('token', authRes.token);
      await sp.setInt('userId', authRes.user.id);

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('สร้างบัญชีสำเร็จ')));

      Navigator.pushNamedAndRemoveUntil(
        context,
        HomeScreen.routeName,
        (route) => false,
        arguments: {'username': _username}, // ส่งชื่อไว้โชว์หัวข้อได้
      );
    } on DioException catch (e) {
      final msg =
          e.response?.data?['message'] ?? e.message ?? 'บันทึกไม่สำเร็จ';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const double blueHeight = 150;
    const double avatarRadius = 44;
    const double headerHeight = 240;

    final header = SizedBox(
      height: headerHeight,
      width: double.infinity,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(height: blueHeight, color: const Color(0xFFAEC4FF)),
          Positioned(
            top: blueHeight,
            left: 0,
            right: 0,
            child: Container(
              height: 120,
              decoration: const BoxDecoration(
                color: Color.fromRGBO(242, 242, 242, 1),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
            ),
          ),
          Positioned(
            top: blueHeight - avatarRadius,
            left: 0,
            right: 0,
            child: Column(
              children: [
                Stack(
                  children: [
                    CircleAvatar(
                      radius: avatarRadius,
                      backgroundColor: const Color.fromRGBO(242, 242, 242, 1),
                      child: ClipOval(
                        child: _avatarBytes == null
                            ? const Icon(
                                Icons.person,
                                size: 46,
                                color: Colors.grey,
                              )
                            : Image.memory(
                                _avatarBytes!,
                                width: 88,
                                height: 88,
                                fit: BoxFit.cover,
                              ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: InkWell(
                        onTap: _pickImage,
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFAEC4FF),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  _username,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 50,
                  vertical: 60,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      _loadingGenders
                          ? const LinearProgressIndicator()
                          : DropdownButtonFormField<int>(
                              decoration: const InputDecoration(
                                labelText: 'เพศ',
                                hintText: 'เลือกเพศ',
                              ),
                              value: _genderId,
                              items: _genders
                                  .map(
                                    (g) => DropdownMenuItem<int>(
                                      value: g.id,
                                      child: Text(g.label),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) => setState(() => _genderId = v),
                              validator: (v) => v == null ? 'เลือกเพศ' : null,
                            ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _ageCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'อายุ',
                          hintText: 'กรอกอายุ',
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'กรอกอายุ';
                          final n = int.tryParse(v);
                          if (n == null || n < 0 || n > 120)
                            return 'อายุไม่ถูกต้อง';
                          return null;
                        },
                      ),
                      const SizedBox(height: 24),
                      _isSaving
                          ? const CircularProgressIndicator()
                          : PrimaryButton(text: 'บันทึก', onPressed: _save),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
