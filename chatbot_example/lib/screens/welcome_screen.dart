import 'package:flutter/material.dart';
import '../widgets/app_logo.dart';
import '../widgets/primary_button.dart';
import 'login_screen.dart';

class WelcomeScreen extends StatelessWidget {
  static const routeName = '/welcome';
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 50),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const AppLogo(size: 160),
                const SizedBox(height: 50),
                PrimaryButton(
                  text: 'เริ่มต้นใช้งาน',
                  onPressed: () =>
                      Navigator.pushNamed(context, LoginScreen.routeName),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
