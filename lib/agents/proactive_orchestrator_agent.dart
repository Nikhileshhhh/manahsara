import 'dart:math';
import '../services/firestore_service.dart';
import '../models/user_model.dart';
import '../models/notification_log_model.dart';
import '../models/message_model.dart';
import '../config/constants.dart';
import '../config/env.dart';
import 'safety_agent.dart';

/// Proactive Orchestrator Agent
/// Central controller that coordinates all proactive messaging decisions
/// 
/// Responsibilities:
/// 1. Evaluate all trigger conditions
/// 2. Enforce rate limits and quiet hours
/// 3. Apply safety overrides (crisis detection)
/// 4. Decide whether and what to send
/// 5. Coordinate with services to execute send
class ProactiveOrchestratorAgent {
  final FirestoreService _firestoreService;
  final SafetyAgent _safetyAgent;
  final Random _random = Random();

  ProactiveOrchestratorAgent(this._firestoreService) 
      : _safetyAgent = SafetyAgent();

  /// Evaluate a user for proactive messaging
  /// Returns a ProactiveDecision indicating what action to take
  Future<ProactiveDecision> evaluate(String uid) async {
    print('ProactiveOrchestrator: Evaluating user $uid');
    
    try {
      // Step 1: Get user data
      final user = await _firestoreService.getUser(uid);
      if (user == null) {
        print('ProactiveOrchestrator: User not found');
        return ProactiveDecision.skip(SkipReason.userNotFound);
      }
      
      // Step 2: Check if user accepts proactive messages
      if (!user.preferences.canReceiveProactive()) {
        print('ProactiveOrchestrator: User opted out or snoozed');
        return ProactiveDecision.skip(SkipReason.userOptedOut);
      }
      
      // Step 3: Check quiet hours
      final currentHour = DateTime.now().hour;
      if (user.preferences.isInQuietHours(currentHour)) {
        print('ProactiveOrchestrator: Currently in quiet hours ($currentHour)');
        return ProactiveDecision.skip(SkipReason.quietHours);
      }
      
      // Step 4: Check rate limits
      if (!await _firestoreService.canSendProactive(uid)) {
        print('ProactiveOrchestrator: Rate limit exceeded');
        return ProactiveDecision.skip(SkipReason.rateLimitExceeded);
      }
      
      // Step 5: Check for recent crisis (safety override)
      final hasRecentCrisis = await _checkRecentCrisis(uid);
      if (hasRecentCrisis) {
        print('ProactiveOrchestrator: Recent crisis detected - limiting to support only');
        // Only allow supportive messages, no humor
        return _evaluateSafetyModeDecision(uid, user);
      }
      
      // Step 6: Evaluate triggers in priority order
      return await _evaluateTriggers(uid, user);
      
    } catch (e) {
      print('ProactiveOrchestrator: Error during evaluation: $e');
      return ProactiveDecision.skip(SkipReason.error);
    }
  }
  
  /// Evaluate all triggers and decide what to send
  Future<ProactiveDecision> _evaluateTriggers(String uid, UserModel user) async {
    // Priority 1: Emotion Dip (3+ negative in 7 days)
    final emotionTrend = await _firestoreService.getEmotionTrend(uid, days: 7);
    if (emotionTrend.hasEmotionDip) {
      if (await _firestoreService.canSendEmotionalSupport(uid)) {
        print('ProactiveOrchestrator: Emotion dip detected - SEND_SUPPORT');
        return ProactiveDecision.send(
          action: ProactiveAction.sendSupport,
          trigger: ProactiveTrigger.emotionDip,
          message: _getRandomMessage(AppConstants.emotionalSupportMessages),
        );
      }
    }
    
    // Priority 2: Inactivity (24-72h)
    if (await _checkInactivity(uid, user)) {
      final lastEmotion = user.lastEmotion?.value.toLowerCase() ?? 'neutral';
      if (_isNegativeOrNeutral(lastEmotion)) {
        print('ProactiveOrchestrator: Inactivity with negative/neutral emotion - SEND_SUPPORT');
        return ProactiveDecision.send(
          action: ProactiveAction.sendSupport,
          trigger: ProactiveTrigger.inactivity,
          message: _getRandomMessage(AppConstants.inactivityMessages),
        );
      } else {
        print('ProactiveOrchestrator: Inactivity with positive emotion - SEND_CASUAL');
        return ProactiveDecision.send(
          action: ProactiveAction.sendCasual,
          trigger: ProactiveTrigger.inactivity,
          message: _getRandomMessage(AppConstants.casualMessages),
        );
      }
    }
    
    // Priority 3: Mood Follow-up (4-8h after sad mood)
    if (await _checkMoodFollowUp(uid)) {
      if (await _firestoreService.canSendEmotionalSupport(uid)) {
        print('ProactiveOrchestrator: Mood follow-up needed - SEND_SUPPORT');
        return ProactiveDecision.send(
          action: ProactiveAction.sendSupport,
          trigger: ProactiveTrigger.moodFollowUp,
          message: _getRandomMessage(AppConstants.moodFollowUpMessages),
        );
      }
    }
    
    // Priority 4: Time-based triggers (morning/evening check-in)
    final timeDecision = _evaluateTimeTriggers(user);
    if (timeDecision != null) {
      return timeDecision;
    }
    
    // Priority 5: Positive engagement (humor if opted in)
    if (user.preferences.humorOptIn && await _checkPositiveEngagement(uid)) {
      print('ProactiveOrchestrator: Positive engagement - SEND_HUMOR');
      return ProactiveDecision.send(
        action: ProactiveAction.sendHumor,
        trigger: ProactiveTrigger.positiveEngagement,
        message: _getRandomMessage(AppConstants.humorMessages),
      );
    }
    
    // Priority 6: Random friendly trigger (5% chance per eligible day)
    if (_random.nextDouble() < Env.randomTriggerProbability) {
      print('ProactiveOrchestrator: Random friendly trigger - SEND_CASUAL');
      return ProactiveDecision.send(
        action: ProactiveAction.sendCasual,
        trigger: ProactiveTrigger.randomFriendly,
        message: _getRandomMessage(AppConstants.casualMessages),
      );
    }
    
    print('ProactiveOrchestrator: No trigger conditions met - DO_NOT_SEND');
    return ProactiveDecision.skip(SkipReason.noTrigger);
  }
  
  /// Evaluate decision when in safety mode (recent crisis)
  Future<ProactiveDecision> _evaluateSafetyModeDecision(String uid, UserModel user) async {
    // Only allow gentle check-ins, no humor or casual
    if (await _firestoreService.canSendEmotionalSupport(uid)) {
      return ProactiveDecision.send(
        action: ProactiveAction.sendSupport,
        trigger: ProactiveTrigger.moodFollowUp,
        message: _getRandomMessage(AppConstants.emotionalSupportMessages),
        isSafetyMode: true,
      );
    }
    return ProactiveDecision.skip(SkipReason.rateLimitExceeded);
  }
  
  /// Evaluate time-based triggers
  ProactiveDecision? _evaluateTimeTriggers(UserModel user) {
    final now = DateTime.now();
    final hour = now.hour;
    
    // Morning check-in window (8:30-10:30)
    if (hour >= Env.morningWindowStart && hour < Env.morningWindowEnd) {
      if (_random.nextDouble() < 0.3) { // 30% chance during window
        print('ProactiveOrchestrator: Morning window - SEND_CASUAL');
        return ProactiveDecision.send(
          action: ProactiveAction.sendCasual,
          trigger: ProactiveTrigger.morning,
          message: _getRandomMessage(AppConstants.morningGreetings),
        );
      }
    }
    
    // Evening check-in window (17:30-21:30)
    if (hour >= Env.eveningWindowStart && hour < Env.eveningWindowEnd) {
      if (_random.nextDouble() < 0.3) { // 30% chance during window
        print('ProactiveOrchestrator: Evening window - SEND_CASUAL');
        return ProactiveDecision.send(
          action: ProactiveAction.sendCasual,
          trigger: ProactiveTrigger.evening,
          message: _getRandomMessage(AppConstants.eveningCheckins),
        );
      }
    }
    
    return null;
  }
  
  /// Check if user has been inactive for 24-72h
  Future<bool> _checkInactivity(String uid, UserModel user) async {
    final lastAppOpen = user.lastAppOpen;
    if (lastAppOpen == null) return false;
    
    final hoursSinceLastOpen = DateTime.now().difference(lastAppOpen).inHours;
    return hoursSinceLastOpen >= Env.inactivityCheckHours && 
           hoursSinceLastOpen <= Env.inactivityMaxHours;
  }
  
  /// Check if mood follow-up is needed (4-8h after sad mood)
  Future<bool> _checkMoodFollowUp(String uid) async {
    final moods = await _firestoreService.getMoodHistory(uid, days: 1);
    if (moods.isEmpty) return false;
    
    final sadMoods = ['sad', 'anxious', 'stressed', 'lonely'];
    for (final mood in moods) {
      if (sadMoods.contains(mood.emotion.toLowerCase())) {
        final hoursSince = DateTime.now().difference(mood.timestamp).inHours;
        if (hoursSince >= Env.moodFollowUpMinHours && 
            hoursSince <= Env.moodFollowUpMaxHours) {
          return true;
        }
      }
    }
    return false;
  }
  
  /// Check for recent crisis flags
  Future<bool> _checkRecentCrisis(String uid) async {
    final conversation = await _firestoreService.getOrCreateConversation(uid);
    final recentMessages = await _firestoreService.getRecentMessages(
      conversation.conversationId, 
      limit: 20,
    );
    
    for (final message in recentMessages) {
      if (message.emotion?.isCrisis == true) {
        final hoursSince = DateTime.now().difference(message.timestamp).inHours;
        if (hoursSince < 48) { // Within last 48 hours
          return true;
        }
      }
    }
    return false;
  }
  
  /// Check for positive engagement (user recently joked)
  Future<bool> _checkPositiveEngagement(String uid) async {
    final conversation = await _firestoreService.getOrCreateConversation(uid);
    final recentMessages = await _firestoreService.getRecentMessages(
      conversation.conversationId, 
      limit: 10,
    );
    
    for (final message in recentMessages) {
      if (message.isFromUser) {
        final emotion = message.emotion?.primaryEmotion.toLowerCase() ?? '';
        if (emotion == 'humorous' || emotion == 'happy' || emotion == 'excited') {
          return true;
        }
      }
    }
    return false;
  }
  
  /// Check if emotion is negative or neutral
  bool _isNegativeOrNeutral(String emotion) {
    return AppConstants.negativeEmotions.contains(emotion) || 
           emotion == 'neutral';
  }
  
  /// Get a random message from a list
  String _getRandomMessage(List<String> messages) {
    return messages[_random.nextInt(messages.length)];
  }
  
  /// Execute a proactive decision (send the message)
  Future<ProactiveExecutionResult> executeDecision(
    String uid, 
    ProactiveDecision decision,
  ) async {
    if (!decision.shouldSend) {
      print('ProactiveOrchestrator: Decision is skip, not executing');
      return ProactiveExecutionResult(
        success: false,
        reason: 'Decision was to skip',
      );
    }
    
    try {
      // Get conversation
      final conversation = await _firestoreService.getOrCreateConversation(uid);
      
      // Add message to chat
      final message = await _firestoreService.addProactiveMessage(
        conversationId: conversation.conversationId,
        text: decision.message!,
        trigger: decision.trigger!.value,
      );
      
      // Log the notification
      await _firestoreService.addNotificationLog(
        uid: uid,
        type: NotificationType.proactive,
        trigger: decision.trigger!,
        text: decision.message!,
        dispatchedBy: 'orchestrator',
        messageId: message.messageId,
      );
      
      // Update rate limits
      final isEmotionalSupport = decision.action == ProactiveAction.sendSupport;
      await _firestoreService.recordProactiveSent(uid, isEmotionalSupport: isEmotionalSupport);
      
      print('ProactiveOrchestrator: Executed successfully, messageId: ${message.messageId}');
      
      return ProactiveExecutionResult(
        success: true,
        messageId: message.messageId,
        message: decision.message,
      );
      
    } catch (e) {
      print('ProactiveOrchestrator: Execution failed: $e');
      return ProactiveExecutionResult(
        success: false,
        reason: e.toString(),
      );
    }
  }
}

/// Decision result from the orchestrator
class ProactiveDecision {
  final bool shouldSend;
  final ProactiveAction? action;
  final ProactiveTrigger? trigger;
  final String? message;
  final SkipReason? skipReason;
  final bool isSafetyMode;

  ProactiveDecision._({
    required this.shouldSend,
    this.action,
    this.trigger,
    this.message,
    this.skipReason,
    this.isSafetyMode = false,
  });

  factory ProactiveDecision.send({
    required ProactiveAction action,
    required ProactiveTrigger trigger,
    required String message,
    bool isSafetyMode = false,
  }) {
    return ProactiveDecision._(
      shouldSend: true,
      action: action,
      trigger: trigger,
      message: message,
      isSafetyMode: isSafetyMode,
    );
  }

  factory ProactiveDecision.skip(SkipReason reason) {
    return ProactiveDecision._(
      shouldSend: false,
      skipReason: reason,
    );
  }
}

/// Actions the orchestrator can decide
enum ProactiveAction {
  doNotSend,
  sendSupport,
  sendCasual,
  sendHumor,
}

/// Reasons for skipping proactive message
enum SkipReason {
  userNotFound,
  userOptedOut,
  quietHours,
  rateLimitExceeded,
  noTrigger,
  error,
}

/// Result of executing a proactive decision
class ProactiveExecutionResult {
  final bool success;
  final String? messageId;
  final String? message;
  final String? reason;

  ProactiveExecutionResult({
    required this.success,
    this.messageId,
    this.message,
    this.reason,
  });
}
