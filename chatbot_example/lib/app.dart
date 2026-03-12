import 'package:flutter/material.dart';

// theme
import 'theme/app_theme.dart';

// screens
import 'screens/welcome_screen.dart';
import 'screens/login_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/home_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/chat_history_screen.dart';
import 'screens/phone_screen.dart';
import 'screens/notification_screen.dart';
import 'screens/setting_screen.dart';
import 'screens/create_profile_screen.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Chatbot',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      initialRoute: WelcomeScreen.routeName,
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case WelcomeScreen.routeName:
            return MaterialPageRoute(builder: (_) => const WelcomeScreen());
          case LoginScreen.routeName:
            return MaterialPageRoute(builder: (_) => const LoginScreen());
          case SignUpScreen.routeName:
            return MaterialPageRoute(builder: (_) => const SignUpScreen());
          case CreateProfileScreen.routeName:
            return MaterialPageRoute(
              builder: (_) => const CreateProfileScreen(),
            );
          case HomeScreen.routeName:
            final args =
                (settings.arguments ?? const {}) as Map<String, dynamic>;
            return MaterialPageRoute(
              builder: (_) => const HomeScreen(),
              settings: settings,
            );
          case ChatHistoryScreen.routeName:
            {
              final args =
                  (settings.arguments ?? const {}) as Map<String, dynamic>;
              return MaterialPageRoute(
                builder: (_) => ChatHistoryScreen(
                  token: args['token'] as String, // ✅ ต้องมี
                  userId: args['userId'] as int,
                ),
              );
            }
          case ChatScreen.routeName:
            {
              final args =
                  (settings.arguments ?? const {}) as Map<String, dynamic>;
              return MaterialPageRoute(
                builder: (_) => ChatScreen(
                  token: args['token'] as String, // ✅ ต้องมี
                  userId: args['userId'] as int,
                  conversationId:
                      args['conversationId']
                          as String?, // จากผล createConversation
                ),
              );
            }
          case PhoneScreen.routeName:
            {
              final args =
                  (settings.arguments ?? const {}) as Map<String, dynamic>;
              return MaterialPageRoute(
                builder: (_) => PhoneScreen(
                  token: args['token'] as String, // ✅ ต้องมี
                  userId: args['userId'] as int,
                ),
              );
            }
          default:
            return null;
        }
      },
    );
  }
}
