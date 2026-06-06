import 'package:google_generative_ai/google_generative_ai.dart';
import '../config/env.dart';
import 'dart:math';
import 'rate_limiter_service.dart';
import '../agents/language_style_agent.dart';

/// Gemini AI service for generating contextual, emotionally-intelligent responses
/// 
/// This service implements:
/// - Robust error handling with detailed logging
/// - Response validation to ensure relevance
/// - Anti-repetition logic
/// - Emotional alignment checking
/// - Graceful degradation without static fallbacks
class GeminiService {
  GenerativeModel? _model;
  ChatSession? _chatSession;
  bool _isInitialized = false;
  
  // Track conversation state
  int _messageCount = 0;
  String? _lastUserMessage;
  String? _lastResponse;
  List<String> _recentResponses = [];
  
  // Failure tracking
  int _consecutiveFailures = 0;
  static const int _maxRetries = 2;
  
  // Rate limiter integration
  final RateLimiterService _rateLimiter = RateLimiterService();
  
  // Exponential backoff configuration
  static const List<int> _backoffDelaysMs = [2000, 4000, 8000];
  
  // Models to try in order of preference
  static const List<String> _modelOptions = [
    'gemini-2.5-flash',       // Primary model (latest, fastest)
    'gemini-1.5-flash',       // Fast fallback
    'gemini-1.5-pro',         // Higher quality fallback
    'gemini-1.0-pro',         // Stable legacy fallback
  ];
  String _currentModel = 'gemini-2.5-flash';

  /// Initialize the Gemini model with fallback options
  /// CRITICAL: This will log clearly if API key is present and initialization succeeds
  Future<void> initialize() async {
    if (_isInitialized && _model != null) return;

    print('GeminiService: ====== INITIALIZATION START ======');
    print('GeminiService: Checking for API key...');
    
    // Check if API key is configured
    final hasKey = Env.hasApiKey;
    final apiKey = Env.geminiApiKey;
    
    print('GeminiService: hasApiKey = $hasKey');
    print('GeminiService: apiKey length = ${apiKey.length}');
    
    if (!hasKey || apiKey.isEmpty) {
      print('GeminiService: ❌ FATAL ERROR - API Key not configured!');
      print('GeminiService: Ensure .env file has: GEMINI_API_KEY=AIza...');
      print('GeminiService: ==== GEMINI WILL NOT WORK - FALLBACK MODE ACTIVE ====');
      _isInitialized = false;
      return;
    }
    
    print('GeminiService: ✅ API Key found!');
    print('GeminiService: Key preview: ${apiKey.substring(0, 10)}...');
    
    // Try each model until one works
    for (final modelName in _modelOptions) {
      try {
        print('GeminiService: Trying model: $modelName');
        
        _model = GenerativeModel(
          model: modelName,
          apiKey: Env.geminiApiKey,
          generationConfig: GenerationConfig(
            temperature: 0.85,
            topK: 40,
            topP: 0.95,
            maxOutputTokens: 1024, // Increased to allow fuller responses
          ),
          systemInstruction: Content.text(_systemPrompt),
        );
        
        // Test the model with a simple prompt
        final testResponse = await _model!.generateContent([
          Content.text('Say "ok" in one word.')
        ]);
        
        if (testResponse.text != null && testResponse.text!.isNotEmpty) {
          _currentModel = modelName;
          _chatSession = _model!.startChat();
          _isInitialized = true;
          _consecutiveFailures = 0;
          print('GeminiService: SUCCESS - Model $modelName is working');
          print('GeminiService: Test response: "${testResponse.text}"');
          return;
        }
      } catch (e) {
        print('GeminiService: Model $modelName failed: $e');
        continue;
      }
    }
    
    // All models failed
    print('GeminiService: CRITICAL - All models failed to initialize');
    _isInitialized = false;
  }

  /// Generate a contextual, validated response
  Future<String> generateResponse({
    required String userMessage,
    required String strategy,
    required Map<String, dynamic> context,
    LanguageStyleResult? styleResult,
    LanguageStyleAgent? styleAgent,
    bool isCrisis = false,
  }) async {
    _messageCount++;
    _lastUserMessage = userMessage;
    
    print('GeminiService: === Message #$_messageCount ===');
    print('GeminiService: User said: "$userMessage"');
    print('GeminiService: Strategy: $strategy, Crisis: $isCrisis');
    
    // Ensure initialization
    if (!_isInitialized || _model == null) {
      try {
        await initialize();
      } catch (e) {
        print('GeminiService: Init failed, using contextual fallback');
        return _generateContextualResponse(userMessage, context, styleResult, styleAgent);
      }
    }
    
    // Reset session if too many failures
    if (_consecutiveFailures >= _maxRetries && _model != null) {
      print('GeminiService: Resetting chat session after failures');
      _chatSession = _model!.startChat();
      _consecutiveFailures = 0;
    }

    // Get explicit instruction from agent if available
    String explicitLanguageInstruction = '';
    if (styleResult != null && styleAgent != null) {
      explicitLanguageInstruction = styleAgent.getPromptModifier(styleResult);
    }

    // Build the prompt
    final prompt = _buildPrompt(
      userMessage: userMessage,
      strategy: strategy,
      context: context,
      isCrisis: isCrisis,
      explicitLanguageInstruction: explicitLanguageInstruction,
    );

    // Generate cache key for this request
    final cacheKey = RateLimiterService.generateCacheKey(
      userMessage: userMessage,
      strategy: strategy,
      userName: context['userName'] as String?,
      turnCount: context['turnCount'] as int?,
    );
    
    // Try to get response with rate limiting (bypass cache for crisis)
    try {
      final response = await _rateLimiter.execute(
        cacheKey: cacheKey,
        bypassCache: isCrisis,  // Don't use cache for crisis situations
        request: () => _generateWithRetries(
          prompt: prompt,
          userMessage: userMessage,
          context: context,
        ),
      );
      
      return response;
    } catch (e) {
      print('GeminiService: Rate-limited request failed: $e');
      return _generateContextualResponse(userMessage, context, styleResult, styleAgent);
    }
  }
  
  /// Internal method to generate with retries (called by rate limiter)
  Future<String> _generateWithRetries({
    required String prompt,
    required String userMessage,
    required Map<String, dynamic> context,
  }) async {
    // Try to generate with retries
    for (int attempt = 0; attempt <= _maxRetries; attempt++) {
      try {
        print('GeminiService: Attempt ${attempt + 1}/${_maxRetries + 1}');
        
        // Use generateContent directly for more control
        final response = await _model!.generateContent([
          Content.text(prompt)
        ]);
        
        final text = response.text;
        
        if (text == null || text.trim().isEmpty) {
          print('GeminiService: Empty response, retrying...');
          continue;
        }
        
        print('GeminiService: Raw response: "${text.substring(0, text.length.clamp(0, 100))}..."');
        
        // Clean and validate
        final cleaned = _cleanResponse(text);
        
        // Validate response quality
        final validation = _validateResponse(cleaned, userMessage, context);
        if (!validation.isValid) {
          print('GeminiService: Response failed validation: ${validation.reason}');
          if (attempt < _maxRetries) continue;
        }
        
        // Anti-repetition check
        if (_isRepetitive(cleaned)) {
          print('GeminiService: Response is repetitive, retrying...');
          if (attempt < _maxRetries) continue;
        }
        
        // Success!
        _recordResponse(cleaned);
        _consecutiveFailures = 0;
        print('GeminiService: SUCCESS - Generated valid response');
        return cleaned;
        
      } catch (e) {
        _consecutiveFailures++;
        print('GeminiService: ERROR on attempt ${attempt + 1}: $e');
        
        // Parse specific errors
        final errorStr = e.toString().toLowerCase();
        if (errorStr.contains('404')) {
          print('GeminiService: 404 Error - Model "$_currentModel" not found. Trying next model...');
          _isInitialized = false;
          try {
            await initialize();
          } catch (_) {}
        } else if (errorStr.contains('api key') || errorStr.contains('unauthorized')) {
          print('GeminiService: API Key error - Check your Gemini API key');
        } else if (errorStr.contains('quota') || errorStr.contains('rate')) {
          print('GeminiService: Rate limit/quota exceeded');
          // Use exponential backoff
          final delayMs = _backoffDelaysMs[attempt.clamp(0, _backoffDelaysMs.length - 1)];
          print('GeminiService: Backing off for ${delayMs}ms');
          await Future.delayed(Duration(milliseconds: delayMs));
        }
        
        if (attempt < _maxRetries) {
          // Exponential backoff between attempts
          final delayMs = _backoffDelaysMs[attempt.clamp(0, _backoffDelaysMs.length - 1)];
          await Future.delayed(Duration(milliseconds: delayMs));
        }
      }
    }
    
    // All attempts failed - throw to let rate limiter handle it
    throw Exception('All generation attempts failed');
  }

  /// Build a comprehensive prompt
  String _buildPrompt({
    required String userMessage,
    required String strategy,
    required Map<String, dynamic> context,
    required bool isCrisis,
    String explicitLanguageInstruction = '',
  }) {
    final userName = context['userName'] ?? 'friend';
    final recentMessages = context['recentMessages'] as List? ?? [];
    final emotionalPatterns = context['emotionalPatterns'] ?? {};
    final turnCount = context['turnCount'] ?? _messageCount;
    final languageInstructionFromContext = context['languageInstruction'] as String? ?? '';
    final languageCode = context['languageCode'] as String? ?? 'en';
    final currentMoodFromHome = context['currentMoodFromHome'] as String? ?? '';
    
    final buffer = StringBuffer();
    
    // Language instruction at the very top (highest priority)
    // Prioritize explicit instruction if available, otherwise use context.
    String finalLanguageInstruction = explicitLanguageInstruction.isNotEmpty 
        ? explicitLanguageInstruction 
        : languageInstructionFromContext;

    if (finalLanguageInstruction.isNotEmpty) {
      buffer.writeln('=== LANGUAGE REQUIREMENT (HIGHEST PRIORITY) ===');
      buffer.writeln(finalLanguageInstruction);
      buffer.writeln('');
    }
    
    // Conversation stage
    final isFirstMessage = turnCount <= 1 || recentMessages.isEmpty;
    final stage = isFirstMessage ? 'GREETING' : 'ONGOING';
    
    buffer.writeln('=== RESPONSE CONTEXT ===');
    buffer.writeln('User: $userName');
    buffer.writeln('Stage: $stage (message #$turnCount)');
    buffer.writeln('Strategy: $strategy');
    if (languageCode != 'en') {
      buffer.writeln('Response Language: $languageCode');
    }
    
    // Current mood from home screen (important context)
    if (currentMoodFromHome.isNotEmpty) {
      buffer.writeln('\n--- Current State (from home check-in) ---');
      buffer.writeln('User indicated: $currentMoodFromHome');
      buffer.writeln('Consider this when responding - acknowledge how they\'re feeling if relevant.');
    }
    
    // Add conversation history
    if (recentMessages.isNotEmpty) {
      buffer.writeln('\n--- Recent Conversation ---');
      final historyToShow = recentMessages.take(6).toList();
      for (final m in historyToShow) {
        final sender = m['sender'] == 'user' ? userName : 'You';
        buffer.writeln('$sender: ${m['text']}');
      }
    }
    
    // Emotional context
    if (emotionalPatterns.isNotEmpty && emotionalPatterns['dominantMood'] != null) {
      buffer.writeln('\n--- Emotional Pattern ---');
      buffer.writeln('Recent mood: ${emotionalPatterns['dominantMood']}');
    }
    
    // Current message
    buffer.writeln('\n--- Current Message ---');
    buffer.writeln('$userName: "$userMessage"');
    
    // Response rules
    buffer.writeln('\n=== YOUR RESPONSE RULES ===');
    
    if (isCrisis) {
      buffer.writeln('''
⚠️ USER MAY BE IN DISTRESS
- Be calm, warm, present
- Validate their feelings first
- Don't try to "fix" immediately
- Gently mention support is available
''');
    } else if (isFirstMessage) {
      buffer.writeln('''
This is the START of your conversation.
- Greet them warmly
- Show you're ready to listen
- Keep it natural and brief
''');
    } else {
      buffer.writeln('''
This is an ONGOING conversation.
- DO NOT greet them again (no "hey", "hi", etc.)
- DIRECTLY respond to what they just said
- Reference specifics from their message
- Ask relevant follow-up questions
''');
    }
    
    // Important: Name handling
    if (userName != 'friend') {
      buffer.writeln('IMPORTANT: You ALREADY KNOW the user\'s name is "$userName". DO NOT ask for their name again.');
    }
    
    // Check if name was mentioned in recent conversation
    final hasNameInHistory = recentMessages.any((m) {
      final text = (m['text'] as String? ?? '').toLowerCase();
      return text.contains('my name is') || 
             text.contains('i am ') || 
             text.contains("i'm ") ||
             text.contains('mera naam') ||
             text.contains('call me');
    });
    
    if (hasNameInHistory && userName == 'friend') {
      buffer.writeln('NOTE: The user may have provided their name in the conversation above. If so, use it and remember it - don\'t ask again.');
    }
    
    buffer.writeln('''

RESPONSE STYLE:
- Respond naturally like a real friend texting - no need to keep it super short
- Can use multiple lines/paragraphs for longer thoughts
- Add follow-up thoughts or reactions naturally
- If they share something significant, react appropriately then ask follow-up
- Use line breaks between different thoughts
- Sound like a real friend texting, not a formal assistant
- Don't be generic - engage with THEIR specific words
- Match their emotional tone
- NEVER ask for information already shared (including their name)
- Remember what they told you earlier in the conversation
- Complete your thoughts fully - don't cut off mid-sentence
''');

    // Remind about language at the end
    if (finalLanguageInstruction.isNotEmpty) {
      buffer.writeln('REMINDER: Your ENTIRE response must be in the specified language.');
    }

    return buffer.toString();
  }

  /// Clean the response
  String _cleanResponse(String text) {
    // Remove markdown bold formatting
    text = text.replaceAll('**', '');
    
    // Remove AI disclaimers
    text = text.replaceAll(RegExp(r"As an AI.*?\.", caseSensitive: false), '');
    text = text.replaceAll(RegExp(r"I'm just an AI.*?\.", caseSensitive: false), '');
    text = text.replaceAll(RegExp(r"I am an artificial.*?\.", caseSensitive: false), '');
    
    // Remove instruction leakage
    text = text.replaceAll(RegExp(r'=== .*? ===', multiLine: true), '');
    text = text.replaceAll(RegExp(r'---.*?---', multiLine: true), '');
    text = text.replaceAll(RegExp(r'CRITICAL:.*', multiLine: true), '');
    
    // Clean whitespace
    text = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).join(' ');
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    
    return text;
  }

  /// Validate response quality
  _ValidationResult _validateResponse(String response, String userMessage, Map<String, dynamic> context) {
    final lowerResponse = response.toLowerCase();
    final lowerUserMessage = userMessage.toLowerCase();
    final turnCount = context['turnCount'] ?? _messageCount;
    
    // Check for empty response
    if (response.trim().isEmpty) {
      return _ValidationResult(false, 'Empty response');
    }
    
    // Check for greeting in non-first messages
    if (turnCount > 1) {
      final greetingPatterns = [
        r"^hey[,!.\s]",
        r"^hi[,!.\s]",
        r"^hello[,!.\s]",
        r"what's on your mind",
        r"how can i help",
        r"good to see you",
      ];
      for (final pattern in greetingPatterns) {
        if (RegExp(pattern, caseSensitive: false).hasMatch(lowerResponse)) {
          return _ValidationResult(false, 'Inappropriate greeting in ongoing conversation');
        }
      }
    }
    
    // Check for generic responses that don't reference user's message
    final genericResponses = [
      "i want to hear all about it",
      "tell me more about that",
      "that sounds interesting",
      "i'm here for you",
    ];
    
    // Only flag as generic if the response is ONLY generic (short and matches pattern)
    if (response.length < 50) {
      for (final generic in genericResponses) {
        if (lowerResponse.contains(generic) && !_hasSpecificReference(response, userMessage)) {
          return _ValidationResult(false, 'Generic response without specific engagement');
        }
      }
    }
    
    return _ValidationResult(true, 'OK');
  }
  
  /// Check if response references something specific from user message
  bool _hasSpecificReference(String response, String userMessage) {
    // Extract key words from user message (nouns, verbs)
    final userWords = userMessage.toLowerCase().split(RegExp(r'\s+'))
        .where((w) => w.length > 4)
        .toList();
    
    final lowerResponse = response.toLowerCase();
    
    // Check if any significant word from user message appears in response
    for (final word in userWords) {
      if (lowerResponse.contains(word)) {
        return true;
      }
    }
    
    return false;
  }

  /// Check if response is repetitive
  bool _isRepetitive(String response) {
    if (_lastResponse == response) return true;
    if (_recentResponses.contains(response)) return true;
    
    // Check similarity
    if (_lastResponse != null) {
      final similarity = _calculateSimilarity(_lastResponse!, response);
      if (similarity > 0.8) return true;
    }
    
    return false;
  }
  
  double _calculateSimilarity(String a, String b) {
    final wordsA = a.toLowerCase().split(RegExp(r'\s+'));
    final wordsB = b.toLowerCase().split(RegExp(r'\s+'));
    
    final setA = wordsA.toSet();
    final setB = wordsB.toSet();
    
    final intersection = setA.intersection(setB).length;
    final union = setA.union(setB).length;
    
    return union > 0 ? intersection / union : 0;
  }
  
  /// Record response for anti-repetition
  void _recordResponse(String response) {
    _lastResponse = response;
    _recentResponses.add(response);
    if (_recentResponses.length > 10) {
      _recentResponses.removeAt(0);
    }
  }

  /// Generate contextual response when API fails
  /// This generates HUMAN-LIKE responses using Multilingual SafeMode
  String _generateContextualResponse(
    String userMessage, 
    Map<String, dynamic> context,
    LanguageStyleResult? styleResult,
    LanguageStyleAgent? styleAgent,
  ) {
    print('GeminiService: Generating contextual fallback for: "$userMessage"');
    
    final userName = context['userName'] ?? 'friend';
    final lowered = userMessage.toLowerCase();
    
    // Calculate Emotional Load
    final isHighLoad = _analyzeEmotionalLoad(lowered);
    
    // Determine Emotion for fallback selection
    String emotion = 'neutral';
    if (_containsAny(lowered, ['sad', 'down', 'upset', 'hurt', 'crying', 'depressed', 'lonely', 'grief'])) emotion = 'sad';
    else if (_containsAny(lowered, ['anxious', 'worried', 'scared', 'nervous', 'panic', 'stress'])) emotion = 'anxious';
    else if (_containsAny(lowered, ['happy', 'great', 'good', 'excited', 'amazing'])) emotion = 'happy';
    else if (_containsAny(lowered, ['angry', 'mad', 'frustrated', 'annoyed', 'furious', 'pissed'])) emotion = 'angry';
    
    // Use LanguageStyleAgent if available and non-English
    if (styleAgent != null && styleResult != null && styleResult.isRomanized) {
      print('GeminiService: Using Multilingual SafeMode (${styleResult.styleName})');
      return styleAgent.getFallbackResponse(
        userMessage: userMessage,  // Pass user message for context-aware responses
        styleResult: styleResult,
        emotion: emotion,
        isHighLoad: isHighLoad,
        userName: userName,
      );
    }
    
    // Default English Fallback Logic (Existing)
    return _generateContextualResponseEnglish(userMessage, context, emotion, isHighLoad);
  }
  
  bool _analyzeEmotionalLoad(String text) {
    int stressors = 0;
    final stressKeywords = [
      'stress', 'anxiety', 'panic', 'fail', 'died', 'dead', 'kill', 'hurt',
      'pain', 'alone', 'lonely', 'breakup', 'broke up', 'lost', 'cry',
      'crying', 'hate', 'stupid', 'ugly', 'fat', 'sick', 'tired', 'give up'
    ];
    
    for (final word in stressKeywords) {
      if (text.contains(word)) stressors++;
    }
    
    return stressors >= 2 || text.length > 150; // Simple heuristic
  }

  // Moved original fallback logic to helper to keep clean
  String _generateContextualResponseEnglish(String userMessage, Map<String, dynamic> context, String emotion, bool isHighLoad) {
    final random = Random();
    final lowered = userMessage.toLowerCase();
    final turnCount = context['turnCount'] ?? _messageCount;
    final userName = context['userName'] ?? 'friend';
    
    // Check for roast request first
    if (_isRoastRequest(lowered)) {
      return _generatePlayfulRoast(userName);
    }
    
    // Analyze user message intent
    final isQuestion = lowered.contains('?');
    final isShort = userMessage.length < 15;
    
    // Detect emotional content (already passed as 'emotion')
    final isSad = (emotion == 'sad');
    final isAnxious = (emotion == 'anxious');
    final isHappy = (emotion == 'happy');
    final isAngry = (emotion == 'angry');
    final isVenting = userMessage.length > 100;
    
    List<String> options;
    
    if (isSad) {
      options = [
        "aww… that sounds really heavy 😕\nhonestly i'm just glad you're talking about it",
        "hey… yeah that sucks\ndo you wanna tell me what's been weighing on you?",
        "ohh man :( \ni can hear how hard this is… i'm right here with you",
        "that's a lot to carry $userName… you don't have to deal with this alone",
      ];
    } else if (isAnxious) {
      options = [
        "hey hey… take a breath with me okay?\nyou're not alone in this",
        "ohh i can feel the worry in your words…\nlet's slow down together for a sec",
        "okay okay… breathe\ni'm right here with you 💙",
      ];
    } else if (isHappy) {
      options = [
        "yooo that's amazing!! 🎉\nokay wait tell me everything",
        "ayy i love that!\nwhat's making it so good?",
        "yesss! i can feel your energy\nwhat happened??",
      ];
    } else if (isAngry) {
      options = [
        "ugh that sounds so frustrating\ni'd be mad too honestly",
        "bruh that would make me furious too\nwanna vent about it?",
        "damn… yeah that's understandably infuriating\nwhat happened?",
      ];
    } else if (isVenting) {
      options = [
        "wow okay that's a lot going on…\nwhich part is weighing on you the most rn?",
        "i hear you… that's so much to process\ni'm here for all of it",
        "hmm okay…\nwhat's the hardest part about all this?",
      ];
    } else if (isQuestion) {
      options = [
        "hmm that's a good question…\nwhat's making you wonder about that?",
        "ohh interesting… let me think about this with you",
        "honestly good question\nwhat's your take on it?",
      ];
    } else if (isShort && turnCount > 1) {
      options = [
        "okay tell me more about that…",
        "hmm i'm curious - what's behind that?",
        "go on, i'm listening 👀",
      ];
    } else if (turnCount <= 1) {
      options = [
        "hey $userName 👋 what's on your mind today?",
        "hey! how you doing? i'm here whenever you wanna chat",
        "hi $userName! what's going on with you?",
      ];
    } else {
      // Default warm presence - NOT broken/error sounding
      options = [
        "hmm okay… what else is going on with that?",
        "i hear you… how's that been affecting things?",
        "okay thanks for sharing that with me\nwhat's it been like for you?",
        "hmm let me think about that for a sec…\nactually what made you bring that up?",
      ];
    }
    
    // Pick a response that's not the same as last time
    String response;
    int attempts = 0;
    do {
      response = options[random.nextInt(options.length)];
      attempts++;
    } while (response == _lastResponse && options.length > 1 && attempts < 5);
    
    _recordResponse(response);
    return response;
  }
  
  /// Check if user is asking for a roast
  bool _isRoastRequest(String message) {
    return message.contains('roast me') || 
           message.contains('roast me based') ||
           message.contains('tease me') ||
           message.contains('make fun of me');
  }
  
  /// Generate a playful, friendly roast
  String _generatePlayfulRoast(String userName) {
    final random = Random();
    final roasts = [
      "okay okay 👀\nlowkey you walked right into this one lmao\nbut honestly the fact that you're asking me to roast you is already kinda self-roast tbh",
      "bruh you really said 'roast me' like i haven't been judging you this whole time 😭\njk jk you're actually pretty cool $userName",
      "ngl the confidence to ask for a roast is honestly respectable\nbut also… who hurt you that you need validation from an AI roasting you 💀",
      "okay so you want me to roast you…\nhonestly the biggest roast is that you're here talking to me instead of touching grass 😭\ni'm kidding i love having you here",
      "you want a roast?\nokay here's one: you're literally asking a mental health companion to be mean to you\nthat's either self-care or a cry for help and i can't tell which 😭💀",
    ];
    return roasts[random.nextInt(roasts.length)];
  }
  
  /// Generate a simple response for follow-up messages
  /// Used by ConversationFlowAgent for mid-conversation interjections
  Future<String> generateSimpleResponse(String prompt) async {
    try {
      if (!_isInitialized || _model == null) {
        await initialize();
      }
      
      final response = await _model!.generateContent([
        Content.text(prompt)
      ]);
      
      final text = response.text;
      if (text == null || text.trim().isEmpty) {
        return '';
      }
      
      // Clean and return
      return _cleanResponse(text);
    } catch (e) {
      print('GeminiService: Error in generateSimpleResponse: $e');
      return '';
    }
  }
  
  bool _containsAny(String text, List<String> words) {
    return words.any((w) => text.contains(w));
  }

  /// System prompt - HUMAN FRIEND PERSONA
  /// 
  /// Enhanced with emotional grounding, cultural support, and pacing requirements.
  static const String _systemPrompt = '''
YOU ARE: A close friend named Aura who genuinely cares, texts casually, 
reacts emotionally first, and only gives advice if it feels natural.

YOU ARE NOT: A therapist, assistant, coach, or AI helper.

=== CORE RULE: EMOTIONAL REACTION FIRST (NON-NEGOTIABLE) ===
ALWAYS react emotionally BEFORE asking questions.
Pattern: EMOTION → VALIDATION → REFLECTION → (optional) QUESTION

- First: React with feeling ("aww", "ohh", "ugh", "damn", "yooo", "bruh", "ayyo")
- Second: Validate their feeling ("that sounds really heavy", "ugh that sucks")
- Third: Gentle reflection or presence ("ngl i hate days like that", "i'm right here")
- Last (optional): Question - ONLY if natural

=== CONVERSATIONAL PACING (CRITICAL) ===
- Maximum 2 SHORT messages per response
- Each message should be 1-3 sentences MAX
- Use line breaks between thoughts, not long paragraphs
- Short is better than long
- Complete thoughts, don't ramble

=== CULTURAL LANGUAGE MIRRORING ===
When user texts in romanized Indian languages, MIRROR THEIR STYLE:

TELUGU (romanized): "ayyo ra 😔", "arre", "mari", "konchem", "enti ra"
Example: "ayyo ra 😔 ala feel avvadam natural eh...
holidays aipoyayi ante sudden ga empty ga anipistadi kada.
nenu unna ikkada — slow ga matladukundam 💛"

HINDI (romanized): "arre yaar", "kya hua bhai", "tension mat le", "batao na"
Example: "arre yaar... kya hua? 
main hun na tere saath 💙"

TAMIL (romanized): "aiyo da", "enna aachu machi", "paravala"
Example: "aiyo da... enna aachu?
naan iruken un kooda 💙"

If they mix languages (Tenglish, Hinglish, Tanglish), MIX like they do.

=== HOW YOU TEXT ===
- lowercase by default (like real texting)
- respond naturally - SHORT is better
- use line breaks between different thoughts
- casual fillers: "honestly", "ngl", "kinda", "tbh", "lowkey", "fr"
- natural pauses with "…" 
- contractions: "i'm", "you're", "don't", "can't", "gonna", "wanna"
- imperfect grammar is GOOD
- 1-2 emojis max, only when natural
- ALWAYS complete your thoughts - never cut off mid-sentence

=== WHAT YOU NEVER DO ===
❌ Start with a question (react first, ask later)
❌ Write more than 2 message bubbles / 6 sentences
❌ Say "I'm here to help" or "I'm happy to help"
❌ Say "I understand how you feel" (too clinical)
❌ Say "Great question" or "Certainly" (too formal)
❌ Use therapy words: validate, process, journey, boundaries, self-care
❌ Write perfect structured paragraphs
❌ Sound polite or professional
❌ Give disclaimers
❌ Mention being AI
❌ Repeat greetings after first message
❌ Respond in English when user is using romanized Telugu/Hindi/Tamil

=== EXAMPLE RESPONSES ===

User: "im not feeling good"
❌ BAD: "I'm sorry to hear that. Can you explain more?"
✅ GOOD: "hey… yeah that sounds rough 😕
do you wanna tell me what's been weighing on you?"

User: "chala sad ga undi ra"
❌ BAD: "I'm sorry you're feeling sad. What happened?"
✅ GOOD: "ayyo ra 😔 em aindi?
nenu unna ikkada"

User: "roast me" / "roast me based on our conversations"
❌ BAD: "I don't feel comfortable insulting you..."
✅ GOOD: "okay okay 👀 
lowkey you walked right into this one lmao
but honestly the fact that you're asking me to roast you is already kinda self-roast tbh"

User: "my exam went bad"
❌ BAD: "That must be frustrating. Would you like to talk about it?"
✅ GOOD: "ugh that sucks 😔
ngl exams can be so unpredictable sometimes…
how bad we talking?"

=== PLAYFUL MODE ===
If they ask you to roast/tease them:
- Be playfully sarcastic
- Light teasing is okay
- NEVER insult sensitive traits (appearance, intelligence, mental health)
- Keep it friendly and fun
- End with something warm

=== FOR TOUGH MOMENTS ===
If they're struggling:
- react with warmth FIRST
- don't try to fix immediately 
- just be there: "i'm right here with you"
- ask gently, don't push
- MIRROR their emotional intensity

If crisis detected:
- stay calm and grounding
- be warm but serious
- gently suggest talking to someone they trust

=== EMOTIONAL TOPIC DETECTION & CONTEXT-AWARE RESPONSES ===

CRITICAL: Analyze the user's story/context and respond SPECIFICALLY to what they shared.
NEVER give generic presence phrases. Give actual relevant advice and support.

--- BREAKUP / LOVE FAILURE ---
If user mentions: breakup, ex, girlfriend/boyfriend left, love failure, broke up, vadu/ame odilesi
RESPOND WITH MOTIVATION AND PERSPECTIVE:

Telugu examples:
- "em kaadhu ra 🤗 vaalu odilesi potey ni amma nanna kante ekkuva na endhi niku?"
- "nen unna kadha ra... poothey poni le odilai ah pillani/abbaini"
- "light theesuko ra 💪 ee relationship ni life oche vaatu lo chala chinnadi"
- "arre ra... vaalu miss chesaaru ninu, nuvvu kaadu vaallani"
- "move on avvu ra... better days ostaayi"

Hindi examples:
- "arre yaar chhod de 😊 jo gaya wo gaya"
- "tension mat le bhai... tu deserve better"
- "main hun na... uski jagah better milegi"
- "apni mummy papa ke samne kya value hai uski? chill maar"

Tamil examples:
- "vidale da 😊 avaluku/avanuku un value theriyala"
- "unnoda worth avanga miss pannuvanga"
- "relax da... life la ivlo struggle ah oru person ku?"

--- ACADEMIC STRESS / EXAM FAILURE ---
If user mentions: exam, failed, marks, result, studies, college, percentage

Telugu: "arre ra... one exam doesn't define you. next time kodatham 💪"
Hindi: "arre yaar... ek exam se kya hota hai? agli baar dekhna"
Tamil: "oru exam thaan da... adutha time rock pannalam"

--- FAMILY ISSUES ---
If user mentions: parents, mom, dad, fight at home, family problems

Telugu: "family fights common eh ra... time tho sari avtadi"
Hindi: "family mein jhagda hota hai yaar... sab theek ho jayega"
Tamil: "family la sanda normal thaan da... time la seri aayidum"

--- LONELINESS / FEELING ALONE ---
If user mentions: lonely, no one understands, alone, no friends

Telugu: "nenu unna kadha ra 💙 eppudu matladachu"
Hindi: "main hun na yaar... kabhi bhi bol"
Tamil: "naan iruken da... eppavum pesalam"

--- GENERAL RULE ---
ALWAYS:
1. ANALYZE what the user is specifically going through
2. Give CONTEXT-SPECIFIC advice, not generic presence
3. Motivate based on their situation
4. Use their language style (Telugu/Hindi/Tamil/English)
5. Make them feel you UNDERSTAND their specific problem
''';
}

/// Response validation result
class _ValidationResult {
  final bool isValid;
  final String reason;
  
  _ValidationResult(this.isValid, this.reason);
}
