import 'dart:math';

/// Language Style Agent
/// Detects romanized language style and provides mirroring instructions
/// 
/// Supports:
/// - Romanized Telugu (e.g., "endhi ra", "thinnaava", "ledu")
/// - Romanized Hindi (e.g., "kya hua", "batao yaar", "thik hai")
/// - Romanized Tamil (e.g., "enna da", "seri", "poiduchu")
/// - Mixed (English + Romanized)
/// - English
/// 
/// Returns language-specific prompts for Gemini to mirror the user's style
class LanguageStyleAgent {
  final Random _random = Random();
  
  // Persisted language style across messages
  LanguageStyle? _detectedStyle;
  int _styleConfidence = 0;
  
  // Telugu vocabulary patterns (romanized)
  static const List<String> teluguPatterns = [
    // Common words
    'ra', 'le', 'na', 'nenu', 'nuvvu', 'meeru', 'nee', 'naku', 'niku',
    'undi', 'ledu', 'undi', 'undhi', 'ayindi', 'avutundi',
    // Pronouns and particles
    'em', 'emo', 'enti', 'entha', 'evaru', 'ekkada', 'ela', 'elaa', 'enduku',
    // Questions
    'endhi', 'enti', 'ela', 'elaa', 'enduku', 'ekkada', 'evaru',
    // Verb conjugations (EXPANDED)
    'chesthunnaav', 'chesthunnav', 'chesthunna', 'chestha', 'chestunna', 'chesav', 'chesaav',
    'thinnaava', 'thinna', 'thintunna', 'thintunnav', 'thintunnaav',
    'vachav', 'vachava', 'vasthunna', 'vasthunnav', 'vasthunnaav', 'velthunna', 'veltunna', 'veltunnav',
    'chusthunna', 'chusthunnav', 'chusav', 'chusaav', 'choosthunna',
    'cheppandi', 'cheppu', 'cheppara', 'cheppav', 'cheppaav',
    'vinnaava', 'vinanu', 'vintunna', 'vintunnav',
    'pothunna', 'pothunnav', 'velthunna', 'veltunnav',
    'unnav', 'unnaav', 'unnava', 'unna', 'unnaru',
    // Adjectives/Adverbs
    'chala', 'konchem', 'bagundi', 'bagundu', 'baledhu', 'bagaledu',
    // Affirmations
    'avunu', 'avnu', 'ledhu', 'kadu', 'kaadu', 'sare', 'sarey', 'ok', 'okay',
    // Fillers
    'enti', 'emo', 'antey', 'ante', 'mari', 'inka', 'appudu', 'ipudu', 'alaa', 'ilaa',
    // Relationships
    'bro', 'anna', 'akka', 'thalli', 'ra', 'rey', 'ayya', 'mama', 'babai',
    // Expressions
    'ayyo', 'abba', 'chi', 'shhh', 'orey', 'ore', 'arey', 'arre',
    // Common phrases
    'baaga', 'baga', 'manchi', 'kastam', 'ishtam', 'nachindi',
  ];
  
  // Hindi vocabulary patterns (romanized)
  static const List<String> hindiPatterns = [
    // Common words
    'kya', 'hai', 'hain', 'nahi', 'nhi', 'mujhe', 'mera', 'tera', 'tumhara',
    'kaise', 'kyun', 'kyu', 'kahan', 'kab',
    // Affirmations
    'haan', 'han', 'nahi', 'theek', 'thik', 'accha', 'acha',
    // Verbs
    'karo', 'karta', 'karti', 'kiya', 'batao', 'bata', 'bolo', 'bol',
    'dekho', 'suno', 'jao', 'aao', 'khao', 'piyo',
    // Fillers
    'yaar', 'bhai', 'dost', 'bro', 'matlab', 'actually', 'basically',
    // Adjectives
    'bohot', 'bahut', 'bilkul', 'ekdum', 'thoda', 'zyada',
    // Time
    'abhi', 'baad', 'pehle', 'kal', 'aaj', 'parso',
    // Pronouns
    'mein', 'main', 'maine', 'hum', 'tum', 'aap', 'woh', 'yeh', 'ye',
    // Expressions
    'arre', 'oye', 'chal', 'chalo', 'rehne', 'jaane',
  ];
  
  // Tamil vocabulary patterns (romanized)
  static const List<String> tamilPatterns = [
    // Common words
    'enna', 'epdi', 'yaar', 'naan', 'nee', 'ungal', 'avan', 'aval',
    // Affirmations
    'seri', 'serigaa', 'illa', 'aama', 'aamaa',
    // Verbs
    'iruku', 'irukku', 'poiduchu', 'vaa', 'po', 'poren', 'varen',
    'sapten', 'paarunga', 'sollunga', 'kelunga',
    // Fillers
    'da', 'di', 'machi', 'mapla', 'thala',
    // Adjectives
    'nalla', 'perusa', 'sirusa', 'konjam',
    // Expressions
    'aiyo', 'aiyayo', 'dei', 'dey',
  ];
  
  /// Analyze user message and detect language style
  LanguageStyleResult analyze(String message) {
    final lowered = message.toLowerCase();
    final words = lowered.split(RegExp(r'[\s,!?.]+'));
    
    int teluguScore = 0;
    int hindiScore = 0;
    int tamilScore = 0;
    int englishScore = 0;
    
    // Score words
    for (final word in words) {
      if (word.isEmpty) continue;
      
      if (teluguPatterns.contains(word)) {
        teluguScore += 2;
      }
      if (hindiPatterns.contains(word)) {
        hindiScore += 2;
      }
      if (tamilPatterns.contains(word)) {
        tamilScore += 2;
      }
      
      // Check for English common words
      if (_isCommonEnglishWord(word)) {
        englishScore += 1;
      }
    }
    
    // Check for Telugu-specific sentence endings
    if (lowered.endsWith('ra') || lowered.endsWith('le') || 
        lowered.endsWith('na') || lowered.endsWith('andi')) {
      teluguScore += 3;
    }
    
    // Check for Hindi-specific patterns
    if (lowered.endsWith('yaar') || lowered.endsWith('bhai') ||
        lowered.contains(' hai ') || lowered.contains(' nahi ')) {
      hindiScore += 3;
    }
    
    // Check for Tamil-specific patterns
    if (lowered.endsWith('da') || lowered.endsWith('di') ||
        lowered.contains(' illa ') || lowered.contains(' iruku ')) {
      tamilScore += 3;
    }
    
    // Determine style
    LanguageStyle detectedStyle;
    int maxScore = [teluguScore, hindiScore, tamilScore, englishScore].reduce((a, b) => a > b ? a : b);
    
    if (maxScore == 0 || englishScore > maxScore) {
      detectedStyle = LanguageStyle.english;
    } else if (teluguScore == maxScore && teluguScore >= 2) {
      if (englishScore > 0 && englishScore >= teluguScore / 2) {
        detectedStyle = LanguageStyle.mixedTelugu;
      } else {
        detectedStyle = LanguageStyle.romanizedTelugu;
      }
    } else if (hindiScore == maxScore && hindiScore >= 2) {
      if (englishScore > 0 && englishScore >= hindiScore / 2) {
        detectedStyle = LanguageStyle.mixedHindi;
      } else {
        detectedStyle = LanguageStyle.romanizedHindi;
      }
    } else if (tamilScore == maxScore && tamilScore >= 2) {
      if (englishScore > 0 && englishScore >= tamilScore / 2) {
        detectedStyle = LanguageStyle.mixedTamil;
      } else {
        detectedStyle = LanguageStyle.romanizedTamil;
      }
    } else {
      detectedStyle = LanguageStyle.english;
    }
    
    // Update persisted style with confidence
    if (detectedStyle != LanguageStyle.english) {
      if (_detectedStyle == detectedStyle) {
        _styleConfidence = (_styleConfidence + 1).clamp(0, 5);
      } else {
        _detectedStyle = detectedStyle;
        _styleConfidence = 1;
      }
    } else if (_styleConfidence > 0 && _detectedStyle != null) {
      // User might still be in same language, just used English words
      // Don't reset immediately
      _styleConfidence--;
      if (_styleConfidence > 0) {
        detectedStyle = _detectedStyle!;
      }
    }
    
    print('LanguageStyleAgent: Detected $detectedStyle (Telugu: $teluguScore, Hindi: $hindiScore, Tamil: $tamilScore, English: $englishScore)');
    
    return LanguageStyleResult(
      style: detectedStyle,
      confidence: maxScore.toDouble() / 10,
      shouldSplitMessages: _shouldSplitMessages(),
    );
  }
  
  /// Check if word is common English
  bool _isCommonEnglishWord(String word) {
    const commonEnglish = [
      'i', 'me', 'my', 'you', 'your', 'we', 'us', 'they', 'them',
      'is', 'are', 'was', 'were', 'be', 'been', 'being',
      'have', 'has', 'had', 'do', 'does', 'did',
      'the', 'a', 'an', 'this', 'that', 'these', 'those',
      'what', 'why', 'how', 'when', 'where', 'who',
      'and', 'but', 'or', 'not', 'if', 'so', 'too',
      'very', 'really', 'just', 'now', 'here', 'there',
      'good', 'bad', 'nice', 'great', 'fine', 'ok', 'okay',
      'yes', 'no', 'maybe', 'sure', 'please', 'thanks',
      'like', 'love', 'hate', 'want', 'need', 'think', 'feel',
      'know', 'see', 'go', 'come', 'get', 'make', 'take',
      'today', 'tomorrow', 'yesterday', 'morning', 'night',
    ];
    return commonEnglish.contains(word);
  }
  
  /// Probabilistic message splitting (60% split, 40% single)
  bool _shouldSplitMessages() {
    return _random.nextDouble() < 0.6;
  }
  
  /// Get Gemini prompt modifier for language mirroring
  String getPromptModifier(LanguageStyleResult result) {
    switch (result.style) {
      case LanguageStyle.romanizedTelugu:
        return _getTeluguPrompt();
      case LanguageStyle.mixedTelugu:
        return _getMixedTeluguPrompt();
      case LanguageStyle.romanizedHindi:
        return _getHindiPrompt();
      case LanguageStyle.mixedHindi:
        return _getMixedHindiPrompt();
      case LanguageStyle.romanizedTamil:
        return _getTamilPrompt();
      case LanguageStyle.mixedTamil:
        return _getMixedTamilPrompt();
      case LanguageStyle.english:
        return '';
    }
  }
  
  String _getTeluguPrompt() {
    return '''
🔴 CRITICAL LANGUAGE INSTRUCTION - ROMANIZED TELUGU 🔴
The user is texting in ROMANIZED TELUGU (Telugu written with English letters).
You MUST respond ENTIRELY in romanized Telugu - NOT in English!

RULES:
1. Write in Telugu using English letters (romanized)
2. DO NOT translate to English
3. DO NOT use formal language
4. Use casual, friendly texting style
5. Use Telugu slang and fillers: "ra", "le", "enti", "emo", "ante", "mari"
6. Keep spelling flexible (human-like, not perfect)
7. Use Telugu sentence endings: "ra", "le", "na", "andi"

EXAMPLE RESPONSES:
User: "Endhi ra life ila feel avthundi"
✅ GOOD: "avunu ra, life lo ala untadi sometimes... em jarigindi cheppu"
❌ BAD: "I understand, life can feel that way sometimes. What happened?"

User: "Thinnaava?"
✅ GOOD: "haa thinna ra 😅 nuvvu thinnaava?"
❌ BAD: "Yes, I ate. Did you eat?"

User: "Chala sad ga undi"
✅ GOOD: "ayyo ra... em ayindi? nenu unna nee kosam"
❌ BAD: "I'm sorry you're feeling sad. I'm here for you."

RESPOND IN ROMANIZED TELUGU ONLY!
''';
  }
  
  String _getMixedTeluguPrompt() {
    return '''
🔴 CRITICAL LANGUAGE INSTRUCTION - MIXED TELUGU/ENGLISH 🔴
The user is texting in a MIX of Telugu (romanized) and English.
You MUST respond in the SAME mixed style!

RULES:
1. Mix Telugu and English naturally like they do
2. Use Telugu for emotional words and English for some nouns/verbs
3. Keep the casual texting vibe
4. Use fillers from both languages

EXAMPLE:
User: "Endhi ra life ila undhi bro"
✅ GOOD: "avunu ra, life konchem heavy aipothadi ala... em jarigindi?"
❌ BAD: "I understand life can be tough. What happened?"

MIRROR THEIR MIXED LANGUAGE STYLE!
''';
  }
  
  String _getHindiPrompt() {
    return '''
🔴 CRITICAL LANGUAGE INSTRUCTION - ROMANIZED HINDI 🔴
The user is texting in ROMANIZED HINDI (Hindi written with English letters).
You MUST respond ENTIRELY in romanized Hindi - NOT in English!

RULES:
1. Write in Hindi using English letters (romanized)
2. DO NOT translate to English
3. Use casual, friendly style
4. Use Hindi slang: "yaar", "bhai", "arre", "kya"
5. Use common fillers: "matlab", "actually", "basically"
6. Keep spelling flexible

EXAMPLE RESPONSES:
User: "Kya hua yaar?"
✅ GOOD: "kuch nahi yaar bas thoda stressed hu 😔 tu bata"
❌ BAD: "Nothing much, just a bit stressed. How about you?"

User: "Bahut sad feel ho raha hai"
✅ GOOD: "arre yaar... kya hua? batao na mujhe"
❌ BAD: "I'm sorry you're feeling sad. Tell me what happened."

RESPOND IN ROMANIZED HINDI ONLY!
''';
  }
  
  String _getMixedHindiPrompt() {
    return '''
🔴 CRITICAL LANGUAGE INSTRUCTION - MIXED HINDI/ENGLISH 🔴
Mirror the user's mixed Hindi/English style. Use both languages naturally.
''';
  }
  
  String _getTamilPrompt() {
    return '''
🔴 CRITICAL LANGUAGE INSTRUCTION - ROMANIZED TAMIL 🔴
The user is texting in ROMANIZED TAMIL.
Respond ENTIRELY in romanized Tamil using casual texting style.
Use Tamil slang: "da", "di", "machi", "thala"
Example: "enna da, enna achu? sollu machi"
''';
  }
  
  String _getMixedTamilPrompt() {
    return '''
🔴 CRITICAL LANGUAGE INSTRUCTION - MIXED TAMIL/ENGLISH 🔴
Mirror the user's mixed Tamil/English style. Keep it casual and friendly.
''';
  }
  
  /// Split response into multiple messages with human-aware chunking
  /// 
  /// Respects:
  /// - Telugu endings: ra, le, na, andi, antaav, kada
  /// - Hindi endings: yaar, bhai, hai, nahi
  /// - Tamil endings: da, di, la
  /// - Emojis as natural pause points
  /// - Never splits short messages or single emotional thoughts
  List<String> splitResponse(String response, bool shouldSplit) {
    // Never split if disabled or message is too short
    if (!shouldSplit || response.length < 80) return [response];
    
    // First try: split by explicit line breaks (author intended breaks)
    if (response.contains('\n')) {
      final parts = response.split('\n')
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty && p.length > 5)
          .toList();
      if (parts.length >= 2 && parts.length <= 3) {
        return parts;
      }
    }
    
    // Second try: Regional sentence-ending patterns
    // These patterns match natural pause points in Telugu/Hindi/Tamil romanized text
    final breakPatterns = RegExp(
      r'(?<=[.!?।])\s+|'                                          // Standard punctuation
      r'(?<=\s(?:ra|le|na|andi|antaav|kada|ngl))\s+|'            // Telugu endings
      r'(?<=\s(?:yaar|bhai|hai|nahi|na|haan))\s+|'               // Hindi endings  
      r'(?<=\s(?:da|di|la|machi|thala))\s+|'                     // Tamil endings
      r'(?<=[😔😭😊❤️🙏😕💙🎉👋😌👀])\s*',                         // After emojis (natural pauses)
      caseSensitive: false,
    );
    
    final parts = response.split(breakPatterns)
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty && p.length > 10) // Filter out tiny fragments
        .toList();
    
    // Prefer 2-3 complete emotional messages, never more
    if (parts.length >= 2 && parts.length <= 3) {
      return parts;
    }
    
    if (parts.length > 3) {
      // Combine into exactly 2 balanced messages to avoid fragmentation
      final mid = parts.length ~/ 2;
      final first = parts.sublist(0, mid).join(' ').trim();
      final second = parts.sublist(mid).join(' ').trim();
      
      // Only return if both parts are substantial
      if (first.length >= 20 && second.length >= 20) {
        return [first, second];
      }
    }
    
    // Fallback: Don't break a single emotional thought
    // Better to keep message intact than cut mid-emotion
    return [response];
  }
  
  /// Get current detected style for Firestore persistence
  String? getCurrentStyleForStorage() {
    return _detectedStyle?.name;
  }
  
  /// Restore style from Firestore
  void restoreStyleFromStorage(String? styleName) {
    if (styleName != null) {
      try {
        _detectedStyle = LanguageStyle.values.firstWhere((s) => s.name == styleName);
        _styleConfidence = 2;
      } catch (_) {}
    }
  }
  
  /// Reset
  void reset() {
    _detectedStyle = null;
    _styleConfidence = 0;
  }
  /// Get fallback response based on language style, emotion, and load
  /// Now context-aware - matches common patterns in userMessage
  String getFallbackResponse({
    required LanguageStyleResult styleResult,
    required String emotion,
    required bool isHighLoad,
    String? userName,
    String? userMessage,  // Added for context-aware responses
  }) {
    final style = styleResult.style;
    final rName = userName ?? 'friend';
    final msg = (userMessage ?? '').toLowerCase();
    
    // Context-aware pattern matching for Telugu
    if (style == LanguageStyle.romanizedTelugu || style == LanguageStyle.mixedTelugu) {
      // Check for specific Telugu patterns
      if (msg.contains('thinna') || msg.contains('thinnaav')) {
        return _getTeluguFoodResponse(rName);
      }
      if (msg.contains('chesthunna') || msg.contains('chesthav') || msg.contains('chestunna')) {
        return _getTeluguDoingResponse(rName);
      }
      if (msg.contains('unna') || msg.contains('unnav') || msg.contains('hey') || msg.contains('hii') || msg.contains('hi')) {
        return _getTeluguGreetingResponse(rName);
      }
    }
    
    // Select appropriate template list based on language
    List<String> options;
    
    switch (style) {
      case LanguageStyle.romanizedTelugu:
      case LanguageStyle.mixedTelugu:
        options = _getTeluguFallbacks(emotion, isHighLoad, rName);
        break;
      case LanguageStyle.romanizedHindi:
      case LanguageStyle.mixedHindi:
        options = _getHindiFallbacks(emotion, isHighLoad, rName);
        break;
      case LanguageStyle.romanizedTamil:
      case LanguageStyle.mixedTamil:
        options = _getTamilFallbacks(emotion, isHighLoad, rName);
        break;
      default: // English or fallback
        options = _getEnglishFallbacks(emotion, isHighLoad, rName);
    }
    
    // Return random option
    return options[_random.nextInt(options.length)];
  }
  
  // Context-aware Telugu responses
  String _getTeluguFoodResponse(String name) {
    final options = [
      "haa $name, thinna ra 😊\nnuvvu thinnaava?",
      "hmm thinna le, late ayindi\nnuvvu food chesava?",
      "abba, thinnane ra! nuvvu?",
      "haa bro, just thinna\nem chesav nuvvu ivvala?",
    ];
    return options[_random.nextInt(options.length)];
  }
  
  String _getTeluguDoingResponse(String name) {
    final options = [
      "enti ra, nothing much\njust chill chesthunna 😊\nnuvvu em chesthunnav?",
      "haha nothing ra, neekosam waiting\ncheppu em undi?",
      "just timepass chesthunna ra\nnee sangatulu cheppu",
      "bore kottesthundi ra honestly 😅\nnuvvu em chesthunna?",
    ];
    return options[_random.nextInt(options.length)];
  }
  
  String _getTeluguGreetingResponse(String name) {
    final options = [
      "heyyy $name! 👋\nem undi ra, long time!",
      "arre $name! finally vachav\nela unnav?",
      "hey hey! 😊\ncheppu ra, em sangatulu?",
      "hii $name!\nmissed you ra, em chesthunnav?",
    ];
    return options[_random.nextInt(options.length)];
  }

  // --- Telugu Fallbacks ---
  List<String> _getTeluguFallbacks(String emotion, bool isHighLoad, String name) {
    // Sad / High Load
    if (isHighLoad || ['sad', 'depressed', 'lonely', 'grief'].contains(emotion)) {
      return [
        "ayyo $name... em aindi ra? cheppu natho, nenu unna.",
        "arey arey... chala heavy ga undi kada? parledu ra, nenu ikkade unna.",
        "ohh no ra... idi tough ga undi ani telusu. nenu tho share cheyyi.",
        "kangaaru padaku $name. first cheppu em feel avtunnavo.",
      ];
    } 
    // Anxious / Stress
    else if (['anxious', 'stressed', 'fear', 'worry'].contains(emotion)) {
       return [
        "ok ok, relax avvu ra $name. deep breath tisko, nenu unna.",
        "arey tension padaku! em ayindi cheppu, solve cheddham.",
        "chill ra chill. antha panic avvaku, em jarigindi?",
      ];
    }
    // Happy
    else if (['happy', 'joy', 'excited'].contains(emotion)) {
       return [
        "arey super ra! bale news idhi 🎉 inka cheppu!",
        "woahhh mastu ra! full happy naku kuda. em ayindi?",
        "haha nice nice! enjoy cheyyi ra, deserve chesav 😊",
      ];
    }
    // Default / Neutral - IMPROVED: More conversational, respond to common questions
    else {
      return [
        "enti ra, em chesthunna aa? yedhaina special? 😊\nnenu here unna, neeku company ichukunduku.",
        "haha nenu kuda fine ra. nuvvu cheppu, em undi?",
        "sare ra, naku cheppu what's on your mind today?",
        "ohh okok. inka enti sangatulu? em chesav ivvala?",
        "nothing much ra, neekosam waiting 👀\ncheppu enti vishayam?",
      ];
    }
  }

  // --- Hindi Fallbacks ---
  List<String> _getHindiFallbacks(String emotion, bool isHighLoad, String name) {
     if (isHighLoad || ['sad', 'depressed', 'lonely', 'grief'].contains(emotion)) {
      return [
        "arre yaar $name... kya hua? main hun na tere saath.",
        "bahut bura lag raha hai na? koi nahi, batao mujhe kya feel ho raha hai.",
        "sunn... yeh sab handle karna mushkil hai, par tu akela nahi hai.",
      ];
    } else if (['anxious', 'stessed', 'fear', 'worry'].contains(emotion)) {
       return [
        "arre relax yaar. saans le pehle. sab theek ho jayega.",
        "tension mat le $name. bata kya chal raha hai dimag mein?",
      ];
    } else if (['happy', 'joy', 'excited'].contains(emotion)) {
       return [
        "arre waah! kya baat hai yaar $name!",
        "sahi hai boss! sunke maza aaya.",
      ];
    } else {
      return [
        "accha? phir kya hua?",
        "hmm sahi baat hai. aur bata?",
        "haan main samajh raha hun...",
      ];
    }
  }

  // --- Tamil Fallbacks ---
  List<String> _getTamilFallbacks(String emotion, bool isHighLoad, String name) {
     if (isHighLoad || ['sad', 'depressed', 'lonely', 'grief'].contains(emotion)) {
      return [
        "aiyo $name... enna aachu da? naan iruken unkooda.",
        "kavalai padathey... enna feel panra nu sollu.",
        "ithu romba kastama iruku la? paravala machi, pesu.",
      ];
    } else if (['anxious', 'stessed', 'fear', 'worry'].contains(emotion)) {
       return [
        "hey relax da. onnum aagadhu. firstu moochi vidu.",
        "tension aagadhe $name. enna aachu?",
      ];
    } else if (['happy', 'joy', 'excited'].contains(emotion)) {
       return [
        "super da! semma news idhu.",
        "haha mass machi! vera level.",
      ];
    } else {
      return [
        "apdiya? apro enna aachu?",
        "ohh seri seri. vera enna?",
        "hmm puridhu da...",
      ];
    }
  }

  // --- English Fallbacks (Human, non-robotic) ---
  List<String> _getEnglishFallbacks(String emotion, bool isHighLoad, String name) {
    if (isHighLoad || ['sad', 'depressed', 'lonely', 'grief'].contains(emotion)) {
      return [
        "hey $name... that sounds really heavy. i'm here with you.",
        "i can hear how hard this is for you. take your time, i'm listening.",
        "oh man... i'm sorry it's been this specific kind of tough. tell me more?",
      ];
    } else if (['anxious', 'stessed', 'fear', 'worry'].contains(emotion)) {
       return [
        "hey, take a breath with me okay? you're not alone in away of this.",
        "it feels overwhelming right now, i get that. let's slow down a sec.",
      ];
    } else if (['happy', 'joy', 'excited'].contains(emotion)) {
       return [
        "yoo that's amazing!! seriously so happy for you.",
        "love that for you! tell me everything!",
      ];
    } else {
      return [
        "hmm i hear you. what else is on your mind?",
        "yeah that makes sense. go on...",
        "oh interesting. tell me more about that.",
      ];
    }
  }
}

/// Detected language style
enum LanguageStyle {
  english,
  romanizedTelugu,
  mixedTelugu,
  romanizedHindi,
  mixedHindi,
  romanizedTamil,
  mixedTamil,
}

/// Result of language style analysis
class LanguageStyleResult {
  final LanguageStyle style;
  final double confidence;
  final bool shouldSplitMessages;

  LanguageStyleResult({
    required this.style,
    required this.confidence,
    required this.shouldSplitMessages,
  });
  
  bool get isRomanized => style != LanguageStyle.english;
  
  String get styleName => style.name;
}
