import 'package:flutter/material.dart';

class AppLogo extends StatelessWidget {
  final double size;
  final double gap;
  final TextStyle? textStyle;
  const AppLogo({super.key, this.size = 120, this.gap = 12, this.textStyle});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Expanded(
          child: Image.asset(
            'assets/images/mind_GPT.png',
            width: 160,
            height: 160,
            fit: BoxFit.contain,
          ),
        ),
      ],
    );
  }
}
