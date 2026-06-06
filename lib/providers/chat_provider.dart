import 'dart:async';
import 'package:flutter/material.dart';
import '../models/message_model.dart';
import '../models/conversation_model.dart';
import '../services/firestore_service.dart';
import '../services/gemini_service.dart';
import '../agents/agent_orchestrator.dart';
import '../agents/conversation_flow_agent.dart';

/// Chat Provider for managing chat state
/// 
/// CRITICAL: Uses WidgetsBindingObserver to handle app lifecycle
/// and reinitialize Firestore stream when app resumes from background.
/// This is essential for cross-device sync on Android.
class ChatProvider extends ChangeNotifier with WidgetsBindingObserver {
  final FirestoreService _firestoreService = FirestoreService();
  final GeminiService _geminiService = GeminiService();
  late final AgentOrchestrator _orchestrator;
  late final ConversationFlowAgent _conversationFlowAgent;

  List<MessageModel> _messages = [];
  ConversationModel? _conversation;
  bool _isLoading = false;
  bool _isTyping = false;
  String? _error;
  String? _currentUid;
  
  /// Stream subscription for Firestore messages - MUST be stored for lifecycle management
  StreamSubscription<List<MessageModel>>? _messagesSubscription;

  List<MessageModel> get messages => _messages;
  ConversationModel? get conversation => _conversation;
  bool get isLoading => _isLoading;
  bool get isTyping => _isTyping;
  String? get error => _error;

  ChatProvider() {
    _orchestrator = AgentOrchestrator(
      geminiService: _geminiService,
      firestoreService: _firestoreService,
    );
    _conversationFlowAgent = ConversationFlowAgent(_firestoreService, _geminiService);
    
    // Set up callback for follow-up messages
    _conversationFlowAgent.onFollowUpMessage = _handleFollowUpMessage;
    
    // Register for app lifecycle events
    WidgetsBinding.instance.addObserver(this);
  }

  /// Handle follow-up message from ConversationFlowAgent
  void _handleFollowUpMessage(String message, FollowUpType type) {
    print('ChatProvider: Received follow-up message (${type.name}): "$message"');
    // The message is already stored in Firestore by the agent
    // The stream will automatically update _messages
    // We just need to show typing indicator briefly
    _showBriefTypingIndicator();
  }

  /// Show a brief typing indicator for follow-up messages
  Future<void> _showBriefTypingIndicator() async {
    _setTyping(true);
    await Future.delayed(const Duration(milliseconds: 800));
    _setTyping(false);
  }

  /// Initialize chat for user
  /// 
  /// CRITICAL: Guards against unnecessary reinitialization.
  /// Only reinitializes if:
  /// 1. UID changes (different user)
  /// 2. Stream is null (never initialized or disposed)
  /// 3. Conversation is null (failed previous init)
  Future<void> initializeChat(String uid) async {
    // GUARD: Skip if already initialized for this UID with active stream
    if (_currentUid == uid && 
        _conversation != null && 
        _messagesSubscription != null) {
      print('ChatProvider: Already initialized for UID $uid - SKIPPING reinit');
      print('ChatProvider: Instance hashCode: ${hashCode} (proving persistence)');
      return;
    }
    
    // Cancel any existing subscription FIRST
    await _messagesSubscription?.cancel();
    _messagesSubscription = null;
    
    _setLoading(true);
    _currentUid = uid;

    try {
      print('ChatProvider: Initializing chat for user: $uid');
      print('ChatProvider: Provider instance hashCode: ${hashCode}');
      
      // Get or create conversation (uses deterministic ID: conv_$uid)
      _conversation = await _firestoreService.getOrCreateConversation(uid);
      print('ChatProvider: Conversation ID: ${_conversation!.conversationId}');

      // Start conversation flow monitoring
      _conversationFlowAgent.startConversation(
        conversationId: _conversation!.conversationId,
        uid: uid,
      );

      // Create and STORE stream subscription for lifecycle management
      // NOTE: Query is by conversationId ONLY - NO DATE FILTERING
      _messagesSubscription = _firestoreService
          .streamMessages(_conversation!.conversationId)
          .listen(
        (messages) {
          // Sort by clientCreatedAt for stable UI ordering
          // (messages come ordered by timestamp from server)
          _messages = messages.reversed.toList();
          print('ChatProvider: Stream update - ${messages.length} messages received');
          notifyListeners();
        },
        onError: (error) {
          print('ChatProvider: ERROR streaming messages: $error');
          print('ChatProvider: This may be due to missing Firestore composite index.');
          _setError('Failed to load messages: $error');
        },
        onDone: () {
          print('ChatProvider: Message stream closed - will resubscribe on resume');
        },
      );

      await _orchestrator.initialize();
      print('ChatProvider: Orchestrator initialized');
      _setLoading(false);
    } catch (e) {
      print('ChatProvider: Error initializing chat: $e');
      _setError('Failed to initialize chat: $e');
      _setLoading(false);
    }
  }

  /// Send message and get response
  Future<void> sendMessage(
    String text, 
    String uid, {
    String languageCode = 'en', 
    String languageInstruction = '',
    String currentMoodDescription = '',
  }) async {
    print('ChatProvider.sendMessage: Called with text: "$text", uid: $uid, language: $languageCode');
    print('ChatProvider.sendMessage: Current mood: $currentMoodDescription');
    
    if (text.trim().isEmpty) {
      print('ChatProvider.sendMessage: Text is empty, returning');
      return;
    }
    if (_conversation == null) {
      print('ChatProvider.sendMessage: Conversation is null, returning');
      return;
    }

    // Notify ConversationFlowAgent that user sent a message
    _conversationFlowAgent.onUserMessage(text);

    print('ChatProvider.sendMessage: Processing message...');
    _setTyping(true);

    try {
      // Process message through agent orchestrator
      print('ChatProvider.sendMessage: Calling orchestrator...');
      final response = await _orchestrator.processMessage(
        userMessage: text,
        uid: uid,
        conversationId: _conversation!.conversationId,
        languageCode: languageCode,
        languageInstruction: languageInstruction,
        currentMoodDescription: currentMoodDescription,
      );
      print('ChatProvider.sendMessage: Response received: ${response.text}');

      // Notify ConversationFlowAgent about the response
      // Pass crisis and language info for proper inactivity handling
      _conversationFlowAgent.onAgentResponse(
        response: response.text,
        emotion: response.emotion.primaryEmotion,
        conversationId: _conversation!.conversationId,
        isCrisis: response.isCrisis || response.emotion.isCrisis,
        languageStyle: response.detectedLanguageStyle,
      );

      // Messages are automatically added via stream
      _setTyping(false);

      // Check if crisis was detected
      if (response.isCrisis) {
        print('ChatProvider.sendMessage: Crisis detected!');
      }
    } catch (e) {
      print('ChatProvider.sendMessage: Error: $e');
      _setError('Failed to send message: $e');
      _setTyping(false);
    }
  }

  /// Get context summary
  Future<Map<String, dynamic>> getContextSummary(String uid) async {
    return await _orchestrator.getContextSummary(uid);
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setTyping(bool value) {
    _isTyping = value;
    notifyListeners();
  }

  void _setError(String error) {
    _error = error;
    notifyListeners();
  }
  
  // ============== APP LIFECYCLE HANDLING (CRITICAL FOR ANDROID) ==============
  
  /// Handle app lifecycle state changes
  /// 
  /// CRITICAL: This is the key fix for Android cross-device sync.
  /// When app goes to background, Firestore stream may disconnect.
  /// When app resumes, we MUST reinitialize the stream.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    print('ChatProvider: App lifecycle state changed to: $state');
    
    if (state == AppLifecycleState.resumed) {
      // App came back to foreground - reinitialize stream
      if (_currentUid != null && _conversation != null) {
        print('ChatProvider: App resumed - reinitializing message stream');
        _reinitializeStream();
      }
    } else if (state == AppLifecycleState.paused) {
      // App going to background - log for debugging
      print('ChatProvider: App paused - stream may disconnect');
    }
  }
  
  /// Reinitialize the Firestore message stream
  /// 
  /// Called when app resumes from background to ensure live updates continue.
  Future<void> _reinitializeStream() async {
    if (_conversation == null) {
      print('ChatProvider: Cannot reinitialize stream - no conversation');
      return;
    }
    
    // Cancel existing subscription if any
    await _messagesSubscription?.cancel();
    
    print('ChatProvider: Creating new message stream for ${_conversation!.conversationId}');
    
    // Create new subscription
    _messagesSubscription = _firestoreService
        .streamMessages(_conversation!.conversationId)
        .listen(
      (messages) {
        _messages = messages.reversed.toList();
        print('ChatProvider: Stream reinitialized - ${messages.length} messages');
        notifyListeners();
      },
      onError: (error) {
        print('ChatProvider: Stream error after reinit: $error');
        _setError('Failed to load messages: $error');
      },
    );
  }
  
  @override
  void dispose() {
    // Remove lifecycle observer
    WidgetsBinding.instance.removeObserver(this);
    
    // Cancel stream subscription
    _messagesSubscription?.cancel();
    _messagesSubscription = null;
    
    // Dispose conversation flow agent
    _conversationFlowAgent.dispose();
    
    print('ChatProvider: Disposed');
    super.dispose();
  }
}
