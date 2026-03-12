import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import '../widgets/app_logo.dart';
import '../widgets/primary_button.dart';
import '../widgets/input_fields.dart';
import 'home_screen.dart';
import 'signup_screen.dart';
import '../services/auth_service.dart'; // <-- เรียก API login จริง
import '../services/api/api_client.dart';

class LoginScreen extends StatefulWidget {
  static const routeName = '/login';
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _showPwd = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isLoading) return;

    setState(() => _isLoading = true);
    try {
      final auth = AuthService();
      final authRes = await auth.login(
        _usernameCtrl.text.trim(),
        _passwordCtrl.text,
      );

      // ตั้ง Authorization header ให้ dio ใช้กับ request ต่อ ๆ ไป
      ApiClient.I.setToken(authRes.token);

      // เก็บไว้ใช้ภายหลัง
      final sp = await SharedPreferences.getInstance();
      await sp.setString('token', authRes.token);
      await sp.setInt('userId', authRes.user.id);

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('เข้าสู่ระบบสำเร็จ')));

      Navigator.pushNamedAndRemoveUntil(
        context,
        HomeScreen.routeName,
        (route) => false,
        arguments: {
          'username': authRes.user.username,
          'token': authRes.token,
          'userId': authRes.user.id,
        },
      );
    } on DioException catch (e) {
      final msg = e.response?.data is Map && e.response!.data['message'] != null
          ? e.response!.data['message'] as String
          : (e.message ?? 'เข้าสู่ระบบไม่สำเร็จ');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เข้าสู่ระบบไม่สำเร็จ: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 50, vertical: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 16),
                const AppLogo(size: 120),
                const SizedBox(height: 50),
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      LabeledField(
                        label: 'Username',
                        hint: 'Enter Username',
                        controller: _usernameCtrl,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'กรอก username'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Password',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _passwordCtrl,
                            obscureText: !_showPwd,
                            validator: (v) => (v == null || v.length < 6)
                                ? 'รหัสผ่านอย่างน้อย 6 ตัวอักษร'
                                : null,
                            decoration: InputDecoration(
                              hintText: 'Enter Password',
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _showPwd
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                ),
                                onPressed: () =>
                                    setState(() => _showPwd = !_showPwd),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // ปุ่ม + สถานะโหลด
                      if (_isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: CircularProgressIndicator(),
                        )
                      else
                        PrimaryButton(text: 'เข้าสู่ระบบ', onPressed: _submit),

                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => Navigator.pushNamed(
                          context,
                          SignUpScreen.routeName,
                        ),
                        child: const Text('สมัครสมาชิก'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
