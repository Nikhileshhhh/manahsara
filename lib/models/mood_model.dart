import 'package:cloud_firestore/cloud_firestore.dart';

/// Mood history entry for tracking emotional trends
class MoodModel {
  final String moodId;
  final String uid;
  final String emotion;
  final double confidenceScore;
  final DateTime timestamp;
  final String? trigger; // What caused this mood
  final String? notes;

  MoodModel({
    required this.moodId,
    required this.uid,
    required this.emotion,
    required this.confidenceScore,
    required this.timestamp,
    this.trigger,
    this.notes,
  });

  factory MoodModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return MoodModel(
      moodId: doc.id,
      uid: data['uid'] ?? '',
      emotion: data['emotion'] ?? 'neutral',
      confidenceScore: (data['confidenceScore'] ?? 0.5).toDouble(),
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      trigger: data['trigger'],
      notes: data['notes'],
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'uid': uid,
      'emotion': emotion,
      'confidenceScore': confidenceScore,
      'timestamp': Timestamp.fromDate(timestamp),
      'trigger': trigger,
      'notes': notes,
    };
  }

  /// Get emoji for this mood
  String get emoji {
    switch (emotion.toLowerCase()) {
      case 'happy':
        return '😊';
      case 'excited':
        return '🎉';
      case 'sad':
        return '😢';
      case 'anxious':
        return '😰';
      case 'stressed':
        return '😫';
      case 'angry':
        return '😤';
      case 'lonely':
        return '🥺';
      case 'hopeful':
        return '🌟';
      case 'confused':
        return '😕';
      default:
        return '😐';
    }
  }
}

/// Aggregated mood statistics
class MoodStats {
  final String dominantMood;
  final Map<String, int> moodCounts;
  final double averageConfidence;
  final List<MoodModel> recentMoods;

  MoodStats({
    required this.dominantMood,
    required this.moodCounts,
    required this.averageConfidence,
    required this.recentMoods,
  });

  factory MoodStats.fromMoods(List<MoodModel> moods) {
    if (moods.isEmpty) {
      return MoodStats(
        dominantMood: 'neutral',
        moodCounts: {},
        averageConfidence: 0.5,
        recentMoods: [],
      );
    }

    // Count moods
    final counts = <String, int>{};
    double totalConfidence = 0;

    for (final mood in moods) {
      counts[mood.emotion] = (counts[mood.emotion] ?? 0) + 1;
      totalConfidence += mood.confidenceScore;
    }

    // Find dominant mood
    String dominant = 'neutral';
    int maxCount = 0;
    counts.forEach((mood, count) {
      if (count > maxCount) {
        maxCount = count;
        dominant = mood;
      }
    });

    return MoodStats(
      dominantMood: dominant,
      moodCounts: counts,
      averageConfidence: totalConfidence / moods.length,
      recentMoods: moods.take(10).toList(),
    );
  }
}
