import '../services/gemini_service.dart';
import '../services/firestore_service.dart';
import '../models/message_model.dart';
import '../config/constants.dart';
import 'emotion_agent.dart';
import 'safety_agent.dart';
import 'memory_agent.dart';
import 'strategy_agent.dart';
import 'humanization_agent.dart';
import 'temporal_context_evaluator.dart';
import 'language_style_agent.dart';

/// Agent Orchestrator
/// Central controller that coordinates all agents for processing user messages
/// 
/// PERSONA: Your close friend who genuinely cares, texts casually, 
/// reacts emotionally first, and only gives advice if it feels natural.
/// 
/// Architecture:
/// 1. Safety Check (crisis detection)
/// 2. TEMPORAL CONTEXT (detect re-entry after long gaps)
/// 3. Emotion Analysis
/// 4. Context & Memory Retrieval
/// 5. Strategy Determination
/// 6. Response Generation (via Gemini)
/// 7. HUMANIZATION (makes response feel like a real friend)
/// 8. Response Validation
/// 9. Storage & Learning
class AgentOrchestrator {
  final GeminiService _geminiService;
  final FirestoreService _firestoreService;
  
  late final EmotionAgent _emotionAgent;
  late final SafetyAgent _safetyAgent;
  late final MemoryAgent _memoryAgent;
  late final StrategyAgent _strategyAgent;
  late final HumanizationAgent _humanizationAgent;
  late final TemporalContextEvaluator _temporalEvaluator;
  late final LanguageStyleAgent _languageStyleAgent;

  bool _isInitialized = false;
  
  // Conversation state tracking
  int _turnCount = 0;
  String? _lastStrategy;
  String? _lastEmotion;
  DateTime? _conversationStarted;
  List<String> _recentTopics = [];
  TemporalContext? _lastTemporalContext;
  int _consecutiveSadMessages = 0;

  AgentOrchestrator({
    required GeminiService geminiService,
    required FirestoreService firestoreService,
  })  : _geminiService = geminiService,
        _firestoreService = firestoreService {
    _emotionAgent = EmotionAgent();
    _safetyAgent = SafetyAgent();
    _memoryAgent = MemoryAgent(_firestoreService);
    _strategyAgent = StrategyAgent();
    _humanizationAgent = HumanizationAgent();
    _temporalEvaluator = TemporalContextEvaluator(_firestoreService);
    _languageStyleAgent = LanguageStyleAgent();
  }

  /// Initialize the orchestrator
  Future<void> initialize() async {
    if (_isInitialized) return;
    
    try {
      print('AgentOrchestrator: Initializing...');
      await _geminiService.initialize();
      _conversationStarted = DateTime.now();
      _isInitialized = true;
      print('AgentOrchestrator: Initialization complete');
    } catch (e) {
      print('AgentOrchestrator: CRITICAL - Initialization failed: $e');
      rethrow;
    }
  }

  /// Process user message and generate response
  /// This is the main entry point for the agent system
  Future<AgentResponse> processMessage({
    required String userMessage,
    required String uid,
    required String conversationId,
    String languageCode = 'en',
    String languageInstruction = '',
    String currentMoodDescription = '',
  }) async {
    _turnCount++;
    print('AgentOrchestrator: Processing message #$_turnCount');
    print('AgentOrchestrator: User message: "${userMessage.substring(0, userMessage.length.clamp(0, 50))}..."');
    print('AgentOrchestrator: Language: $languageCode');
    print('AgentOrchestrator: Current mood from home: $currentMoodDescription');
    
    try {
      await initialize();

      // Step 1: SAFETY CHECK FIRST (highest priority)
      print('AgentOrchestrator: Step 1 - Safety check');
      final crisisResult = _safetyAgent.checkForCrisis(userMessage);
      
      if (crisisResult != null && crisisResult.isCrisis) {
        print('AgentOrchestrator: CRISIS DETECTED - Using safety protocol');
        return await _handleCrisisResponse(
          userMessage: userMessage,
          uid: uid,
          conversationId: conversationId,
          crisisResult: crisisResult,
        );
      }

      // Step 2: TEMPORAL CONTEXT - Detect re-entry after long gaps
      print('AgentOrchestrator: Step 2 - Temporal context evaluation');
      final temporalContext = await _temporalEvaluator.evaluate(
        uid: uid,
        conversationId: conversationId,
      );
      _lastTemporalContext = temporalContext;
      print('AgentOrchestrator: Temporal context: gap=${temporalContext.hoursSinceLastMessage}h, state=${temporalContext.state}, reEntry=${temporalContext.shouldAcknowledgeGap}');

      // GAP CHECK: Reset short-term context on long gaps (48h+)
      if (temporalContext.gapType == TimeGapType.long || temporalContext.gapType == TimeGapType.veryLong) {
        print('AgentOrchestrator: Long gap detected (>48h), resetting short-term context');
        _recentTopics.clear();
        _lastStrategy = null;
        _lastEmotion = null;
        _consecutiveSadMessages = 0;
        // Keep _turnCount to track total relationship depth, or reset? 
        // Usually turnCount tracks current *session* depth for "Greeting" vs "Ongoing". 
        // Since it's a long gap, we should treat it as a new session start (turn 1).
        _turnCount = 1; 
      }

      // Step 3: Analyze emotion
      print('AgentOrchestrator: Step 3 - Emotion analysis');
      final emotion = _emotionAgent.analyzeEmotion(userMessage);
      _lastEmotion = emotion.primaryEmotion;
      print('AgentOrchestrator: Detected emotion: ${emotion.primaryEmotion} (confidence: ${emotion.confidence})');

      // Step 3b: Language detection and topic change tracking
      print('AgentOrchestrator: Step 3b - Language detection and mood tracking');
      
      // Analyze language style
      final languageStyleResult = _languageStyleAgent.analyze(userMessage);
      if (languageStyleResult.isRomanized) {
        print('AgentOrchestrator: Detected language style: ${languageStyleResult.styleName} (confidence: ${languageStyleResult.confidence})');
      }
      
      // We will refine language instruction after getting context (checking for stored style)
      
      // Track consecutive sad messages for topic change
      if (['sad', 'down', 'low', 'lonely', 'hopeless'].contains(emotion.primaryEmotion.toLowerCase())) {
        _consecutiveSadMessages++;
      } else if (['happy', 'excited', 'grateful'].contains(emotion.primaryEmotion.toLowerCase())) {
        _consecutiveSadMessages = 0;
      }
      
      // Detect if user seems annoyed
      final isAnnoyed = _detectAnnoyance(userMessage, emotion);
      
      // Determine if topic change is needed (3+ sad messages or 2+ annoyed messages)
      final shouldChangeTopic = _consecutiveSadMessages >= 3 || isAnnoyed;
      String? topicChangeMessage;
      if (shouldChangeTopic) {
        topicChangeMessage = _getRandomTopicChange();
        _consecutiveSadMessages = 0; // Reset after topic change
        print('AgentOrchestrator: Topic change triggered');
      }
      
      // Step 4: Get context and memory
      print('AgentOrchestrator: Step 4 - Retrieving context');
      final context = await _memoryAgent.getContext(uid);
      
      // Restore language style from storage if needed
      _languageStyleAgent.restoreStyleFromStorage(context.detectedLanguageStyle);
      
      // Check if we need to update stored language style
      // Only update if we detected a non-English style with high confidence, 
      // or if we detected English with very high confidence and previous was different
      final currentStyleName = _languageStyleAgent.getCurrentStyleForStorage();
      if (currentStyleName != null && currentStyleName != context.detectedLanguageStyle) {
        print('AgentOrchestrator: Updating stored language style to: $currentStyleName');
        _firestoreService.updateConversationLanguageStyle(conversationId, currentStyleName);
      }
      
      // Get refined language instruction
      final effectiveLanguageInstruction = _languageStyleAgent.getPromptModifier(languageStyleResult);
      
      // Enhance context
      final enhancedContext = {
        ...context.toMap(),
        'turnCount': _turnCount,
        'conversationDuration': _conversationStarted != null 
            ? DateTime.now().difference(_conversationStarted!).inMinutes 
            : 0,
        'previousStrategy': _lastStrategy,
        'previousEmotion': _lastEmotion,
        'recentTopics': _recentTopics,
        'languageCode': languageCode,
        'languageInstruction': effectiveLanguageInstruction,
        'currentMoodFromHome': currentMoodDescription,
        'temporalContext': temporalContext.toMap(),
        'isReEntry': temporalContext.isReEntry,
        'shouldAcknowledgeGap': temporalContext.shouldAcknowledgeGap,
        'hoursSinceLastMessage': temporalContext.hoursSinceLastMessage,
        'shouldChangeTopic': shouldChangeTopic,
        'topicChangeMessage': topicChangeMessage,
        'detectedLanguage': languageStyleResult.styleName,
      };

      // Step 5: Determine response strategy
      print('AgentOrchestrator: Step 5 - Determining strategy');
      final strategy = _strategyAgent.determineStrategy(
        emotion: emotion,
        crisisResult: crisisResult,
        context: enhancedContext,
      );
      _lastStrategy = strategy.type.name;
      print('AgentOrchestrator: Selected strategy: ${strategy.type.name}');

      // Build strategy modifier
      String strategyModifier = _strategyAgent.getPromptModifier(strategy);
      
      // Add temporal context if needed
      final temporalModifier = _temporalEvaluator.getPromptModifier(temporalContext);
      if (temporalModifier.isNotEmpty) {
        strategyModifier = '$temporalModifier\n\n$strategyModifier';
        print('AgentOrchestrator: Added temporal context to prompt');
      }
      
      // Add topic change instructions if needed
      if (shouldChangeTopic && topicChangeMessage != null) {
        strategyModifier = '''
TOPIC CHANGE MODE:
The user seems stuck in a negative mood loop or is getting annoyed.
Change the topic naturally to lighten the mood.
Use this as a conversation starter: "$topicChangeMessage"
Be friendly and casual about the topic change.
Don't force it - make it feel natural like a friend bringing up something random.

$strategyModifier''';
        print('AgentOrchestrator: Added topic change to prompt');
      }
      
      // Add language instruction if detected (GeminiService handles this too, but adding to strategy for redundancy/clarity)
      if (effectiveLanguageInstruction.isNotEmpty) {
        strategyModifier = '$effectiveLanguageInstruction\n\n$strategyModifier';
        print('AgentOrchestrator: Added language instruction to prompt');
      }

      // Step 6: Generate response with Gemini
      print('AgentOrchestrator: Step 6 - Generating response');
      String response = await _geminiService.generateResponse(
        userMessage: userMessage,
        strategy: strategyModifier,
        context: enhancedContext,
        isCrisis: emotion.isCrisis || emotion.isDistressed,
        styleResult: languageStyleResult,
        styleAgent: _languageStyleAgent,
      );
      print('AgentOrchestrator: Raw response: "${response.substring(0, response.length.clamp(0, 50))}..."');

      // Step 6b: SAFETY VALIDATION ON FULL RESPONSE (BEFORE splitting)
      // Critical: Safety must be checked on the complete response to catch harmful content
      print('AgentOrchestrator: Step 6b - Safety check on FULL response');
      if (!_safetyAgent.isResponseSafe(response)) {
        print('AgentOrchestrator: Response failed safety check, generating safe alternative');
        response = _generateHumanAlternative(emotion, context.userName, userMessage);
        // Skip splitting for safety fallback - already safe and complete
      }

      // Step 7: EMOTIONAL SEVERITY-AWARE RESPONSE POLICY
      // CRITICAL: For emotional heavy topics, MUST send 2-3 complete messages
      print('AgentOrchestrator: Step 7 - Emotional severity & response pacing');
      
      // Classify emotional severity of user's message
      final severity = _classifyEmotionalSeverity(userMessage, emotion);
      print('AgentOrchestrator: Emotional severity: $severity');
      
      List<String> splitMessages;
      
      // Clean meta-text first
      response = _enforceResponseCoherence(response);
      
      if (severity == ResponseSeverity.emotionalHeavy) {
        // EMOTIONAL_HEAVY: Mandatory 2-3 messages, sentence-boundary splitting
        print('AgentOrchestrator: EMOTIONAL_HEAVY detected - mandatory multi-message');
        
        splitMessages = _applySentenceBoundarySplit(
          response, 
          languageStyleResult.styleName,
          minMessages: 2,
          maxMessages: 3,
        );
        
        // Ensure emotional completion and safety
        splitMessages = _ensureSafeEmotionalCompletion(
          splitMessages, 
          languageStyleResult.styleName,
          userMessage,
        );
        
      } else if (languageStyleResult.isRomanized) {
        // Romanized languages: apply emotional micro-splits (1-3 messages)
        print('AgentOrchestrator: Romanized language - emotional micro-splits');
        
        splitMessages = _applySentenceBoundarySplit(
          response, 
          languageStyleResult.styleName,
          minMessages: 1,
          maxMessages: 3,
        );
        
        splitMessages = _ensureEmotionalCompletion(splitMessages, languageStyleResult.styleName);
        
      } else if (emotion.isCrisis || emotion.isDistressed) {
        // Crisis: single coherent supportive message
        splitMessages = [response];
      } else {
        // English: allow minimal splitting (max 2)
        splitMessages = _languageStyleAgent.splitResponse(response, true);
        if (splitMessages.length > 2) {
          splitMessages = [
            splitMessages.sublist(0, splitMessages.length ~/ 2).join(' '),
            splitMessages.sublist(splitMessages.length ~/ 2).join(' '),
          ];
        }
      }
      
      print('AgentOrchestrator: Final message count: ${splitMessages.length}');

      // Step 8: HUMANIZATION - Transform response to feel like a real friend
      print('AgentOrchestrator: Step 8 - Humanizing response');
      
      // If we have multiple messages, humanize each one
      List<String> finalMessages = [];
      String finalSingleResponse = response;
      
      if (splitMessages.length > 1) {
        for (final msg in splitMessages) {
          // Skip if empty
          if (msg.trim().isEmpty) continue;
          
          final humanized = await _humanizationAgent.humanize(
            text: msg,
            emotion: emotion.primaryEmotion,
            strategy: strategy.type.name,
            isReEntry: temporalContext.isReEntry,
            isRomanized: languageStyleResult.isRomanized,
          );
          finalMessages.add(humanized);
        }
        // Use the combined messages as the single text fallback/log
        finalSingleResponse = finalMessages.join('\n');
      } else {
        // Single message path
        String humanizedResponse = await _humanizationAgent.humanize(
          text: response,
          emotion: emotion.primaryEmotion,
          strategy: strategy.type.name,
          isReEntry: temporalContext.isReEntry,
          isRomanized: languageStyleResult.isRomanized,
        );
        finalMessages.add(humanizedResponse);
        finalSingleResponse = humanizedResponse;
      }

      // Prepend re-entry acknowledgment if needed (only to first message)
      if (temporalContext.shouldAcknowledgeGap) {
        // Use first message for ack
        String firstMsg = finalMessages.isNotEmpty ? finalMessages[0] : finalSingleResponse;
        
        final ackResponse = _ensureReEntryAcknowledgment(
          firstMsg, 
          temporalContext,
          context.userName
        );
        
        if (ackResponse != firstMsg) {
          if (finalMessages.isNotEmpty) {
            finalMessages[0] = ackResponse;
            finalSingleResponse = finalMessages.join('\n');
          } else {
            finalSingleResponse = ackResponse;
            finalMessages.add(ackResponse);
          }
        }
      }
      
      // Step 8b: LANGUAGE-LEAK GUARD (CRITICAL for mental health trust)
      // Detect and block English-only responses when user is speaking non-English
      print('AgentOrchestrator: Step 8b - Language leak guard');
      if (languageStyleResult.isRomanized) {
        finalMessages = _applyLanguageLeakGuard(
          finalMessages, 
          languageStyleResult.styleName,
          emotion.primaryEmotion,
        );
        finalSingleResponse = finalMessages.join('\n');
        print('AgentOrchestrator: Applied language leak guard for ${languageStyleResult.styleName}');
      }

      // Step 9: Store messages and mood
      print('AgentOrchestrator: Step 9 - Storing messages');
       await _storeMessages(
        conversationId: conversationId,
        userMessage: userMessage,
        agentMessages: finalMessages.isNotEmpty ? finalMessages : [finalSingleResponse],
        emotion: emotion,
      );

      await _memoryAgent.storeMood(
        uid: uid,
        emotion: emotion.primaryEmotion,
        confidence: emotion.confidence,
      );
      
      // Step 9b: Extract and save user's name if mentioned
      _extractAndSaveUserName(userMessage, uid, context.userName);
      
      // Track topics for context
      _extractAndTrackTopics(userMessage);

      print('AgentOrchestrator: Message processing complete');
      return AgentResponse(
        text: finalSingleResponse,
        messages: finalMessages,
        emotion: emotion,
        strategy: strategy.type.name,
        isCrisis: false,
        temporalContext: temporalContext,
        detectedLanguageStyle: languageStyleResult.styleName,
      );
      
    } catch (e) {
      print('AgentOrchestrator: ERROR during processing: $e');
      
      // Retrieve userName if available, otherwise default
      String userName = 'friend';
      // Try to get detected style from state if available
      // Note: userMessage is available here
      
      // Analyze style again just in case (safe, local op)
      final styleResultFallback = _languageStyleAgent.analyze(userMessage);
      
      // Generate a human-like error response using Multilingual Fallback
      final errorResponse = _languageStyleAgent.getFallbackResponse(
        styleResult: styleResultFallback,
        emotion: 'neutral', // Default for error
        isHighLoad: false, // Assume not high load if we crashed early
        userName: userName,
      );
      
      // Still try to store the messages
      try {
        await _storeMessages(
          conversationId: conversationId,
          userMessage: userMessage,
          agentMessages: [errorResponse],
          emotion: EmotionData(
            primaryEmotion: 'neutral',
            confidence: 0.5,
            isCrisis: false,
            isDistressed: false,
          ),
        );
      } catch (storeError) {
        print('AgentOrchestrator: Failed to store messages: $storeError');
      }
      
      return AgentResponse(
        text: errorResponse,
        messages: [errorResponse],
        emotion: EmotionData(
          primaryEmotion: 'neutral',
          confidence: 0.5,
          isCrisis: false,
          isDistressed: false,
        ),
        strategy: 'recovery',
        isCrisis: false,
        detectedLanguageStyle: styleResultFallback.styleName,
      );
    }
  }

  /// Ensure response has re-entry acknowledgment when needed
  String _ensureReEntryAcknowledgment(String response, TemporalContext context, String userName) {
    // Check if response already starts with a re-entry acknowledgment
    final lowerResponse = response.toLowerCase();
    final hasAcknowledgment = _containsReEntryPhrase(lowerResponse);
    
    if (hasAcknowledgment) {
      print('AgentOrchestrator: Response already contains re-entry acknowledgment');
      return response;
    }
    
    // Prepend appropriate re-entry message
    final reEntryMessage = _temporalEvaluator.getReEntryMessage(context.reEntryStyle!, userName);
    
    // For very long gaps, we might want to use the re-entry message alone
    if (context.gapType == TimeGapType.veryLong || context.gapType == TimeGapType.long) {
      // Sometimes use just the re-entry, sometimes prepend
      if (response.length < 50) {
        // Short response - combine them
        return '$reEntryMessage\n\n$response';
      } else {
        // Longer response - use re-entry as opener, then the response
        return '$reEntryMessage\n\n$response';
      }
    }
    
    // For medium gaps, just prepend lightly
    return '$reEntryMessage $response';
  }

  /// Check if response contains re-entry phrases
  bool _containsReEntryPhrase(String text) {
    final reEntryPhrases = [
      'been a while',
      'long time',
      'where have you been',
      'missed you',
      'where\'d you',
      'haven\'t heard',
      'you\'re back',
      'look who\'s back',
      'stranger',
      'disappear',
      'long time no see',
    ];
    
    return reEntryPhrases.any((phrase) => text.contains(phrase));
  }
  
  /// Handle crisis response with extra care
  Future<AgentResponse> _handleCrisisResponse({
    required String userMessage,
    required String uid,
    required String conversationId,
    required CrisisResult crisisResult,
  }) async {
    final context = await _memoryAgent.getContext(uid);
    
    // For crisis, use the safety agent's expert response but humanize it gently
    String safeResponse = _safetyAgent.getSafeResponse(
      userMessage: userMessage,
      severity: crisisResult.severity,
      userName: context.userName,
    );
    
    // Soft humanization for crisis (maintain warmth but don't over-casualize)
    safeResponse = await _humanizationAgent.humanize(text: safeResponse, isCrisis: true);

    // Store the interaction
    await _storeMessages(
      conversationId: conversationId,
      userMessage: userMessage,
      agentMessages: [safeResponse],
      emotion: EmotionData(
        primaryEmotion: 'distress',
        confidence: 0.95,
        isCrisis: true,
        isDistressed: true,
      ),
    );

    // Store mood
    await _memoryAgent.storeMood(
      uid: uid,
      emotion: 'distress',
      confidence: 0.95,
      trigger: 'crisis_detected',
    );

    return AgentResponse(
      text: safeResponse,
      emotion: EmotionData(
        primaryEmotion: 'distress',
        confidence: 0.95,
        isCrisis: true,
        isDistressed: true,
      ),
      strategy: AppConstants.strategyCrisis,
      isCrisis: true,
    );
  }
  
  /// Generate a human-like alternative when response fails safety check
  String _generateHumanAlternative(EmotionData emotion, String userName, String userMessage) {
    final lowered = userMessage.toLowerCase();
    
    if (emotion.isDistressed || emotion.primaryEmotion == 'sad') {
      return "aww $userName… that sounds really heavy.\nhonestly i'm just glad you're talking about it.\ni'm right here with you";
    }
    if (emotion.primaryEmotion == 'anxious') {
      return "hey hey, take a breath with me okay?\nyou're not alone in this… i got you";
    }
    if (emotion.primaryEmotion == 'happy') {
      return "yooo that's amazing!!\nokay wait tell me everything";
    }
    if (lowered.contains('?')) {
      return "hmm that's a good question…\nlet me think about this with you";
    }
    
    return "ohh i hear you…\nthanks for sharing that with me";
  }
  
  /// Get a human-like error response
  String _getHumanErrorResponse(String userMessage) {
    final lowered = userMessage.toLowerCase();
    
    // Make it sound like thinking/processing, not an error
    if (lowered.contains('?')) {
      return "hmm let me think about that for a sec…\nactually what made you ask that?";
    }
    if (lowered.length > 100) {
      return "okay wow there's a lot there…\nwhich part is weighing on you the most rn?";
    }
    
    return "sorry my brain is being slow rn lol\ncan you say that again?";
  }
  
  /// Extract and save user's name from message if provided
  void _extractAndSaveUserName(String message, String uid, String currentName) {
    final lowered = message.toLowerCase();
    String? extractedName;
    
    // Patterns for name introduction in various languages
    // English patterns
    final englishPatterns = [
      RegExp(r"(?:my name is|i'm|i am|call me|name's|this is)\s+([A-Za-z]{2,15})", caseSensitive: false),
      RegExp(r"^([A-Za-z]{2,15})\s+(?:here|speaking)$", caseSensitive: false),
    ];
    
    // Hindi patterns (romanized)
    final hindiPatterns = [
      RegExp(r"(?:mera naam|mera name|main|mai)\s+([A-Za-z]{2,15})", caseSensitive: false),
      RegExp(r"naam\s+([A-Za-z]{2,15})\s+(?:hai|he|h)", caseSensitive: false),
    ];
    
    // Try English patterns first
    for (final pattern in englishPatterns) {
      final match = pattern.firstMatch(message);
      if (match != null && match.groupCount >= 1) {
        final potentialName = match.group(1)?.trim();
        if (potentialName != null && _isValidName(potentialName)) {
          extractedName = _capitalizeName(potentialName);
          break;
        }
      }
    }
    
    // Try Hindi patterns if no English match
    if (extractedName == null) {
      for (final pattern in hindiPatterns) {
        final match = pattern.firstMatch(message);
        if (match != null && match.groupCount >= 1) {
          final potentialName = match.group(1)?.trim();
          if (potentialName != null && _isValidName(potentialName)) {
            extractedName = _capitalizeName(potentialName);
            break;
          }
        }
      }
    }
    
    // If we found a name and it's different from current, save it
    if (extractedName != null && 
        extractedName.isNotEmpty && 
        extractedName.toLowerCase() != currentName.toLowerCase() &&
        currentName == 'friend') {
      print('AgentOrchestrator: Detected user name: "$extractedName" (was: "$currentName")');
      _firestoreService.updateUserName(uid, extractedName);
    }
  }
  
  /// Check if a string is a valid name
  bool _isValidName(String name) {
    // Filter out common non-name words
    final invalidWords = [
      'hey', 'hi', 'hello', 'yo', 'okay', 'ok', 'thanks', 'thank', 
      'please', 'sorry', 'yes', 'no', 'maybe', 'like', 'just',
      'that', 'this', 'what', 'which', 'who', 'how', 'why',
      'the', 'and', 'but', 'for', 'not', 'with', 'are', 'was',
      'can', 'will', 'would', 'could', 'should', 'your', 'you',
      'mai', 'main', 'mera', 'tera', 'tum', 'aap', 'hum',
    ];
    
    return !invalidWords.contains(name.toLowerCase()) && 
           name.length >= 2 && 
           name.length <= 15;
  }
  
  /// Capitalize first letter of name
  String _capitalizeName(String name) {
    if (name.isEmpty) return name;
    return name[0].toUpperCase() + name.substring(1).toLowerCase();
  }
  
  /// LANGUAGE-LEAK GUARD: Detect and fix English-only responses for non-English users
  /// This is CRITICAL for mental health trust - random English destroys immersion
  List<String> _applyLanguageLeakGuard(
    List<String> messages,
    String languageStyle,
    String emotion,
  ) {
    final guardedMessages = <String>[];
    
    for (final msg in messages) {
      // Check if message is purely English (no romanized words detected)
      if (_isPurelyEnglish(msg) && languageStyle != 'english') {
        print('AgentOrchestrator: LANGUAGE LEAK DETECTED - replacing English "$msg"');
        
        // Replace with language-native fallback
        final fallback = _getLanguageNativeFallback(languageStyle, emotion);
        guardedMessages.add(fallback);
      } else {
        guardedMessages.add(msg);
      }
    }
    
    return guardedMessages;
  }
  
  /// Check if message is purely English (contains no romanized Telugu/Hindi/Tamil words)
  bool _isPurelyEnglish(String message) {
    final lower = message.toLowerCase();
    
    // Common romanized markers that indicate non-English
    final romanizedMarkers = [
      // Telugu
      'ra', 'na', 'em', 'enti', 'nenu', 'nuvvu', 'ela', 'undi', 'chesthunna',
      'ayyo', 'arre', 'mari', 'konchem', 'cheppu', 'unna',
      // Hindi  
      'yaar', 'bhai', 'kya', 'hai', 'nahi', 'mujhe', 'tujhe', 'dekh', 'bata',
      'arre', 'oye', 'accha', 'theek', 'kaise', 'haan', 'aur',
      // Tamil
      'da', 'di', 'enna', 'sollu', 'paaru', 'naan', 'nee', 'inga', 'anga',
      'aiyo', 'dei', 'machan', 'seri', 'romba',
    ];
    
    // If message contains any romanized markers, it's not purely English
    for (final marker in romanizedMarkers) {
      // Check for word boundaries
      if (RegExp('\\b$marker\\b').hasMatch(lower)) {
        return false;
      }
    }
    
    // Also check for common English-only fillers that indicate leakage
    final englishOnlyMarkers = [
      'lol sorry', 'btw random', 'oh wait', 'actually you know',
      'hmm now i\'m curious', 'that reminds me',
    ];
    
    for (final marker in englishOnlyMarkers) {
      if (lower.contains(marker)) {
        return true; // This is an English-only filler that leaked
      }
    }
    
    return false; // Default: assume it's okay
  }
  
  /// Get language-native fallback response
  String _getLanguageNativeFallback(String languageStyle, String emotion) {
    final isLow = ['sad', 'lonely', 'anxious', 'stressed'].contains(emotion.toLowerCase());
    
    switch (languageStyle) {
      case 'romanizedTelugu':
      case 'mixedTelugu':
        return isLow 
            ? 'nenu ikkade unna ra... cheppu enti vishayam 💙'
            : 'hmm interesting ra...';
      case 'romanizedHindi':
      case 'mixedHindi':
        return isLow
            ? 'main yahan hun tere saath... bata kya hua 💙'
            : 'hmm interesting yaar...';
      case 'romanizedTamil':
      case 'mixedTamil':
        return isLow
            ? 'naan iruken un kooda da... solu enna vishayam 💙'
            : 'hmm interesting da...';
      default:
        return 'hmm...';
    }
  }
  
  /// RESPONSE COHERENCE CONTRACT: Clean and merge response into single coherent message
  /// Removes: meta-text, self-referential comments, disconnected thoughts
  /// This is CRITICAL for mental health UX - fragmented responses destroy trust
  String _enforceResponseCoherence(String response) {
    // List of meta-text patterns to REMOVE completely
    final metaTextPatterns = [
      // English fillers that leak
      RegExp(r'\bidk though\b', caseSensitive: false),
      RegExp(r'\bbtw random\b', caseSensitive: false),
      RegExp(r'\bbtw random thought\b', caseSensitive: false),
      RegExp(r'\blol sorry\b', caseSensitive: false),
      RegExp(r"\bhmm now i'?m curious\b", caseSensitive: false),
      RegExp(r'\boh wait that reminds me\b', caseSensitive: false),
      RegExp(r'\bactually you know what\b', caseSensitive: false),
      RegExp(r'\bhave you told anyone else about this\?\s*', caseSensitive: false),
      RegExp(r'\bwhat do you think about it now\?\s*', caseSensitive: false),
      RegExp(r'\bhow did that make you feel though\?\s*', caseSensitive: false),
      // Self-referential
      RegExp(r'\bi keep thinking about this\b', caseSensitive: false),
      RegExp(r'\bthat reminds me of something\b', caseSensitive: false),
      // Generic filler questions
      RegExp(r"\bwhat'?s on your mind today\b", caseSensitive: false),
    ];
    
    String cleaned = response;
    
    // Remove all meta-text patterns
    for (final pattern in metaTextPatterns) {
      cleaned = cleaned.replaceAll(pattern, '');
    }
    
    // Merge multiple lines into coherent single response
    final lines = cleaned.split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && l.length > 3) // Filter out tiny fragments
        .toList();
    
    // If we have multiple lines, merge them smartly
    if (lines.length > 1) {
      // Keep first 2 meaningful lines max
      cleaned = lines.take(2).join(' ');
    } else if (lines.length == 1) {
      cleaned = lines[0];
    }
    
    // Clean up double spaces and punctuation
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'\.\.+'), '…');
    cleaned = cleaned.replaceAll(RegExp(r'\s+([,.!?])'), r'$1');
    
    // Ensure not empty
    if (cleaned.trim().isEmpty) {
      return 'hmm...';
    }
    
    return cleaned.trim();
  }
  
  /// EMOTIONAL MICRO-SPLIT: Split response into 2-3 emotionally connected messages
  /// This creates natural conversational pacing like a friend texting
  List<String> _applyEmotionalMicroSplit(String response, String emotion, String languageStyle) {
    // Only split if response is substantial enough
    if (response.length < 40) {
      return [response];
    }
    
    // Check if this is an emotional response that benefits from pacing
    final isEmotional = ['sad', 'lonely', 'anxious', 'stressed', 'happy', 'excited']
        .contains(emotion.toLowerCase());
    
    if (!isEmotional && response.length < 80) {
      return [response];
    }
    
    // Natural split points for romanized languages
    final splitPatterns = [
      // Sentence enders
      RegExp(r'([।\.!?…])\s+'),
      // Emotional conjunction points
      RegExp(r'\s+(ante|mari|kani|ledu|ra|na|da)\s+', caseSensitive: false),
      // Hindi conjunctions
      RegExp(r'\s+(toh|lekin|aur|bhai|yaar)\s+', caseSensitive: false),
    ];
    
    List<String> parts = [response];
    
    // Try each pattern until we get good splits
    for (final pattern in splitPatterns) {
      if (parts.length >= 2 && parts.length <= 3) break;
      
      final newParts = <String>[];
      for (final part in parts) {
        final matches = pattern.allMatches(part);
        if (matches.isNotEmpty && part.length > 40) {
          // Split at first good point
          final match = matches.first;
          final before = part.substring(0, match.end).trim();
          final after = part.substring(match.end).trim();
          if (before.length > 15 && after.length > 10) {
            newParts.add(before);
            newParts.add(after);
          } else {
            newParts.add(part);
          }
        } else {
          newParts.add(part);
        }
      }
      parts = newParts;
    }
    
    // Cap at 3 messages
    if (parts.length > 3) {
      parts = [
        parts[0],
        parts.sublist(1, parts.length - 1).join(' '),
        parts.last,
      ];
    }
    
    // Filter empty parts
    parts = parts.where((p) => p.trim().isNotEmpty).toList();
    
    // Ensure at least 1 message
    if (parts.isEmpty) {
      return [response];
    }
    
    print('AgentOrchestrator: Emotional micro-split created ${parts.length} parts');
    return parts;
  }
  
  /// EMOTIONAL COMPLETION VALIDATOR: Ensure no message ends with dangling phrase
  /// This prevents "emaina cheppalani" type incomplete endings
  List<String> _ensureEmotionalCompletion(List<String> messages, String languageStyle) {
    if (messages.isEmpty) return messages;
    
    // Dangling phrases that should NEVER end a turn
    final danglingPhrases = [
      // Telugu
      'cheppalani', 'cheppali ante', 'artham avtundi', 'anipisthe',
      'anipistundi', 'unte', 'ante', 'kada', 'le', 'na',
      // Hindi  
      'batana', 'kehna', 'samjha', 'pata hai', 'toh',
      // General
      '...', '…',
    ];
    
    // Presence/reassurance completers
    final completers = {
      'romanizedTelugu': 'nenu ikkade unna 💛',
      'mixedTelugu': 'nenu ikkade unna 💛',
      'romanizedHindi': 'main yahan hun 💛',
      'mixedHindi': 'main yahan hun 💛',
      'romanizedTamil': 'naan iruken da 💛',
      'mixedTamil': 'naan iruken da 💛',
    };
    
    final lastMessage = messages.last.trim().toLowerCase();
    
    // Check if last message ends with dangling phrase
    bool isDangling = false;
    for (final phrase in danglingPhrases) {
      if (lastMessage.endsWith(phrase) || lastMessage.endsWith('$phrase.') || lastMessage.endsWith('$phrase…')) {
        isDangling = true;
        break;
      }
    }
    
    // If dangling, add a presence completer
    if (isDangling && messages.length < 3) {
      final completer = completers[languageStyle] ?? '💛';
      print('AgentOrchestrator: Adding emotional completer for dangling phrase');
      return [...messages, completer];
    }
    
    return messages;
  }
  
  /// RESPONSE SEVERITY CLASSIFIER
  /// Detects EMOTIONAL_HEAVY topics that require mandatory 2-3 message handling
  ResponseSeverity _classifyEmotionalSeverity(String message, EmotionData emotion) {
    final lower = message.toLowerCase();
    
    // EMOTIONAL_HEAVY triggers - breakups, crying, life waste, hopelessness
    final heavyTriggers = [
      // Breakup / Love failure
      'breakup', 'broke up', 'break up', 'ex', 'odilesi', 'vadilesi', 'poyindi',
      'left me', 'dumped', 'cheated', 'relationship end',
      // Crying / Deep sadness
      '😭', '😢', '🥺', 'crying', 'tears', 'edchesa', 'edusta', 'edchanu',
      // Life waste / Hopelessness  
      'life waste', 'pointless', 'no point', 'brathakadam', 'jeevitham waste',
      'sacchip', 'chachipotha', 'vaddhu', 'em leni', 'worthless',
      // Depression indicators
      'hopeless', 'give up', 'cant anymore', 'too much', 'bharaledhu',
      'pain', 'hurt', 'suffering', 'bhadha', 'badhaga',
      // Death-adjacent (but not crisis-level)
      'tired of life', 'no energy left', 'empty inside',
    ];
    
    // Check for heavy triggers
    for (final trigger in heavyTriggers) {
      if (lower.contains(trigger)) {
        return ResponseSeverity.emotionalHeavy;
      }
    }
    
    // Also classify based on emotion detection
    if (emotion.primaryEmotion.toLowerCase() == 'hopeless' ||
        emotion.primaryEmotion.toLowerCase() == 'despair' ||
        emotion.isDistressed) {
      return ResponseSeverity.emotionalHeavy;
    }
    
    // Default: normal severity
    return ResponseSeverity.normal;
  }
  
  /// SENTENCE-BOUNDARY SPLITTING (NEVER cut mid-sentence)
  /// Splits ONLY on complete sentence boundaries
  List<String> _applySentenceBoundarySplit(
    String response,
    String languageStyle, {
    required int minMessages,
    required int maxMessages,
  }) {
    if (response.length < 30) {
      return [response]; // Too short to split
    }
    
    // Natural sentence boundaries for different languages
    final sentenceEnders = RegExp(r'([.!?।…])\s+');
    
    // Telugu/Hindi natural closures that can serve as boundaries
    final naturalClosures = RegExp(
      r'\b(ra|le|na|da|kada|emo|undi|hai|yaar|bhai)\s*[.!?,…]?\s+',
      caseSensitive: false,
    );
    
    // Find all potential split points
    List<int> splitPoints = [];
    
    // Sentence enders
    for (final match in sentenceEnders.allMatches(response)) {
      splitPoints.add(match.end);
    }
    
    // Natural language closures
    for (final match in naturalClosures.allMatches(response)) {
      // Only if substantial content before
      if (match.end > 25 && match.end < response.length - 15) {
        splitPoints.add(match.end);
      }
    }
    
    // Sort and deduplicate
    splitPoints = splitPoints.toSet().toList()..sort();
    
    // If no good split points, return as single message
    if (splitPoints.isEmpty) {
      return [response];
    }
    
    // Build messages using split points
    List<String> messages = [];
    int lastEnd = 0;
    
    for (final point in splitPoints) {
      if (messages.length >= maxMessages - 1) break;
      
      final segment = response.substring(lastEnd, point).trim();
      if (segment.length > 15) { // Minimum meaningful segment
        messages.add(segment);
        lastEnd = point;
      }
    }
    
    // Add remaining content
    if (lastEnd < response.length) {
      final remaining = response.substring(lastEnd).trim();
      if (remaining.isNotEmpty) {
        messages.add(remaining);
      }
    }
    
    // Ensure minimum messages
    if (messages.length < minMessages && messages.isNotEmpty) {
      // If we have just one message but need 2+, try to find any break point
      if (messages.length == 1 && minMessages >= 2) {
        final single = messages[0];
        final midPoint = single.length ~/ 2;
        
        // Find break point near middle
        int breakAt = single.lastIndexOf(' ', midPoint);
        if (breakAt > 15 && breakAt < single.length - 15) {
          messages = [
            single.substring(0, breakAt).trim(),
            single.substring(breakAt).trim(),
          ];
        }
      }
    }
    
    // Cap at maxMessages
    if (messages.length > maxMessages) {
      messages = messages.take(maxMessages).toList();
    }
    
    // Filter empty messages
    messages = messages.where((m) => m.trim().isNotEmpty).toList();
    
    // Ensure at least one message
    if (messages.isEmpty) {
      return [response];
    }
    
    return messages;
  }
  
  /// SAFE EMOTIONAL COMPLETION GUARANTEE
  /// Never end on incomplete/dangerous phrases, always add emotional closure
  List<String> _ensureSafeEmotionalCompletion(
    List<String> messages, 
    String languageStyle,
    String userMessage,
  ) {
    if (messages.isEmpty) return messages;
    
    // DANGEROUS endings that MUST NEVER appear as final message
    final dangerousEndings = [
      // Telugu incomplete
      'sacchip', 'chachipotha', 'potha', 'brathakadam', 'inkaa',
      'cheppalani', 'ante', 'unte', 'kani', 'mari',
      // Hindi incomplete  
      'marna', 'khatam', 'marjaunga', 'kehna chahta', 'batana',
      // General
      '...', '…', 'because', 'so', 'but',
    ];
    
    // Check last message for dangerous endings
    final lastMsg = messages.last.trim().toLowerCase();
    bool isDangerous = false;
    
    for (final ending in dangerousEndings) {
      if (lastMsg.endsWith(ending) || lastMsg.contains(ending)) {
        isDangerous = true;
        break;
      }
    }
    
    // Also check if message is suspiciously short (likely truncated)
    if (messages.last.trim().length < 15) {
      isDangerous = true;
    }
    
    // If dangerous, add safety completion
    if (isDangerous && messages.length < 3) {
      // Detect if breakup context
      final isBreakup = userMessage.toLowerCase().contains('break') ||
          userMessage.toLowerCase().contains('ex') ||
          userMessage.toLowerCase().contains('odilesi');
      
      String safetyCompletion;
      if (isBreakup) {
        safetyCompletion = _getBreakupSafetyCompletion(languageStyle);
      } else {
        safetyCompletion = _getEmotionalSafetyCompletion(languageStyle);
      }
      
      print('AgentOrchestrator: Adding safety completion for dangerous ending');
      return [...messages, safetyCompletion];
    }
    
    return messages;
  }
  
  String _getBreakupSafetyCompletion(String languageStyle) {
    switch (languageStyle) {
      case 'romanizedTelugu':
      case 'mixedTelugu':
        return 'em kaadhu ra 💪 vaalu miss chesaaru ninu... nuvvu safe ga undu';
      case 'romanizedHindi':
      case 'mixedHindi':
        return 'koi nahi yaar 💪 tu deserve better... chill maar';
      case 'romanizedTamil':
      case 'mixedTamil':
        return 'paravala da 💪 nalla vishayam varum... relax';
      default:
        return "you'll be okay 💪 i'm here for you";
    }
  }
  
  String _getEmotionalSafetyCompletion(String languageStyle) {
    switch (languageStyle) {
      case 'romanizedTelugu':
      case 'mixedTelugu':
        return 'nuvvu safe ra 💙 nenu ikkade unna... eppudu matladachu';
      case 'romanizedHindi':
      case 'mixedHindi':
        return 'tu safe hai yaar 💙 main yahan hun... kabhi bhi bol';
      case 'romanizedTamil':
      case 'mixedTamil':
        return 'nee safe da 💙 naan iruken... eppavum pesalam';
      default:
        return "you're safe 💙 i'm right here... always";
    }
  }
  
  /// Extract and track topics from user message
  void _extractAndTrackTopics(String message) {
    final lowered = message.toLowerCase();
    
    // Simple topic extraction
    final topics = <String>[];
    if (lowered.contains('work') || lowered.contains('job')) topics.add('work');
    if (lowered.contains('school') || lowered.contains('study')) topics.add('school');
    if (lowered.contains('family') || lowered.contains('mom') || lowered.contains('dad')) topics.add('family');
    if (lowered.contains('friend')) topics.add('friends');
    if (lowered.contains('relationship') || lowered.contains('partner')) topics.add('relationship');
    if (lowered.contains('sleep') || lowered.contains('tired')) topics.add('sleep');
    if (lowered.contains('music') || lowered.contains('song')) topics.add('music');
    
    _recentTopics.addAll(topics);
    if (_recentTopics.length > 10) {
      _recentTopics = _recentTopics.sublist(_recentTopics.length - 10);
    }
  }

  /// Store messages to Firestore
  Future<void> _storeMessages({
    required String conversationId,
    required String userMessage,
    required List<String> agentMessages,
    required EmotionData emotion,
  }) async {
    // Store user message
    await _firestoreService.addMessage(
      conversationId: conversationId,
      text: userMessage,
      sender: AppConstants.senderUser,
      emotion: emotion,
    );

    // Store agent messages
    for (final msg in agentMessages) {
      // Add slight delay to ensure order and realism
      await Future.delayed(const Duration(milliseconds: 100));
      await _firestoreService.addMessage(
        conversationId: conversationId,
        text: msg,
        sender: AppConstants.senderAgent,
      );
    }
  }

  /// Get conversation context for display
  Future<Map<String, dynamic>> getContextSummary(String uid) async {
    final context = await _memoryAgent.getContext(uid);
    final patterns = await _memoryAgent.getEmotionalPatterns(uid);

    return {
      'userName': context.userName,
      'dominantMood': patterns.dominantMood,
      'trend': patterns.recentTrend,
      'hasConcerns': patterns.hasConcerningPatterns,
      'turnCount': _turnCount,
      'recentTopics': _recentTopics,
      'lastTemporalContext': _lastTemporalContext?.toMap(),
    };
  }
  
  /// Reset conversation state (call when starting new conversation)
  void resetConversation() {
    _turnCount = 0;
    _lastStrategy = null;
    _lastEmotion = null;
    _conversationStarted = DateTime.now();
    _recentTopics = [];
    _lastTemporalContext = null;
    _consecutiveSadMessages = 0;
    print('AgentOrchestrator: Conversation state reset');
  }
  
  /// Get re-entry phrase from evaluator
  String _getReEntryPhrase(TemporalContext context) {
    if (context.reEntryStyle == null) return '';
    // Use the evaluator to get a random message for this style
    // We pass "friend" as default name since we just want the phrase mostly
    // The evaluator handles name replacement if needed
    return _temporalEvaluator.getReEntryMessage(context.reEntryStyle!, 'friend');
  }

  // ============== ANNOYANCE DETECTION ==============
  
  /// Detect if user seems annoyed or frustrated
  bool _detectAnnoyance(String message, EmotionData emotion) {
    final lowered = message.toLowerCase();
    
    // Direct annoyance indicators
    final annoyanceWords = [
      'annoyed', 'annoying', 'frustrated', 'irritated', 'ugh',
      'whatever', 'fine', 'okay fine', 'leave me alone',
      'stop', 'not now', 'dont want to talk', 'don\'t want',
      'not in the mood', 'drop it', 'enough', 'stop asking',
      'irritating', 'boring', 'bored', 'same thing',
    ];
    
    for (final word in annoyanceWords) {
      if (lowered.contains(word)) return true;
    }
    
    // Short dismissive responses
    if (message.length < 5 && ['ok', 'okay', 'fine', 'k', 'hmm', 'mhm', 'idk', 'nothing'].contains(lowered.trim())) {
      return true;
    }
    
    // Emotion indicates frustration
    if (['frustrated', 'annoyed', 'angry'].contains(emotion.primaryEmotion.toLowerCase())) {
      return true;
    }
    
    return false;
  }
  
  // ============== TOPIC CHANGE ==============
  
  /// Get a random topic change message
  String _getRandomTopicChange() {
    final allTopics = [
      ...AppConstants.topicChangeMovies,
      ...AppConstants.topicChangeSeries,
      ...AppConstants.topicChangeSports,
      ...AppConstants.topicChangeMusic,
      ...AppConstants.topicChangeGeneral,
    ];
    
    allTopics.shuffle();
    return allTopics.first;
  }
}

/// Agent response result
class AgentResponse {
  final String text;
  final EmotionData emotion;
  final String strategy;
  final bool isCrisis;
  final TemporalContext? temporalContext;
  final List<String> messages; // For split messages
  final String? detectedLanguageStyle; // For language-aware follow-ups

  AgentResponse({
    required this.text,
    required this.emotion,
    required this.strategy,
    required this.isCrisis,
    this.temporalContext,
    this.messages = const [],
    this.detectedLanguageStyle,
  });
}

/// Response severity classification for emotional handling
enum ResponseSeverity {
  /// Normal conversational messages
  normal,
  /// Emotional heavy topics requiring 2-3 messages with safety completion
  /// Triggers: breakups, crying, life waste, hopelessness
  emotionalHeavy,
}

