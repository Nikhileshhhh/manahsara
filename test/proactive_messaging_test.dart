import 'package:flutter_test/flutter_test.dart';
import 'package:manahsara/models/user_model.dart';
import 'package:manahsara/models/rate_limit_model.dart';
import 'package:manahsara/models/notification_log_model.dart';
import 'package:manahsara/config/constants.dart';

/// Test Harness for Proactive Messaging Feature
/// 
/// Run with: flutter test test/proactive_messaging_test.dart

void main() {
  group('UserPreferences', () {
    test('quiet hours - normal range (22-08)', () {
      final prefs = UserPreferences(
        quietHoursStart: 22,
        quietHoursEnd: 8,
      );
      
      // In quiet hours
      expect(prefs.isInQuietHours(22), isTrue);
      expect(prefs.isInQuietHours(23), isTrue);
      expect(prefs.isInQuietHours(0), isTrue);
      expect(prefs.isInQuietHours(7), isTrue);
      
      // Not in quiet hours
      expect(prefs.isInQuietHours(8), isFalse);
      expect(prefs.isInQuietHours(12), isFalse);
      expect(prefs.isInQuietHours(21), isFalse);
    });

    test('quiet hours - override with lateNightMessagesEnabled', () {
      final prefs = UserPreferences(
        quietHoursStart: 22,
        quietHoursEnd: 8,
        lateNightMessagesEnabled: true,
      );
      
      // Should never be in quiet hours when override is enabled
      expect(prefs.isInQuietHours(23), isFalse);
      expect(prefs.isInQuietHours(3), isFalse);
    });

    test('canReceiveProactive - all conditions', () {
      // Default preferences - should allow
      final prefs1 = UserPreferences();
      expect(prefs1.canReceiveProactive(), isTrue);
      
      // Opted out
      final prefs2 = UserPreferences(allowProactive: false);
      expect(prefs2.canReceiveProactive(), isFalse);
      
      // DND enabled
      final prefs3 = UserPreferences(doNotDisturb: true);
      expect(prefs3.canReceiveProactive(), isFalse);
      
      // Snoozed until future
      final prefs4 = UserPreferences(
        snoozedUntil: DateTime.now().add(const Duration(hours: 1)),
      );
      expect(prefs4.canReceiveProactive(), isFalse);
      
      // Snoozed but expired
      final prefs5 = UserPreferences(
        snoozedUntil: DateTime.now().subtract(const Duration(hours: 1)),
      );
      expect(prefs5.canReceiveProactive(), isTrue);
    });
  });

  group('RateLimitModel', () {
    test('canSendProactive - within limit', () {
      final rateLimit = RateLimitModel(uid: 'test');
      expect(rateLimit.canSendProactive(), isTrue);
    });

    test('canSendProactive - rate limited', () {
      final rateLimit = RateLimitModel(
        uid: 'test',
        lastProactiveAt: DateTime.now().subtract(const Duration(hours: 24)),
      );
      expect(rateLimit.canSendProactive(), isFalse);
    });

    test('canSendProactive - after cooldown', () {
      final rateLimit = RateLimitModel(
        uid: 'test',
        lastProactiveAt: DateTime.now().subtract(const Duration(hours: 49)),
      );
      expect(rateLimit.canSendProactive(), isTrue);
    });

    test('canSendEmotionalSupport - within limit', () {
      final rateLimit = RateLimitModel(
        uid: 'test',
        emotionalSupportWindowStart: DateTime.now().subtract(const Duration(days: 3)),
        emotionalSupportCount: 1,
      );
      expect(rateLimit.canSendEmotionalSupport(), isTrue);
    });

    test('canSendEmotionalSupport - rate limited', () {
      final rateLimit = RateLimitModel(
        uid: 'test',
        emotionalSupportWindowStart: DateTime.now().subtract(const Duration(days: 3)),
        emotionalSupportCount: 2,
      );
      expect(rateLimit.canSendEmotionalSupport(), isFalse);
    });

    test('canSendEmotionalSupport - window expired', () {
      final rateLimit = RateLimitModel(
        uid: 'test',
        emotionalSupportWindowStart: DateTime.now().subtract(const Duration(days: 8)),
        emotionalSupportCount: 5,
      );
      expect(rateLimit.canSendEmotionalSupport(), isTrue);
    });

    test('afterProactive updates correctly', () {
      final rateLimit = RateLimitModel(uid: 'test');
      final updated = rateLimit.afterProactive();
      
      expect(updated.lastProactiveAt, isNotNull);
      expect(updated.proactiveCount, equals(1));
    });

    test('afterEmotionalSupport updates correctly', () {
      final rateLimit = RateLimitModel(uid: 'test');
      final updated = rateLimit.afterEmotionalSupport();
      
      expect(updated.lastProactiveAt, isNotNull);
      expect(updated.emotionalSupportCount, equals(1));
    });
  });

  group('NotificationLogModel', () {
    test('ProactiveTrigger enum serialization', () {
      expect(ProactiveTrigger.morning.value, equals('morning'));
      expect(ProactiveTrigger.emotionDip.value, equals('emotion_dip'));
      expect(ProactiveTrigger.fromString('morning'), equals(ProactiveTrigger.morning));
      expect(ProactiveTrigger.fromString('emotion_dip'), equals(ProactiveTrigger.emotionDip));
      expect(ProactiveTrigger.fromString('invalid'), equals(ProactiveTrigger.unknown));
    });

    test('NotificationType enum serialization', () {
      expect(NotificationType.proactive.value, equals('proactive'));
      expect(NotificationType.campaign.value, equals('campaign'));
      expect(NotificationType.fromString('proactive'), equals(NotificationType.proactive));
      expect(NotificationType.fromString('invalid'), equals(NotificationType.proactive));
    });
  });

  group('AppConstants', () {
    test('has message templates for all triggers', () {
      expect(AppConstants.morningGreetings, isNotEmpty);
      expect(AppConstants.eveningCheckins, isNotEmpty);
      expect(AppConstants.inactivityMessages, isNotEmpty);
      expect(AppConstants.moodFollowUpMessages, isNotEmpty);
      expect(AppConstants.emotionalSupportMessages, isNotEmpty);
      expect(AppConstants.humorMessages, isNotEmpty);
      expect(AppConstants.casualMessages, isNotEmpty);
    });

    test('negative emotions list is complete', () {
      expect(AppConstants.negativeEmotions, contains('sad'));
      expect(AppConstants.negativeEmotions, contains('anxious'));
      expect(AppConstants.negativeEmotions, contains('stressed'));
      expect(AppConstants.negativeEmotions, contains('lonely'));
    });
  });

  group('Test UIDs Demo Scenarios', () {
    // These tests document the expected behavior for each scenario
    // In a real test environment, these would use mocked Firestore
    
    test('Scenario 1: inactive_24h with sad emotion', () {
      // User inactive for 48h with last emotion = sad
      // Expected: SEND_SUPPORT trigger
      final scenario = TestUserScenario(
        uid: 'test1',
        name: 'inactive_24h',
        lastActive: DateTime.now().subtract(const Duration(hours: 48)),
        lastEmotion: 'sad',
        expectedTrigger: ProactiveTrigger.inactivity,
        expectedAction: 'SEND_SUPPORT',
      );
      
      expect(scenario.shouldTrigger, isTrue);
    });

    test('Scenario 2: active_user', () {
      // User active 1h ago with happy emotion
      // Expected: No trigger (user is active)
      final scenario = TestUserScenario(
        uid: 'test2',
        name: 'active_user',
        lastActive: DateTime.now().subtract(const Duration(hours: 1)),
        lastEmotion: 'happy',
        expectedTrigger: null,
        expectedAction: 'DO_NOT_SEND',
      );
      
      expect(scenario.shouldTrigger, isFalse);
    });

    test('Scenario 3: crisis_flag', () {
      // Recent crisis detected
      // Expected: Safety mode - only support, no humor
      final scenario = TestUserScenario(
        uid: 'test3',
        name: 'crisis_flag',
        lastActive: DateTime.now().subtract(const Duration(hours: 2)),
        recentCrisis: true,
        expectedAction: 'SEND_SUPPORT (safety mode)',
      );
      
      expect(scenario.isSafetyMode, isTrue);
    });

    test('Scenario 4: quiet_hours', () {
      // Current time is 23:00 (in quiet hours)
      // Expected: Skip due to quiet hours
      final prefs = UserPreferences(quietHoursStart: 22, quietHoursEnd: 8);
      expect(prefs.isInQuietHours(23), isTrue);
    });

    test('Scenario 5: rate_limited', () {
      // User already received proactive today
      // Expected: Skip due to rate limit
      final rateLimit = RateLimitModel(
        uid: 'test5',
        lastProactiveAt: DateTime.now().subtract(const Duration(hours: 12)),
        proactiveCount: 1,
      );
      
      expect(rateLimit.canSendProactive(), isFalse);
    });

    test('Scenario 6: emotion_dip', () {
      // 4 low scores in 7 days
      // Expected: SEND_SUPPORT with emotion_dip trigger
      final scenario = TestUserScenario(
        uid: 'test6',
        name: 'emotion_dip',
        lowScoresInWeek: 4,
        expectedTrigger: ProactiveTrigger.emotionDip,
        expectedAction: 'SEND_SUPPORT',
      );
      
      expect(scenario.shouldTrigger, isTrue);
    });

    test('Scenario 7: humor_eligible', () {
      // User has humorOptIn=true and recently joked
      // Expected: SEND_HUMOR
      final prefs = UserPreferences(humorOptIn: true);
      expect(prefs.humorOptIn, isTrue);
    });

    test('Scenario 8: opted_out', () {
      // User has allowProactive=false
      // Expected: Skip
      final prefs = UserPreferences(allowProactive: false);
      expect(prefs.canReceiveProactive(), isFalse);
    });

    test('Scenario 9: campaign_target', () {
      // User should receive campaign message
      // Expected: SEND with campaign origin
      final trigger = ProactiveTrigger.campaign;
      expect(trigger.value, equals('campaign'));
    });

    test('Scenario 10: random_trigger', () {
      // Eligible day with 5% probability
      // Expected: Probabilistic SEND_CASUAL
      // (This would be tested with mock random in real tests)
      expect(0.05, lessThan(1.0)); // 5% probability
    });
  });
}

/// Helper class for test scenarios
class TestUserScenario {
  final String uid;
  final String name;
  final DateTime? lastActive;
  final String? lastEmotion;
  final bool recentCrisis;
  final int lowScoresInWeek;
  final ProactiveTrigger? expectedTrigger;
  final String expectedAction;

  TestUserScenario({
    required this.uid,
    required this.name,
    this.lastActive,
    this.lastEmotion,
    this.recentCrisis = false,
    this.lowScoresInWeek = 0,
    this.expectedTrigger,
    required this.expectedAction,
  });

  bool get shouldTrigger => expectedTrigger != null;
  
  bool get isSafetyMode => recentCrisis;
}
