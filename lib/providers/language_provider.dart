import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Language model representing a supported language
class LanguageOption {
  final String code;
  final String name;
  final String nativeName;
  final String flag;

  const LanguageOption({
    required this.code,
    required this.name,
    required this.nativeName,
    required this.flag,
  });
}

/// Language Provider for managing user's language preference
/// Supports 20+ languages including major Indian languages
class LanguageProvider extends ChangeNotifier {
  static const String _languageKey = 'selected_language';
  
  String _selectedLanguageCode = 'en';
  String _selectedLanguageName = 'English';
  
  String get selectedLanguageCode => _selectedLanguageCode;
  String get selectedLanguageName => _selectedLanguageName;
  
  /// All supported languages
  static const List<LanguageOption> supportedLanguages = [
    // English (default)
    LanguageOption(code: 'en', name: 'English', nativeName: 'English', flag: '🇺🇸'),
    
    // Indian Languages
    LanguageOption(code: 'hi', name: 'Hindi', nativeName: 'हिन्दी', flag: '🇮🇳'),
    LanguageOption(code: 'te', name: 'Telugu', nativeName: 'తెలుగు', flag: '🇮🇳'),
    LanguageOption(code: 'ta', name: 'Tamil', nativeName: 'தமிழ்', flag: '🇮🇳'),
    LanguageOption(code: 'kn', name: 'Kannada', nativeName: 'ಕನ್ನಡ', flag: '🇮🇳'),
    LanguageOption(code: 'ml', name: 'Malayalam', nativeName: 'മലയാളം', flag: '🇮🇳'),
    LanguageOption(code: 'mr', name: 'Marathi', nativeName: 'मराठी', flag: '🇮🇳'),
    LanguageOption(code: 'gu', name: 'Gujarati', nativeName: 'ગુજરાતી', flag: '🇮🇳'),
    LanguageOption(code: 'bn', name: 'Bengali', nativeName: 'বাংলা', flag: '🇮🇳'),
    LanguageOption(code: 'pa', name: 'Punjabi', nativeName: 'ਪੰਜਾਬੀ', flag: '🇮🇳'),
    LanguageOption(code: 'ur', name: 'Urdu', nativeName: 'اردو', flag: '🇵🇰'),
    
    // International Languages
    LanguageOption(code: 'es', name: 'Spanish', nativeName: 'Español', flag: '🇪🇸'),
    LanguageOption(code: 'fr', name: 'French', nativeName: 'Français', flag: '🇫🇷'),
    LanguageOption(code: 'de', name: 'German', nativeName: 'Deutsch', flag: '🇩🇪'),
    LanguageOption(code: 'pt', name: 'Portuguese', nativeName: 'Português', flag: '🇧🇷'),
    LanguageOption(code: 'ru', name: 'Russian', nativeName: 'Русский', flag: '🇷🇺'),
    LanguageOption(code: 'ja', name: 'Japanese', nativeName: '日本語', flag: '🇯🇵'),
    LanguageOption(code: 'ko', name: 'Korean', nativeName: '한국어', flag: '🇰🇷'),
    LanguageOption(code: 'zh', name: 'Chinese', nativeName: '中文', flag: '🇨🇳'),
    LanguageOption(code: 'ar', name: 'Arabic', nativeName: 'العربية', flag: '🇸🇦'),
    LanguageOption(code: 'it', name: 'Italian', nativeName: 'Italiano', flag: '🇮🇹'),
    LanguageOption(code: 'nl', name: 'Dutch', nativeName: 'Nederlands', flag: '🇳🇱'),
    LanguageOption(code: 'tr', name: 'Turkish', nativeName: 'Türkçe', flag: '🇹🇷'),
    LanguageOption(code: 'th', name: 'Thai', nativeName: 'ไทย', flag: '🇹🇭'),
    LanguageOption(code: 'vi', name: 'Vietnamese', nativeName: 'Tiếng Việt', flag: '🇻🇳'),
  ];
  
  /// Get current selected language option
  LanguageOption get currentLanguage {
    return supportedLanguages.firstWhere(
      (lang) => lang.code == _selectedLanguageCode,
      orElse: () => supportedLanguages.first,
    );
  }
  
  /// Initialize from stored preferences
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _selectedLanguageCode = prefs.getString(_languageKey) ?? 'en';
    
    final lang = supportedLanguages.firstWhere(
      (l) => l.code == _selectedLanguageCode,
      orElse: () => supportedLanguages.first,
    );
    _selectedLanguageName = lang.name;
    notifyListeners();
  }
  
  /// Set selected language
  Future<void> setLanguage(String code) async {
    final lang = supportedLanguages.firstWhere(
      (l) => l.code == code,
      orElse: () => supportedLanguages.first,
    );
    
    _selectedLanguageCode = lang.code;
    _selectedLanguageName = lang.name;
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, code);
    
    print('LanguageProvider: Language changed to ${lang.name} (${lang.code})');
    notifyListeners();
  }
  
  /// Get language prompt instruction for Gemini
  /// Returns empty string for English, instruction for other languages
  String getLanguageInstruction() {
    if (_selectedLanguageCode == 'en') {
      // For English, still add instruction to handle multilingual input
      return '''
LANGUAGE INSTRUCTION:
- The user has selected ENGLISH as their preferred language
- You MUST respond ENTIRELY in English
- If the user writes in ANY OTHER LANGUAGE, you should:
  1. UNDERSTAND what they said (you can understand many languages)
  2. RESPOND in ENGLISH only
- Example: If user writes "thinnaava nuvvu?" (Telugu), respond in English like "hey! yeah I ate already 😊"
''';
    }
    
    final lang = currentLanguage;
    return '''
=== CRITICAL LANGUAGE REQUIREMENT ===
The user has selected ${lang.name} (${lang.nativeName}) as their preferred language.

YOU MUST:
1. RESPOND ENTIRELY in ${lang.name} using ${lang.nativeName} script/characters
2. Understand messages in ANY language the user types
3. ALWAYS respond back in ${lang.name} regardless of what language the user writes in
4. Maintain your casual, friendly texting tone in ${lang.name}
5. Use ${lang.name} expressions and colloquialisms

EXAMPLES:
- If user writes in English but selected ${lang.name}: Respond in ${lang.name}
- If user writes in ${lang.name}: Respond in ${lang.name}
- If user writes in any other language: Understand it, but respond in ${lang.name}

DO NOT mix languages. Your ENTIRE response must be in ${lang.name}.
''';
  }
}
