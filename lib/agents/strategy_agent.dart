import '../models/message_model.dart';
import '../config/constants.dart';
import 'safety_agent.dart';

/// Response Strategy Agent
/// Decides the appropriate response style based on user state
class StrategyAgent {
  /// Determine response strategy
  ResponseStrategy determineStrategy({
    required EmotionData emotion,
    required CrisisResult? crisisResult,
    required Map<String, dynamic> context,
  }) {
    // Crisis takes absolute priority
    if (crisisResult != null && crisisResult.isCrisis) {
      return ResponseStrategy(
        type: StrategyType.crisis,
        tone: 'supportive',
        allowHumor: false,
        intensity: 1.0,
        guidelines: [
          'Be calm and supportive',
          'Validate their feelings',
          'Suggest professional help gently',
          'Include helpline information',
          'Never minimize their experience',
        ],
      );
    }

    // Distressed but not crisis
    if (emotion.isDistressed || (crisisResult?.severity == CrisisSeverity.moderate)) {
      return ResponseStrategy(
        type: StrategyType.empathetic,
        tone: 'gentle',
        allowHumor: false,
        intensity: 0.8,
        guidelines: [
          'Show you understand',
          'Be present and caring',
          'Ask gentle follow-up questions',
          'Offer comfort, not solutions',
        ],
      );
    }

    // Determine based on primary emotion
    return _strategyForEmotion(emotion, context);
  }

  /// Get strategy based on detected emotion
  ResponseStrategy _strategyForEmotion(
    EmotionData emotion,
    Map<String, dynamic> context,
  ) {
    final humorEnabled = context['humorEnabled'] ?? true;
    final preferredTone = context['preferredTone'] ?? 'casual';

    switch (emotion.primaryEmotion.toLowerCase()) {
      case 'happy':
      case 'excited':
        return ResponseStrategy(
          type: StrategyType.celebratory,
          tone: 'enthusiastic',
          allowHumor: humorEnabled,
          intensity: 0.9,
          guidelines: [
            'Match their positive energy',
            'Celebrate with them',
            'Ask what made them happy',
            'Light playfulness is okay',
          ],
        );

      case 'sad':
        return ResponseStrategy(
          type: StrategyType.empathetic,
          tone: 'gentle',
          allowHumor: false,
          intensity: 0.7,
          guidelines: [
            'Acknowledge their sadness',
            'Be present without fixing',
            'Ask if they want to talk',
            'Remind them you\'re here',
          ],
        );

      case 'anxious':
        return ResponseStrategy(
          type: StrategyType.calming,
          tone: 'reassuring',
          allowHumor: false,
          intensity: 0.6,
          guidelines: [
            'Be calm and grounding',
            'Validate the anxiety is real',
            'Offer breathing suggestion gently',
            'Don\'t dismiss their worries',
          ],
        );

      case 'stressed':
        return ResponseStrategy(
          type: StrategyType.supportive,
          tone: 'understanding',
          allowHumor: false,
          intensity: 0.7,
          guidelines: [
            'Acknowledge the pressure',
            'Don\'t add more to think about',
            'Be a calm presence',
            'Maybe ask what would help',
          ],
        );

      case 'angry':
        return ResponseStrategy(
          type: StrategyType.validating,
          tone: 'understanding',
          allowHumor: false,
          intensity: 0.6,
          guidelines: [
            'Let them vent',
            'Don\'t try to calm them immediately',
            'Validate the feeling, not necessarily the cause',
            'Be on their side',
          ],
        );

      case 'lonely':
        return ResponseStrategy(
          type: StrategyType.connecting,
          tone: 'warm',
          allowHumor: false,
          intensity: 0.8,
          guidelines: [
            'Remind them you\'re here',
            'Ask about their day',
            'Show genuine interest',
            'Be a present friend',
          ],
        );

      case 'humorous':
        return ResponseStrategy(
          type: StrategyType.playful,
          tone: 'fun',
          allowHumor: humorEnabled,
          intensity: 0.8,
          guidelines: [
            'Match their playful energy',
            'Banter is okay',
            'Light teasing if appropriate',
            'Keep it friend-level',
          ],
        );

      default:
        return ResponseStrategy(
          type: StrategyType.casual,
          tone: preferredTone,
          allowHumor: humorEnabled,
          intensity: 0.5,
          guidelines: [
            'Be friendly and natural',
            'Match their energy level',
            'Show interest in them',
          ],
        );
    }
  }

  /// Get prompt modifier for Gemini
  String getPromptModifier(ResponseStrategy strategy) {
    switch (strategy.type) {
      case StrategyType.crisis:
        return 'RESPOND WITH CARE: User may be in crisis. Be calm, supportive, validating. Suggest professional help. Include helpline.';
      
      case StrategyType.empathetic:
        return 'Be gentle and understanding. Validate their feelings. Show you care.';
      
      case StrategyType.calming:
        return 'Be calm and grounding. Reassure without dismissing. Help them feel less anxious.';
      
      case StrategyType.celebratory:
        return 'Match their positive energy! Celebrate with them. Be enthusiastic.';
      
      case StrategyType.supportive:
        return 'Be understanding of their stress. Don\'t add pressure. Be a calm friend.';
      
      case StrategyType.validating:
        return 'Let them express their anger. Validate without judgment. Be on their side.';
      
      case StrategyType.connecting:
        return 'Be warm and present. Remind them they\'re not alone. Show genuine interest.';
      
      case StrategyType.playful:
        return 'Be fun and playful! Banter is okay. Match their humorous energy.';
      
      case StrategyType.casual:
        return 'Be friendly and natural. Just chat like a good friend would.';
      
      case StrategyType.doNotSend:
        return ''; // No prompt needed - message should not be sent
    }
  }
}

/// Response strategy result
class ResponseStrategy {
  final StrategyType type;
  final String tone;
  final bool allowHumor;
  final double intensity; // 0-1 scale
  final List<String> guidelines;

  ResponseStrategy({
    required this.type,
    required this.tone,
    required this.allowHumor,
    required this.intensity,
    required this.guidelines,
  });
}

/// Strategy types
enum StrategyType {
  crisis,
  empathetic,
  calming,
  celebratory,
  supportive,
  validating,
  connecting,
  playful,
  casual,
  doNotSend, // For proactive messaging - skip this user
}

