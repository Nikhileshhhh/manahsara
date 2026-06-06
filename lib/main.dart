import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'firebase_options.dart';
import 'config/theme.dart';
import 'providers/auth_provider.dart';
import 'providers/chat_provider.dart';
import 'providers/mood_provider.dart';
import 'providers/language_provider.dart';
import 'screens/welcome_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/auth/auth_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // CRITICAL: Load .env file FIRST
  // This ensures GEMINI_API_KEY is available before any service initialization
  try {
    await dotenv.load(fileName: ".env");
    print('main: .env loaded successfully');
    print('main: GEMINI_API_KEY present: ${dotenv.env['GEMINI_API_KEY'] != null}');
  } catch (e) {
    print('main: ERROR loading .env: $e');
    // Continue anyway - will fail fast in GeminiService
  }
  
  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  runApp(const ManahSaraApp());
}

/// ManahSara - Mental Health Monitoring & Support App
class ManahSaraApp extends StatefulWidget {
  const ManahSaraApp({super.key});

  @override
  State<ManahSaraApp> createState() => _ManahSaraAppState();
}

class _ManahSaraAppState extends State<ManahSaraApp> {
  bool _isInitialized = false;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
        ChangeNotifierProvider(create: (_) => MoodProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ],
      child: Consumer<AuthProvider>(
        builder: (context, auth, child) {
          // Initialize AuthProvider once
          if (!_isInitialized) {
            _isInitialized = true;
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              await context.read<AuthProvider>().initialize();
              await context.read<LanguageProvider>().initialize();
              print('ManahSaraApp: AuthProvider initialized, user = ${auth.user?.uid}');
            });
          }
          
          return MaterialApp(
            title: 'ManahSara',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            initialRoute: '/',
            routes: {
              '/': (context) => const WelcomeScreen(),
              '/splash': (context) => const SplashScreen(),
              '/auth': (context) => const AuthScreen(),
              '/login': (context) => const AuthScreen(),
              '/register': (context) => const AuthScreen(),
              '/home': (context) => const HomeScreen(),
            },
            onGenerateRoute: (settings) {
              // Handle any dynamic routes here
              return MaterialPageRoute(
                builder: (context) => const HomeScreen(),
              );
            },
          );
        },
      ),
    );
  }
}

