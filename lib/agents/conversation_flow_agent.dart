import 'dart:async';
import 'dart:math';
import '../services/firestore_service.dart';
import '../services/gemini_service.dart';
import '../models/message_model.dart';
import '../config/constants.dart';

/// Conversation Flow Agent
/// Makes conversations feel natural and two-sided by:
/// 1. Scheduling follow-up messages after agent responses
/// 2. Adding spontaneous thoughts/questions mid-conversation
/// 3. Reacting to conversation topics with additional input
/// 
/// This mimics how real friends text - they don't just respond and wait,
/// they sometimes send multiple messages, follow-up thoughts, or additional questions.
class ConversationFlowAgent {
  final FirestoreService _firestoreService;
  final GeminiService _geminiService;
  final Random _random = Random();
  
  // Timers for scheduled follow-ups
  Timer? _followUpTimer;
  Timer? _additionalThoughtTimer;
  Timer? _inactivityTimer; // 60s presence check timer
  
  // Callback to send a message to the UI
  Function(String message, FollowUpType type)? onFollowUpMessage;
  
  // Current conversation state
  String? _currentConversationId;
  String? _currentUid;
  String? _lastUserMessage;
  String? _lastAgentResponse;
  String? _lastEmotion;
  bool _isConversationActive = false;
  DateTime? _lastMessageTime;
  
  // Inactivity presence check state
  bool _presenceFollowUpSent = false;
  bool _crisisActive = false;  // Set true when crisis detected
  String? _detectedLanguageStyle; // For language-adaptive messages

  // Configuration
  static const double followUpProbability = 0.4; // 40% chance of follow-up
  static const int minFollowUpDelaySeconds = 3;
  static const int maxFollowUpDelaySeconds = 8;
  static const double additionalThoughtProbability = 0.25; // 25% chance
  static const int minAdditionalThoughtDelaySeconds = 15;
  static const int maxAdditionalThoughtDelaySeconds = 45;
  static const int inactivityTimeoutSeconds = 60; // Presence check after 60s

  ConversationFlowAgent(this._firestoreService, this._geminiService);

  /// Start monitoring a conversation
  void startConversation({
    required String conversationId,
    required String uid,
  }) {
    _currentConversationId = conversationId;
    _currentUid = uid;
    _isConversationActive = true;
    _lastMessageTime = DateTime.now();
    print('ConversationFlowAgent: Started monitoring conversation $conversationId');
  }

  /// Stop monitoring the conversation
  void stopConversation() {
    _cancelTimers();
    _isConversationActive = false;
    _currentConversationId = null;
    _currentUid = null;
    print('ConversationFlowAgent: Stopped monitoring conversation');
  }

  /// Called after user sends a message - track it
  void onUserMessage(String message) {
    _lastUserMessage = message;
    _lastMessageTime = DateTime.now();
    _cancelAllTimers(); // Cancel any pending follow-ups when user messages
    _presenceFollowUpSent = false; // Reset presence flag on new message
  }

  /// Called after agent responds - potentially schedule follow-ups
  void onAgentResponse({
    required String response,
    required String emotion,
    required String conversationId,
    bool isCrisis = false,
    String? languageStyle,
  }) {
    if (!_isConversationActive) return;
    
    _lastAgentResponse = response;
    _lastEmotion = emotion;
    _lastMessageTime = DateTime.now();
    _crisisActive = isCrisis;
    _detectedLanguageStyle = languageStyle;
    
    // Decide whether to schedule a follow-up
    _maybeScheduleFollowUp(response, emotion);
    
    // Decide whether to schedule an additional thought later
    _maybeScheduleAdditionalThought(response, emotion);
    
    // Start 60s inactivity timer for presence check (NOT during crisis)
    _startInactivityTimer();
  }
  
  /// Start 60s inactivity timer (crisis-aware)
  void _startInactivityTimer() {
    // NEVER send presence check during crisis mode
    if (_crisisActive) {
      print('ConversationFlowAgent: Skipping inactivity timer - crisis mode active');
      return;
    }
    
    _cancelInactivityTimer();
    _presenceFollowUpSent = false;
    
    _inactivityTimer = Timer(
      Duration(seconds: inactivityTimeoutSeconds),
      _sendPresenceCheck,
    );
    print('ConversationFlowAgent: Started 60s inactivity timer');
  }
  
  /// Send ONE presence check message in user's language
  Future<void> _sendPresenceCheck() async {
    // Guard conditions: don't send if inactive, already sent, or in crisis
    if (!_isConversationActive || _presenceFollowUpSent || _crisisActive) {
      print('ConversationFlowAgent: Skipping presence check (inactive=$_isConversationActive, sent=$_presenceFollowUpSent, crisis=$_crisisActive)');
      return;
    }
    
    if (_currentConversationId == null) return;
    
    _presenceFollowUpSent = true; // Prevent sending again
    final message = _getPresenceMessage();
    
    print('ConversationFlowAgent: Sending presence check: "$message"');
    
    await _firestoreService.addMessage(
      conversationId: _currentConversationId!,
      text: message,
      sender: AppConstants.senderAgent,
      origin: MessageOrigin.proactive,
      meta: MessageMeta(trigger: 'inactivity_presence'),
    );
    
    onFollowUpMessage?.call(message, FollowUpType.support);
  }
  
  /// Get language-adaptive presence message
  String _getPresenceMessage() {
    switch (_detectedLanguageStyle) {
      case 'romanizedTelugu':
      case 'mixedTelugu':
        return 'oyee unnaava?';
      case 'romanizedHindi':
      case 'mixedHindi':
        return 'oyee kya hua?';
      case 'romanizedTamil':
      case 'mixedTamil':
        return 'dei, irukka?';
      default:
        return 'hey, you there?';
    }
  }
  
  /// Cancel inactivity timer only
  void _cancelInactivityTimer() {
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
  }

  /// Maybe schedule a quick follow-up message
  /// CRITICAL: DISABLED for romanized languages to prevent fragmented responses
  void _maybeScheduleFollowUp(String response, String emotion) {
    // GUARD: NEVER schedule follow-ups for non-English languages
    // This prevents "btw random thought" type fragmentation
    if (_detectedLanguageStyle != null && _detectedLanguageStyle != 'english') {
      print('ConversationFlowAgent: Follow-ups DISABLED for language $_detectedLanguageStyle');
      return;
    }
    
    // Don't follow up on crisis responses
    if (emotion == 'distress' || emotion == 'crisis') return;
    
    // Check probability
    if (_random.nextDouble() > followUpProbability) return;
    
    // Determine follow-up type based on context
    final followUpType = _determineFollowUpType(response, emotion);
    if (followUpType == null) return;
    
    // Schedule the follow-up
    final delay = _random.nextInt(maxFollowUpDelaySeconds - minFollowUpDelaySeconds) 
        + minFollowUpDelaySeconds;
    
    print('ConversationFlowAgent: Scheduling ${followUpType.name} follow-up in ${delay}s');
    
    _followUpTimer = Timer(Duration(seconds: delay), () {
      _sendFollowUp(followUpType);
    });
  }

  /// Maybe schedule an additional thought message (longer delay)
  /// CRITICAL: DISABLED for romanized languages to prevent meta-commentary
  void _maybeScheduleAdditionalThought(String response, String emotion) {
    // GUARD: NEVER schedule additional thoughts for non-English languages
    // This prevents "lol sorry i keep thinking about this" type leakage
    if (_detectedLanguageStyle != null && _detectedLanguageStyle != 'english') {
      print('ConversationFlowAgent: Additional thoughts DISABLED for $_detectedLanguageStyle');
      return;
    }
    
    // Don't add thoughts during crisis or distress
    if (emotion == 'distress' || emotion == 'crisis') return;
    
    // Check probability
    if (_random.nextDouble() > additionalThoughtProbability) return;
    
    // Schedule additional thought
    final delay = _random.nextInt(maxAdditionalThoughtDelaySeconds - minAdditionalThoughtDelaySeconds)
        + minAdditionalThoughtDelaySeconds;
    
    print('ConversationFlowAgent: Scheduling additional thought in ${delay}s');
    
    _additionalThoughtTimer = Timer(Duration(seconds: delay), () {
      _sendAdditionalThought();
    });
  }

  /// Determine what type of follow-up to send
  FollowUpType? _determineFollowUpType(String response, String emotion) {
    // If response ended with a question, don't follow up (wait for answer)
    if (response.trim().endsWith('?')) {
      // 20% chance to add a thought even after a question
      if (_random.nextDouble() < 0.2) {
        return FollowUpType.thought;
      }
      return null;
    }
    
    // Based on emotion
    if (['happy', 'excited'].contains(emotion)) {
      return _random.nextDouble() < 0.5 
          ? FollowUpType.enthusiasm 
          : FollowUpType.question;
    }
    
    if (['sad', 'anxious', 'stressed'].contains(emotion)) {
      return FollowUpType.support;
    }
    
    // Default: mix of types
    final types = [
      FollowUpType.question,
      FollowUpType.thought,
      FollowUpType.reaction,
    ];
    return types[_random.nextInt(types.length)];
  }

  /// Send a follow-up message
  Future<void> _sendFollowUp(FollowUpType type) async {
    if (!_isConversationActive || _currentConversationId == null) return;
    
    // Check if user has messaged in the meantime
    final timeSinceResponse = DateTime.now().difference(_lastMessageTime!);
    if (timeSinceResponse.inSeconds < minFollowUpDelaySeconds - 1) {
      print('ConversationFlowAgent: User messaged recently, skipping follow-up');
      return;
    }
    
    String message = _getFollowUpMessage(type);
    
    if (message.isNotEmpty && onFollowUpMessage != null) {
      print('ConversationFlowAgent: Sending ${type.name} follow-up: "$message"');
      
      // Store in Firestore
      await _firestoreService.addMessage(
        conversationId: _currentConversationId!,
        text: message,
        sender: AppConstants.senderAgent,
        origin: MessageOrigin.proactive,
        meta: MessageMeta(trigger: 'conversation_flow_${type.name}'),
      );
      
      // Notify UI
      onFollowUpMessage!(message, type);
    }
  }

  /// Send an additional thought
  Future<void> _sendAdditionalThought() async {
    if (!_isConversationActive || _currentConversationId == null) return;
    
    // Check if user has messaged in the meantime
    final timeSinceResponse = DateTime.now().difference(_lastMessageTime!);
    if (timeSinceResponse.inSeconds < minAdditionalThoughtDelaySeconds - 5) {
      print('ConversationFlowAgent: User messaged recently, skipping additional thought');
      return;
    }
    
    // Try to generate a contextual thought using Gemini
    String message = await _generateAdditionalThought();
    
    if (message.isNotEmpty && onFollowUpMessage != null) {
      print('ConversationFlowAgent: Sending additional thought: "$message"');
      
      await _firestoreService.addMessage(
        conversationId: _currentConversationId!,
        text: message,
        sender: AppConstants.senderAgent,
        origin: MessageOrigin.proactive,
        meta: MessageMeta(trigger: 'conversation_flow_thought'),
      );
      
      onFollowUpMessage!(message, FollowUpType.thought);
    }
  }

  /// Get a follow-up message based on type
  /// CRITICAL: Uses language-aware messages to prevent English leakage
  String _getFollowUpMessage(FollowUpType type) {
    // For non-English languages, use language-native follow-ups
    if (_detectedLanguageStyle != null && _detectedLanguageStyle != 'english') {
      return _getLanguageNativeFollowUp(type);
    }
    
    // Default English follow-ups
    switch (type) {
      case FollowUpType.question:
        return AppConstants.followUpQuestions[
            _random.nextInt(AppConstants.followUpQuestions.length)];
      
      case FollowUpType.thought:
        return AppConstants.followUpThoughts[
            _random.nextInt(AppConstants.followUpThoughts.length)];
      
      case FollowUpType.reaction:
        return AppConstants.followUpReactions[
            _random.nextInt(AppConstants.followUpReactions.length)];
      
      case FollowUpType.enthusiasm:
        return AppConstants.followUpEnthusiasm[
            _random.nextInt(AppConstants.followUpEnthusiasm.length)];
      
      case FollowUpType.support:
        return AppConstants.followUpSupport[
            _random.nextInt(AppConstants.followUpSupport.length)];
    }
  }
  
  /// Get language-native follow-up message
  /// Prevents English leakage in Telugu/Hindi/Tamil conversations
  String _getLanguageNativeFollowUp(FollowUpType type) {
    switch (_detectedLanguageStyle) {
      case 'romanizedTelugu':
      case 'mixedTelugu':
        return _getTeluguFollowUp(type);
      case 'romanizedHindi':
      case 'mixedHindi':
        return _getHindiFollowUp(type);
      case 'romanizedTamil':
      case 'mixedTamil':
        return _getTamilFollowUp(type);
      default:
        // Fallback: return empty to skip this follow-up
        return '';
    }
  }
  
  String _getTeluguFollowUp(FollowUpType type) {
    final teluguFollowUps = {
      FollowUpType.question: ['enti ra?', 'em ayyindi?', 'tell cheyyi ra'],
      FollowUpType.thought: ['ohh wait ra...', 'arre konchem aagu', 'mari...'],
      FollowUpType.reaction: ['ngl ra...', 'cheppanu ra', 'seriously ra'],
      FollowUpType.enthusiasm: ['ayyo super ra!', 'wow ra 😊', 'arre nice!'],
      FollowUpType.support: ['nenu unna ra', 'dont worry ra', 'okay okay...'],
    };
    final list = teluguFollowUps[type] ?? [''];
    return list[_random.nextInt(list.length)];
  }
  
  String _getHindiFollowUp(FollowUpType type) {
    final hindiFollowUps = {
      FollowUpType.question: ['kya hua?', 'bata na', 'aur kya?'],
      FollowUpType.thought: ['arre wait...', 'hmm suno', 'btw...'],
      FollowUpType.reaction: ['seriously yaar', 'ngl bhai', 'arre wah'],
      FollowUpType.enthusiasm: ['arre wah! 😊', 'kya baat hai!', 'nice yaar!'],
      FollowUpType.support: ['main hun na', 'tension mat le', 'chill yaar'],
    };
    final list = hindiFollowUps[type] ?? [''];
    return list[_random.nextInt(list.length)];
  }
  
  String _getTamilFollowUp(FollowUpType type) {
    final tamilFollowUps = {
      FollowUpType.question: ['enna da?', 'solu da', 'enna aachu?'],
      FollowUpType.thought: ['wait da...', 'hmm kelu', 'naan yosichaen...'],
      FollowUpType.reaction: ['seriously da', 'correct da', 'aamam da'],
      FollowUpType.enthusiasm: ['super da! 😊', 'semma!', 'arre nice da!'],
      FollowUpType.support: ['naan iruken da', 'paravala', 'relax da'],
    };
    final list = tamilFollowUps[type] ?? [''];
    return list[_random.nextInt(list.length)];
  }

  /// Generate a contextual additional thought using AI
  /// CRITICAL: Disabled for non-English to prevent language leakage
  Future<String> _generateAdditionalThought() async {
    // GUARD: Do NOT generate AI thoughts for non-English - they will be in English
    if (_detectedLanguageStyle != null && _detectedLanguageStyle != 'english') {
      print('ConversationFlowAgent: Skipping AI thought for language $_detectedLanguageStyle');
      return _getLanguageNativeFollowUp(FollowUpType.thought);
    }
    
    if (_lastUserMessage == null || _lastAgentResponse == null) {
      return AppConstants.followUpThoughts[
          _random.nextInt(AppConstants.followUpThoughts.length)];
    }
    
    try {
      final prompt = '''
You are a close friend having a casual text conversation. 
You just said: "${_lastAgentResponse!.substring(0, _lastAgentResponse!.length.clamp(0, 100))}"

Now you want to add one more small thought, or a follow-up question, or a related comment.
Keep it SHORT (under 15 words), casual, and natural like a real friend texting.
Don't repeat what you already said. Just add something new.

Your follow-up message (just the text, nothing else):''';

      final thought = await _geminiService.generateSimpleResponse(prompt);
      
      // Validate the response
      if (thought.length > 100 || thought.isEmpty) {
        return AppConstants.followUpThoughts[
            _random.nextInt(AppConstants.followUpThoughts.length)];
      }
      
      return thought.trim();
    } catch (e) {
      print('ConversationFlowAgent: Error generating thought: $e');
      return AppConstants.followUpThoughts[
          _random.nextInt(AppConstants.followUpThoughts.length)];
    }
  }

  /// Cancel all pending timers (except inactivity)
  void _cancelTimers() {
    _followUpTimer?.cancel();
    _followUpTimer = null;
    _additionalThoughtTimer?.cancel();
    _additionalThoughtTimer = null;
  }
  
  /// Cancel ALL timers including inactivity
  void _cancelAllTimers() {
    _cancelTimers();
    _cancelInactivityTimer();
  }

  /// Dispose resources
  void dispose() {
    _cancelAllTimers();
    _isConversationActive = false;
  }
}

/// Types of follow-up messages
enum FollowUpType {
  question,    // Ask a follow-up question
  thought,     // Share an additional thought
  reaction,    // React to something said
  enthusiasm,  // Show excitement (for positive emotions)
  support,     // Offer additional support (for negative emotions)
}
