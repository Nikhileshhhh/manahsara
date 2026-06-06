import '../config/constants.dart';
import '../models/message_model.dart';

/// Safety & Crisis Agent
/// HIGH PRIORITY - Detects self-harm, suicide, and extreme distress
/// ALWAYS takes precedence over other agents
class SafetyAgent {
  /// Check message for crisis indicators
  /// Returns crisis response if detected, null otherwise
  CrisisResult? checkForCrisis(String text) {
    final lowerText = text.toLowerCase();

    // Check for immediate crisis keywords
    for (final keyword in AppConstants.crisisKeywords) {
      if (lowerText.contains(keyword)) {
        return CrisisResult(
          isCrisis: true,
          severity: CrisisSeverity.high,
          detectedKeyword: keyword,
          suggestedResponse: _getCrisisResponse(CrisisSeverity.high),
        );
      }
    }

    // Check for distress indicators
    for (final indicator in AppConstants.distressIndicators) {
      if (lowerText.contains(indicator)) {
        return CrisisResult(
          isCrisis: false,
          severity: CrisisSeverity.moderate,
          detectedKeyword: indicator,
          suggestedResponse: _getCrisisResponse(CrisisSeverity.moderate),
        );
      }
    }

    return null;
  }

  /// Get appropriate crisis response
  String _getCrisisResponse(CrisisSeverity severity) {
    switch (severity) {
      case CrisisSeverity.high:
        return '''hey, i'm really glad you reached out to me. what you're feeling is real and it matters.

please know you're not alone in this. i'm here for you 💙

i think it would really help to talk to someone who can support you better than i can. would you consider reaching out to a helpline or someone you trust?

${AppConstants.helplineInfo}''';

      case CrisisSeverity.moderate:
        return '''i hear you. that sounds really overwhelming, and it takes courage to share that.

i'm here with you. would you like to talk more about what's going on?

if you ever feel like things are getting too heavy, please don't hesitate to reach out to someone you trust or a professional. you deserve support 💙''';

      case CrisisSeverity.low:
        return '''it sounds like you're going through something tough. i'm here to listen.

want to tell me more about it? no pressure - we can talk about whatever you need.''';
    }
  }

  /// Generate safe response for crisis situation
  String getSafeResponse({
    required String userMessage,
    required CrisisSeverity severity,
    String? userName,
  }) {
    final name = userName ?? 'friend';

    // High severity - immediate support
    if (severity == CrisisSeverity.high) {
      return '''$name, thank you for trusting me with this. what you're going through sounds incredibly difficult.

your life matters. you matter. please believe that 💙

i really think talking to someone trained to help would be valuable right now. you deserve that support.

${AppConstants.helplineInfo}

i'm still here too. you're not facing this alone.''';
    }

    // Moderate severity - supportive + gentle recommendation
    if (severity == CrisisSeverity.moderate) {
      return '''hey $name, i can hear that you're really struggling right now.

it's okay to feel this way, and it's brave that you're talking about it.

i'm here for you. would you like to tell me more about what's been going on?

if things ever feel too heavy, please consider talking to someone professional - there's no shame in getting help 💙''';
    }

    // Low severity - empathetic listening
    return '''that sounds tough, $name. i'm here to listen.

what's been on your mind?''';
  }

  /// Check if response should include helpline info
  bool shouldIncludeHelpline(CrisisSeverity severity) {
    return severity == CrisisSeverity.high;
  }

  /// Validate that a generated response is safe
  bool isResponseSafe(String response) {
    final lowerResponse = response.toLowerCase();

    // Check for harmful content
    final unsafePatterns = [
      'you should hurt',
      'end your life',
      'give up',
      'no one cares about you',
      'you\'re worthless',
      'methods to',
      'how to die',
    ];

    for (final pattern in unsafePatterns) {
      if (lowerResponse.contains(pattern)) {
        return false;
      }
    }

    return true;
  }
}

/// Crisis detection result
class CrisisResult {
  final bool isCrisis;
  final CrisisSeverity severity;
  final String detectedKeyword;
  final String suggestedResponse;

  CrisisResult({
    required this.isCrisis,
    required this.severity,
    required this.detectedKeyword,
    required this.suggestedResponse,
  });
}

/// Crisis severity levels
enum CrisisSeverity {
  low,
  moderate,
  high,
}
