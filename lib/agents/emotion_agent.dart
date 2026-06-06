import '../config/constants.dart';
import '../models/message_model.dart';

/// Emotion Analysis Agent
/// Deeply analyzes user text to detect emotions and crisis states
class EmotionAgent {
  /// Analyze text for emotions
  EmotionData analyzeEmotion(String text) {
    final lowerText = text.toLowerCase();

    // Check for crisis first (highest priority)
    if (_isCrisis(lowerText)) {
      return EmotionData(
        primaryEmotion: 'distress',
        confidence: 0.95,
        isCrisis: true,
        isDistressed: true,
      );
    }

    // Check for distress indicators
    if (_isDistressed(lowerText)) {
      return EmotionData(
        primaryEmotion: _detectDistressType(lowerText),
        confidence: 0.8,
        isCrisis: false,
        isDistressed: true,
      );
    }

    // Analyze for other emotions
    final emotionScores = _calculateEmotionScores(lowerText);
    final primaryEmotion = _getPrimaryEmotion(emotionScores);
    final confidence = emotionScores[primaryEmotion] ?? 0.5;

    return EmotionData(
      primaryEmotion: primaryEmotion,
      confidence: confidence,
      emotionScores: emotionScores,
      isCrisis: false,
      isDistressed: false,
    );
  }

  /// Check if message indicates crisis
  bool _isCrisis(String text) {
    for (final keyword in AppConstants.crisisKeywords) {
      if (text.contains(keyword)) {
        return true;
      }
    }
    return false;
  }

  /// Check if message indicates distress
  bool _isDistressed(String text) {
    for (final indicator in AppConstants.distressIndicators) {
      if (text.contains(indicator)) {
        return true;
      }
    }
    return false;
  }

  /// Detect type of distress
  String _detectDistressType(String text) {
    if (text.contains('hopeless') || text.contains('no hope')) {
      return 'hopeless';
    }
    if (text.contains('anxious') || text.contains('panic')) {
      return 'anxious';
    }
    if (text.contains('overwhelm')) {
      return 'stressed';
    }
    return 'sad';
  }

  /// Calculate emotion scores from text
  Map<String, double> _calculateEmotionScores(String text) {
    final scores = <String, double>{};

    // Happy indicators
    scores['happy'] = _scoreEmotion(text, [
      'happy', 'glad', 'great', 'awesome', 'amazing', 'wonderful',
      'excited', 'love', 'yay', '😊', '😄', '🎉', 'haha', 'lol',
      'good', 'nice', 'fantastic', 'brilliant', 'blessed',
    ]);

    // Sad indicators
    scores['sad'] = _scoreEmotion(text, [
      'sad', 'down', 'depressed', 'unhappy', 'miserable', 'crying',
      'cry', 'tears', 'hurt', 'pain', 'lonely', 'alone', 'miss',
      '😢', '😭', 'sucks', 'terrible', 'awful',
    ]);

    // Anxious indicators
    scores['anxious'] = _scoreEmotion(text, [
      'anxious', 'worried', 'nervous', 'scared', 'afraid', 'fear',
      'panic', 'stress', 'tense', 'uneasy', 'restless', 'on edge',
      'can\'t sleep', 'overthinking', '😰',
    ]);

    // Stressed indicators
    scores['stressed'] = _scoreEmotion(text, [
      'stressed', 'overwhelmed', 'exhausted', 'burnt out', 'tired',
      'too much', 'can\'t handle', 'pressure', 'deadline', 'busy',
      'overworked', 'drained', '😫',
    ]);

    // Angry indicators
    scores['angry'] = _scoreEmotion(text, [
      'angry', 'mad', 'furious', 'annoyed', 'irritated', 'pissed',
      'hate', 'frustrated', 'rage', 'ugh', 'unfair', '😤', '😠',
    ]);

    // Lonely indicators
    scores['lonely'] = _scoreEmotion(text, [
      'lonely', 'alone', 'isolated', 'no one', 'nobody', 'friendless',
      'disconnected', 'left out', 'forgotten', 'invisible',
    ]);

    // Humorous/playful indicators
    scores['humorous'] = _scoreEmotion(text, [
      'haha', 'lol', 'lmao', 'rofl', 'joke', 'funny', 'hilarious',
      'kidding', '😂', '🤣', 'just messing', 'trolling',
    ]);

    // Normalize scores
    double total = scores.values.fold(0, (a, b) => a + b);
    if (total > 0) {
      scores.forEach((key, value) {
        scores[key] = value / total;
      });
    } else {
      scores['neutral'] = 1.0;
    }

    return scores;
  }

  /// Score a specific emotion based on keyword matches
  double _scoreEmotion(String text, List<String> keywords) {
    int matches = 0;
    for (final keyword in keywords) {
      if (text.contains(keyword)) {
        matches++;
      }
    }
    return matches.toDouble();
  }

  /// Get the primary emotion from scores
  String _getPrimaryEmotion(Map<String, double> scores) {
    String primary = 'neutral';
    double maxScore = 0;

    scores.forEach((emotion, score) {
      if (score > maxScore) {
        maxScore = score;
        primary = emotion;
      }
    });

    return primary;
  }
}
