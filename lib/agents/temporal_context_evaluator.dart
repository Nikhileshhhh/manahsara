import 'dart:math';
import '../services/firestore_service.dart';
import '../models/message_model.dart';
import '../config/constants.dart';

/// Temporal Context Evaluator
/// Detects conversation re-entry scenarios and determines appropriate response mode
/// 
/// Time Gap Thresholds:
/// - SHORT_GAP: < 6 hours → normal continuation
/// - MEDIUM_GAP: 6–24 hours → light acknowledgment
/// - LONG_GAP: > 24 hours → full re-entry behavior
/// - VERY_LONG_GAP: > 3 days → warm restart with memory reference
class TemporalContextEvaluator {
  final FirestoreService _firestoreService;
  final Random _random = Random();

  // Time gap thresholds in hours
  static const int shortGapHours = 6;
  static const int mediumGapHours = 24;
  static const int longGapHours = 24; // Same as medium end
  static const int veryLongGapHours = 72; // 3 days

  TemporalContextEvaluator(this._firestoreService);

  /// Evaluate the temporal context of a new message
  Future<TemporalContext> evaluate({
    required String uid,
    required String conversationId,
  }) async {
    try {
      // Get recent messages to find last user message
      final recentMessages = await _firestoreService.getRecentMessages(
        conversationId,
        limit: 20,
      );

      if (recentMessages.isEmpty) {
        // First conversation - treat as new user
        return TemporalContext(
          state: ConversationState.newConversation,
          gapType: TimeGapType.none,
          hoursSinceLastMessage: 0,
          shouldAcknowledgeGap: false,
          reEntryStyle: null,
        );
      }

      // Find the last user message
      MessageModel? lastUserMessage;
      for (final msg in recentMessages.reversed) {
        if (msg.isFromUser) {
          lastUserMessage = msg;
          break;
        }
      }

      if (lastUserMessage == null) {
        // No previous user messages
        return TemporalContext(
          state: ConversationState.continuation,
          gapType: TimeGapType.short,
          hoursSinceLastMessage: 0,
          shouldAcknowledgeGap: false,
          reEntryStyle: null,
        );
      }

      // Calculate time gap
      final now = DateTime.now();
      final lastMessageTime = lastUserMessage.timestamp;
      final hoursSinceLastMessage = now.difference(lastMessageTime).inHours;

      // Determine gap type and state
      final gapType = _determineGapType(hoursSinceLastMessage);
      final state = _determineConversationState(gapType);
      final shouldAcknowledge = _shouldAcknowledgeGap(gapType);
      final reEntryStyle = shouldAcknowledge ? _selectReEntryStyle(gapType) : null;

      print('TemporalContextEvaluator: Gap=${hoursSinceLastMessage}h, Type=$gapType, State=$state');

      return TemporalContext(
        state: state,
        gapType: gapType,
        hoursSinceLastMessage: hoursSinceLastMessage,
        shouldAcknowledgeGap: shouldAcknowledge,
        reEntryStyle: reEntryStyle,
        lastUserMessageTime: lastMessageTime,
      );
    } catch (e) {
      print('TemporalContextEvaluator: Error evaluating context: $e');
      return TemporalContext(
        state: ConversationState.continuation,
        gapType: TimeGapType.short,
        hoursSinceLastMessage: 0,
        shouldAcknowledgeGap: false,
        reEntryStyle: null,
      );
    }
  }

  /// Determine the type of time gap
  TimeGapType _determineGapType(int hours) {
    if (hours < shortGapHours) return TimeGapType.short;
    if (hours < mediumGapHours) return TimeGapType.medium;
    if (hours < veryLongGapHours) return TimeGapType.long;
    return TimeGapType.veryLong;
  }

  /// Determine conversation state based on gap type
  ConversationState _determineConversationState(TimeGapType gapType) {
    switch (gapType) {
      case TimeGapType.short:
        return ConversationState.continuation;
      case TimeGapType.medium:
        return ConversationState.continuation; // Light acknowledgment but still continuation
      case TimeGapType.long:
      case TimeGapType.veryLong:
        return ConversationState.reEntry;
      case TimeGapType.none:
        return ConversationState.newConversation;
    }
  }

  /// Determine if gap should be acknowledged
  /// Uses probabilistic approach for human-like behavior
  bool _shouldAcknowledgeGap(TimeGapType gapType) {
    switch (gapType) {
      case TimeGapType.short:
      case TimeGapType.none:
        return false;
      case TimeGapType.medium:
        // 30% chance to acknowledge medium gaps
        return _random.nextDouble() < 0.30;
      case TimeGapType.long:
        // 70% chance to acknowledge, 30% playful
        return true; // Always acknowledge, but style varies
      case TimeGapType.veryLong:
        return true; // Always acknowledge very long gaps
    }
  }

  /// Select re-entry style with probabilistic variation
  ReEntryStyle _selectReEntryStyle(TimeGapType gapType) {
    final roll = _random.nextDouble();

    switch (gapType) {
      case TimeGapType.medium:
        // Light acknowledgment
        return ReEntryStyle.lightAcknowledgment;
      case TimeGapType.long:
        // 70% warm, 30% playful
        return roll < 0.70 ? ReEntryStyle.warmReEntry : ReEntryStyle.playfulReEntry;
      case TimeGapType.veryLong:
        // 60% warm with memory, 40% playful
        return roll < 0.60 ? ReEntryStyle.warmWithMemory : ReEntryStyle.playfulReEntry;
      default:
        return ReEntryStyle.lightAcknowledgment;
    }
  }

  /// Get a re-entry message based on style
  String getReEntryMessage(ReEntryStyle style, String userName) {
    final messages = _getMessagesForStyle(style);
    final message = messages[_random.nextInt(messages.length)];
    return message.replaceAll('{name}', userName);
  }

  /// Get appropriate messages for each re-entry style
  List<String> _getMessagesForStyle(ReEntryStyle style) {
    switch (style) {
      case ReEntryStyle.lightAcknowledgment:
        return AppConstants.lightReEntryMessages;
      case ReEntryStyle.warmReEntry:
        return AppConstants.warmReEntryMessages;
      case ReEntryStyle.playfulReEntry:
        return AppConstants.playfulReEntryMessages;
      case ReEntryStyle.warmWithMemory:
        return AppConstants.warmWithMemoryMessages;
    }
  }

  /// Get Gemini prompt modifier for re-entry context
  String getPromptModifier(TemporalContext context) {
    if (!context.shouldAcknowledgeGap) {
      return '';
    }

    switch (context.gapType) {
      case TimeGapType.medium:
        return '''
TEMPORAL CONTEXT: The user is returning after several hours. 
You may lightly acknowledge this ("hey, you're back" or similar) but don't make it a big deal.
Continue naturally as a friend would.''';

      case TimeGapType.long:
        return '''
TEMPORAL CONTEXT: The user is returning after more than a day of absence.
BE A HUMAN: Acknowledge the time gap naturally like a real friend would.
Examples: "hey… it's been a while" / "yo, long time" / "hey stranger"
Ask a gentle check-in question: "how've you been?" / "what's new?"
DO NOT immediately continue the previous conversation without acknowledging the gap.
Reset conversational flow naturally before diving into anything.''';

      case TimeGapType.veryLong:
        return '''
TEMPORAL CONTEXT: The user is returning after several days of absence.
BE A HUMAN: Warmly acknowledge the long gap. This is a reunion moment.
Examples: "hey… wow, it's been a while. how've you been?" / "yo, long time no see 😅 what's new?"
You may gently reference past context ONLY AFTER acknowledging the gap.
Tone: warm, caring, genuinely happy to see them back.
DO NOT be robotic or analytical about the time gap.''';

      default:
        return '';
    }
  }
}

/// Temporal context result
class TemporalContext {
  final ConversationState state;
  final TimeGapType gapType;
  final int hoursSinceLastMessage;
  final bool shouldAcknowledgeGap;
  final ReEntryStyle? reEntryStyle;
  final DateTime? lastUserMessageTime;

  TemporalContext({
    required this.state,
    required this.gapType,
    required this.hoursSinceLastMessage,
    required this.shouldAcknowledgeGap,
    this.reEntryStyle,
    this.lastUserMessageTime,
  });

  bool get isReEntry => state == ConversationState.reEntry;
  bool get isNewConversation => state == ConversationState.newConversation;

  Map<String, dynamic> toMap() {
    return {
      'state': state.name,
      'gapType': gapType.name,
      'hoursSinceLastMessage': hoursSinceLastMessage,
      'shouldAcknowledgeGap': shouldAcknowledgeGap,
      'reEntryStyle': reEntryStyle?.name,
    };
  }
}

/// Conversation state based on temporal analysis
enum ConversationState {
  newConversation,  // First time user or no previous messages
  continuation,     // Normal continuation of recent conversation
  reEntry,          // User returning after significant gap
}

/// Types of time gaps between messages
enum TimeGapType {
  none,       // New conversation
  short,      // < 6 hours
  medium,     // 6-24 hours
  long,       // 24-72 hours
  veryLong,   // > 72 hours (3+ days)
}

/// Re-entry response styles
enum ReEntryStyle {
  lightAcknowledgment,  // Medium gap - casual "hey you're back"
  warmReEntry,          // Long gap - "hey, it's been a while, how are you?"
  playfulReEntry,       // Playful variation - "look who's back 👀"
  warmWithMemory,       // Very long gap - acknowledge + reference past context
}
