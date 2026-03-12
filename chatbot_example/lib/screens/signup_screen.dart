import 'package:flutter/material.dart';
import '../widgets/app_logo.dart';
import '../widgets/primary_button.dart';
import '../widgets/input_fields.dart';
import 'create_profile_screen.dart';

class SignUpScreen extends StatefulWidget {
  static const routeName = '/signup';
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameCtrl = TextEditingController();
  final _pwdCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _showPwd = false;
  bool _showConfirm = false;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _pwdCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    // ส่ง username + password ไปให้ CreateProfileScreen
    Navigator.pushReplacementNamed(
      context,
      CreateProfileScreen.routeName,
      arguments: {
        'username': _usernameCtrl.text.trim(),
        'password': _pwdCtrl.text,
      },
    );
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
                            controller: _pwdCtrl,
                            obscureText: !_showPwd,
                            validator: (v) => (v == null || v.length < 6)
                                ? 'อย่างน้อย 6 ตัวอักษร'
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
                      const SizedBox(height: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Confirm Password',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _confirmCtrl,
                            obscureText: !_showConfirm,
                            validator: (v) =>
                                v != _pwdCtrl.text ? 'รหัสผ่านไม่ตรงกัน' : null,
                            decoration: InputDecoration(
                              hintText: 'Confirm Password',
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _showConfirm
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                ),
                                onPressed: () => setState(
                                  () => _showConfirm = !_showConfirm,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      PrimaryButton(text: 'สมัครสมาชิก', onPressed: _submit),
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
