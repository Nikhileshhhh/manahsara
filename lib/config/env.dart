import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Environment configuration for ManahSara
/// API keys are loaded from .env file at runtime via flutter_dotenv
/// 
/// CRITICAL: .env must be loaded in main() before any service uses Env
class Env {
  /// Gemini API Key - loaded from .env file
  /// Returns empty string if not configured
  static String get geminiApiKey {
    final key = dotenv.env['GEMINI_API_KEY'] ?? '';
    if (key.isEmpty) {
      print('Env: WARNING - GEMINI_API_KEY not found in .env!');
    }
    return key;
  }
  
  /// Check if API key is configured
  static bool get hasApiKey => geminiApiKey.isNotEmpty;

  /// Cloud Functions base URL (set after deployment)
  static const String cloudFunctionBaseUrl = String.fromEnvironment(
    'CLOUD_FUNCTION_URL',
    defaultValue: '',
  );

  /// App configuration
  static const String appName = 'ManahSara';
  static const String appTagline = 'Your Mental Health Companion';
  
  // ===== PROACTIVE MESSAGING CONFIGURATION =====
  
  /// Proactive messaging intervals (in hours)
  static const int inactivityCheckHours = 24;
  static const int inactivityMaxHours = 72;
  static const int morningCheckHour = 8;
  static const int eveningCheckHour = 20;
  
  /// Quiet hours configuration (default: 10 PM - 8 AM)
  static const int defaultQuietHoursStart = 22;
  static const int defaultQuietHoursEnd = 8;
  
  /// Rate limiting configuration
  static const int maxProactivePerTwoDays = 1;
  static const int maxEmotionalSupportPerWeek = 2;
  
  /// Emotion dip detection
  static const int emotionDipThreshold = 3; // Low-score entries
  static const int emotionDipWindowDays = 7;
  
  /// Random trigger probability (5% per eligible day)
  static const double randomTriggerProbability = 0.05;
  
  /// Preferred delivery windows (local time)
  static const int morningWindowStart = 8;
  static const int morningWindowEnd = 10;
  static const int eveningWindowStart = 17;
  static const int eveningWindowEnd = 21;
  
  /// Follow-up timing
  static const int moodFollowUpMinHours = 4;
  static const int moodFollowUpMaxHours = 8;
  static const int emotionDipFollowUpHours = 24;
}
