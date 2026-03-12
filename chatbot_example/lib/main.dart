import 'package:flutter/material.dart';
import '/services/config/env.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Env.load();
  runApp(const App());
}
