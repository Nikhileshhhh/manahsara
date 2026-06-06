import 'dart:math';
import '../services/fcm_service.dart';
import '../services/firestore_service.dart';
import '../models/notification_log_model.dart';
import '../config/constants.dart';
import '../config/env.dart';
import 'proactive_orchestrator_agent.dart';

/// Proactive Engagement Agent
/// Sends human-like messages without user input
/// Works with ProactiveOrchestratorAgent for decision making
class ProactiveAgent {
  final FCMService _fcmService;
  final FirestoreService _firestoreService;
  final ProactiveOrchestratorAgent _orchestrator;
  final Random _random = Random();

  ProactiveAgent(this._fcmService, this._firestoreService)
      : _orchestrator = ProactiveOrchestratorAgent(_firestoreService);

  /// Evaluate and potentially send proactive message to user
  /// This is the main entry point called by scheduled tasks
  Future<ProactiveResult> evaluateAndSend(String uid) async {
    print('ProactiveAgent: Evaluating proactive message for $uid');
    
    try {
      // Get decision from orchestrator
      final decision = await _orchestrator.evaluate(uid);
      
      if (!decision.shouldSend) {
        print('ProactiveAgent: Decision is to skip - ${decision.skipReason}');
        return ProactiveResult(
          sent: false,
          reason: decision.skipReason?.name ?? 'unknown',
        );
      }
      
      // Execute the decision (write to Firestore)
      final executionResult = await _orchestrator.executeDecision(uid, decision);
      
      if (!executionResult.success) {
        print('ProactiveAgent: Execution failed - ${executionResult.reason}');
        return ProactiveResult(
          sent: false,
          reason: executionResult.reason ?? 'execution_failed',
        );
      }
      
      // Send local notification
      await _sendLocalNotification(
        action: decision.action!,
        message: decision.message!,
      );
      
      print('ProactiveAgent: Successfully sent proactive message');
      return ProactiveResult(
        sent: true,
        messageId: executionResult.messageId,
        trigger: decision.trigger,
        action: decision.action,
      );
      
    } catch (e) {
      print('ProactiveAgent: Error during evaluation: $e');
      return ProactiveResult(
        sent: false,
        reason: e.toString(),
      );
    }
  }

  /// Evaluate proactive message based on time windows
  /// Called periodically to check if user should receive a message
  Future<void> evaluateProactiveMessage(String uid) async {
    final now = DateTime.now();
    final hour = now.hour;

    // Check if in preferred delivery windows
    bool inMorningWindow = hour >= Env.morningWindowStart && hour < Env.morningWindowEnd;
    bool inEveningWindow = hour >= Env.eveningWindowStart && hour < Env.eveningWindowEnd;
    
    if (inMorningWindow || inEveningWindow) {
      final result = await evaluateAndSend(uid);
      if (result.sent) {
        print('ProactiveAgent: Message sent during ${inMorningWindow ? "morning" : "evening"} window');
      }
    }
  }

  /// Check if user has been inactive and send check-in
  Future<bool> checkInactivity(String uid) async {
    try {
      final user = await _firestoreService.getUser(uid);
      if (user == null) return false;
      
      final lastAppOpen = user.lastAppOpen;
      if (lastAppOpen == null) return false;
      
      final hoursSinceActivity = DateTime.now().difference(lastAppOpen).inHours;
      
      if (hoursSinceActivity >= Env.inactivityCheckHours && 
          hoursSinceActivity <= Env.inactivityMaxHours) {
        final result = await evaluateAndSend(uid);
        return result.sent;
      }
      
      return false;
    } catch (e) {
      print('ProactiveAgent: Error checking inactivity: $e');
      return false;
    }
  }

  /// Check if mood follow-up is needed
  Future<bool> checkMoodFollowUp(String uid) async {
    try {
      final moods = await _firestoreService.getMoodHistory(uid, days: 1);
      if (moods.isEmpty) return false;

      final sadMoods = ['sad', 'anxious', 'stressed', 'lonely'];
      for (final mood in moods) {
        if (sadMoods.contains(mood.emotion.toLowerCase())) {
          final hoursSince = DateTime.now().difference(mood.timestamp).inHours;
          if (hoursSince >= Env.moodFollowUpMinHours && 
              hoursSince <= Env.moodFollowUpMaxHours) {
            final result = await evaluateAndSend(uid);
            return result.sent;
          }
        }
      }
      
      return false;
    } catch (e) {
      print('ProactiveAgent: Error checking mood follow-up: $e');
      return false;
    }
  }

  /// Send local notification for proactive message
  Future<void> _sendLocalNotification({
    required ProactiveAction action,
    required String message,
  }) async {
    String title;
    switch (action) {
      case ProactiveAction.sendSupport:
        title = 'ManahSara 💙';
        break;
      case ProactiveAction.sendHumor:
        title = 'ManahSara 😄';
        break;
      case ProactiveAction.sendCasual:
      case ProactiveAction.doNotSend:
        title = 'ManahSara 👋';
        break;
    }
    
    await _fcmService.sendCustomNotification(
      title: title,
      body: message,
    );
  }

  /// Get a random proactive message based on type
  String getRandomMessage(ProactiveTrigger trigger) {
    switch (trigger) {
      case ProactiveTrigger.morning:
        return AppConstants.morningGreetings[
            _random.nextInt(AppConstants.morningGreetings.length)];
      
      case ProactiveTrigger.evening:
        return AppConstants.eveningCheckins[
            _random.nextInt(AppConstants.eveningCheckins.length)];
      
      case ProactiveTrigger.inactivity:
        return AppConstants.inactivityMessages[
            _random.nextInt(AppConstants.inactivityMessages.length)];
      
      case ProactiveTrigger.moodFollowUp:
        return AppConstants.moodFollowUpMessages[
            _random.nextInt(AppConstants.moodFollowUpMessages.length)];
      
      case ProactiveTrigger.emotionDip:
        return AppConstants.emotionalSupportMessages[
            _random.nextInt(AppConstants.emotionalSupportMessages.length)];
      
      case ProactiveTrigger.positiveEngagement:
        return AppConstants.humorMessages[
            _random.nextInt(AppConstants.humorMessages.length)];
      
      case ProactiveTrigger.randomFriendly:
        return AppConstants.casualMessages[
            _random.nextInt(AppConstants.casualMessages.length)];
      
      case ProactiveTrigger.campaign:
      case ProactiveTrigger.unknown:
        return AppConstants.casualMessages[
            _random.nextInt(AppConstants.casualMessages.length)];
    }
  }
  
  /// Batch evaluate multiple users for proactive messaging
  Future<List<ProactiveResult>> batchEvaluate(List<String> uids) async {
    final results = <ProactiveResult>[];
    
    for (final uid in uids) {
      final result = await evaluateAndSend(uid);
      results.add(result);
      
      // Small delay between users to avoid rate limiting
      await Future.delayed(const Duration(milliseconds: 100));
    }
    
    return results;
  }
}

/// Result of proactive message evaluation/sending
class ProactiveResult {
  final bool sent;
  final String? messageId;
  final ProactiveTrigger? trigger;
  final ProactiveAction? action;
  final String? reason;

  ProactiveResult({
    required this.sent,
    this.messageId,
    this.trigger,
    this.action,
    this.reason,
  });
  
  @override
  String toString() {
    if (sent) {
      return 'ProactiveResult(sent: true, trigger: $trigger, action: $action)';
    }
    return 'ProactiveResult(sent: false, reason: $reason)';
  }
}
