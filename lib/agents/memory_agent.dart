import '../services/firestore_service.dart';
import '../models/message_model.dart';
import '../models/mood_model.dart';

/// Context & Memory Agent
/// Maintains long-term memory and context for personalized responses
class MemoryAgent {
  final FirestoreService _firestoreService;

  MemoryAgent(this._firestoreService);

  /// Get full context for AI response generation
  Future<ConversationContext> getContext(String uid) async {
    final context = await _firestoreService.getContextForAI(uid);
    
    return ConversationContext(
      userName: context['userName'] ?? 'friend',
      preferences: context['preferences'] ?? {},
      recentMessages: _parseRecentMessages(context['recentMessages']),
      emotionalPatterns: context['emotionalPatterns'] ?? {},
      detectedLanguageStyle: context['detectedLanguageStyle'],
    );
  }

  /// Parse recent messages into structured format
  List<MessageContext> _parseRecentMessages(dynamic messages) {
    if (messages == null) return [];
    
    return (messages as List).map((m) {
      return MessageContext(
        text: m['text'] ?? '',
        sender: m['sender'] ?? 'user',
        emotion: m['emotion'],
      );
    }).toList();
  }

  /// Store mood entry for tracking
  Future<void> storeMood({
    required String uid,
    required String emotion,
    required double confidence,
    String? trigger,
  }) async {
    await _firestoreService.addMood(
      uid: uid,
      emotion: emotion,
      confidenceScore: confidence,
      trigger: trigger,
    );
  }

  /// Get user's emotional patterns
  Future<EmotionalPatterns> getEmotionalPatterns(String uid) async {
    final moodHistory = await _firestoreService.getMoodHistory(uid, days: 14);
    
    if (moodHistory.isEmpty) {
      return EmotionalPatterns(
        dominantMood: 'neutral',
        moodStability: 1.0,
        recentTrend: 'stable',
        concerningPatterns: [],
      );
    }

    // Calculate patterns
    final moodCounts = <String, int>{};
    for (final mood in moodHistory) {
      moodCounts[mood.emotion] = (moodCounts[mood.emotion] ?? 0) + 1;
    }

    // Find dominant mood
    String dominantMood = 'neutral';
    int maxCount = 0;
    moodCounts.forEach((mood, count) {
      if (count > maxCount) {
        maxCount = count;
        dominantMood = mood;
      }
    });

    // Calculate stability (low unique moods = high stability)
    final stability = 1.0 - (moodCounts.keys.length / 10).clamp(0.0, 1.0);

    // Detect trend from recent entries
    final recent = moodHistory.take(5).toList();
    final trend = _detectTrend(recent);

    // Check for concerning patterns
    final concerns = _detectConcerningPatterns(moodHistory);

    return EmotionalPatterns(
      dominantMood: dominantMood,
      moodStability: stability,
      recentTrend: trend,
      concerningPatterns: concerns,
    );
  }

  /// Detect trend from recent moods
  String _detectTrend(List<MoodModel> recent) {
    if (recent.isEmpty) return 'stable';

    final negativeMoods = ['sad', 'anxious', 'stressed', 'lonely', 'angry'];
    int negativeCount = 0;
    int positiveCount = 0;

    for (final mood in recent) {
      if (negativeMoods.contains(mood.emotion.toLowerCase())) {
        negativeCount++;
      } else if (['happy', 'excited', 'hopeful'].contains(mood.emotion.toLowerCase())) {
        positiveCount++;
      }
    }

    if (negativeCount >= 3) return 'declining';
    if (positiveCount >= 3) return 'improving';
    return 'stable';
  }

  /// Detect concerning patterns
  List<String> _detectConcerningPatterns(List<MoodModel> moods) {
    final concerns = <String>[];

    // Check for prolonged sadness
    int consecutiveSad = 0;
    for (final mood in moods) {
      if (['sad', 'lonely', 'hopeless'].contains(mood.emotion.toLowerCase())) {
        consecutiveSad++;
      } else {
        break;
      }
    }
    if (consecutiveSad >= 3) {
      concerns.add('prolonged_sadness');
    }

    // Check for high anxiety frequency
    int anxietyCount = moods.where((m) => m.emotion.toLowerCase() == 'anxious').length;
    if (moods.isNotEmpty && anxietyCount / moods.length > 0.5) {
      concerns.add('frequent_anxiety');
    }

    return concerns;
  }

  /// Get personalization hints for response
  Map<String, dynamic> getPersonalizationHints(ConversationContext context) {
    final hints = <String, dynamic>{};

    // Name personalization
    hints['useName'] = context.userName != 'friend';
    hints['userName'] = context.userName;

    // Tone preference
    hints['preferredTone'] = context.preferences['preferredTone'] ?? 'casual';
    hints['humorEnabled'] = context.preferences['humorEnabled'] ?? true;

    // Recent context
    if (context.recentMessages.isNotEmpty) {
      final lastMessage = context.recentMessages.last;
      hints['lastEmotion'] = lastMessage.emotion;
      hints['hasRecentContext'] = true;
    } else {
      hints['hasRecentContext'] = false;
    }

    return hints;
  }
}

/// Conversation context for AI
class ConversationContext {
  final String userName;
  final Map<String, dynamic> preferences;
  final List<MessageContext> recentMessages;
  final Map<String, dynamic> emotionalPatterns;
  final String? detectedLanguageStyle;

  ConversationContext({
    required this.userName,
    required this.preferences,
    required this.recentMessages,
    required this.emotionalPatterns,
    this.detectedLanguageStyle,
  });

  Map<String, dynamic> toMap() {
    return {
      'userName': userName,
      'preferences': preferences,
      'recentMessages': recentMessages.map((m) => m.toMap()).toList(),
      'emotionalPatterns': emotionalPatterns,
      'detectedLanguageStyle': detectedLanguageStyle,
    };
  }
}

/// Individual message context
class MessageContext {
  final String text;
  final String sender;
  final String? emotion;

  MessageContext({
    required this.text,
    required this.sender,
    this.emotion,
  });

  Map<String, dynamic> toMap() {
    return {
      'text': text,
      'sender': sender,
      'emotion': emotion,
    };
  }
}

/// Emotional patterns analysis
class EmotionalPatterns {
  final String dominantMood;
  final double moodStability;
  final String recentTrend;
  final List<String> concerningPatterns;

  EmotionalPatterns({
    required this.dominantMood,
    required this.moodStability,
    required this.recentTrend,
    required this.concerningPatterns,
  });

  bool get hasConcerningPatterns => concerningPatterns.isNotEmpty;
}
