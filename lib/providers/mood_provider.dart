import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/mood_model.dart';
import '../services/firestore_service.dart';

/// Mood Provider for managing mood history and current mood state
class MoodProvider extends ChangeNotifier {
  final FirestoreService _firestoreService = FirestoreService();

  List<MoodModel> _moodHistory = [];
  MoodStats? _stats;
  bool _isLoading = false;
  
  // Current mood from home screen slider (0 = Heavy, 0.5 = Calm, 1 = Energetic)
  double _currentMoodValue = 0.5;
  String _currentMoodLabel = 'calm';
  DateTime? _currentMoodUpdatedAt;

  List<MoodModel> get moodHistory => _moodHistory;
  MoodStats? get stats => _stats;
  bool get isLoading => _isLoading;
  
  // Current mood getters
  double get currentMoodValue => _currentMoodValue;
  String get currentMoodLabel => _currentMoodLabel;
  DateTime? get currentMoodUpdatedAt => _currentMoodUpdatedAt;
  
  /// Get current mood as a descriptive string for AI context
  String get currentMoodDescription {
    if (_currentMoodValue < 0.33) {
      return 'heavy/low energy - feeling drained or down';
    } else if (_currentMoodValue < 0.66) {
      return 'calm/neutral - feeling balanced';
    } else {
      return 'energetic/high energy - feeling active or excited';
    }
  }
  
  /// Get mood emoji
  String get currentMoodEmoji {
    if (_currentMoodValue < 0.33) return '😔';
    if (_currentMoodValue < 0.66) return '😊';
    return '⚡';
  }

  /// Initialize mood tracking for user
  Future<void> initialize(String uid) async {
    _setLoading(true);

    try {
      // Load saved mood value
      await _loadSavedMoodValue();
      
      // Stream mood history
      _firestoreService.streamMoodHistory(uid).listen((moods) {
        _moodHistory = moods;
        _stats = MoodStats.fromMoods(moods);
        notifyListeners();
      });

      _setLoading(false);
    } catch (e) {
      _setLoading(false);
    }
  }
  
  /// Load saved mood value from SharedPreferences
  Future<void> _loadSavedMoodValue() async {
    final prefs = await SharedPreferences.getInstance();
    _currentMoodValue = prefs.getDouble('current_mood_value') ?? 0.5;
    _currentMoodLabel = prefs.getString('current_mood_label') ?? 'calm';
    final savedTime = prefs.getInt('current_mood_time');
    if (savedTime != null) {
      _currentMoodUpdatedAt = DateTime.fromMillisecondsSinceEpoch(savedTime);
    }
    notifyListeners();
  }
  
  /// Update current mood from home screen slider
  Future<void> setCurrentMood(double value, {String? uid}) async {
    _currentMoodValue = value;
    _currentMoodUpdatedAt = DateTime.now();
    
    // Determine mood label
    if (value < 0.33) {
      _currentMoodLabel = 'heavy';
    } else if (value < 0.66) {
      _currentMoodLabel = 'calm';
    } else {
      _currentMoodLabel = 'energetic';
    }
    
    // Save to SharedPreferences for persistence
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('current_mood_value', value);
    await prefs.setString('current_mood_label', _currentMoodLabel);
    await prefs.setInt('current_mood_time', _currentMoodUpdatedAt!.millisecondsSinceEpoch);
    
    // Also save to Firestore mood history if uid provided
    if (uid != null) {
      await _firestoreService.addMood(
        uid: uid,
        emotion: _currentMoodLabel,
        confidenceScore: 1.0,
        trigger: 'home_screen_check_in',
      );
    }
    
    print('MoodProvider: Current mood updated to $_currentMoodLabel ($value)');
    notifyListeners();
  }

  /// Get mood statistics
  Future<MoodStats> getMoodStats(String uid, {int days = 7}) async {
    return await _firestoreService.getMoodStats(uid, days: days);
  }

  /// Add manual mood entry
  Future<void> addMood({
    required String uid,
    required String emotion,
    String? trigger,
  }) async {
    await _firestoreService.addMood(
      uid: uid,
      emotion: emotion,
      confidenceScore: 1.0, // Manual entry = high confidence
      trigger: trigger,
    );
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
  
  /// Get weekly mood data for chart (7 days, normalized 0-1)
  /// Returns list of 7 values: [Mon, Tue, Wed, Thu, Fri, Sat, Sun]
  List<double> getWeeklyMoodData() {
    final now = DateTime.now();
    final weekData = <double>[0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5]; // Default neutral
    
    if (_moodHistory.isEmpty) {
      return weekData;
    }
    
    // Group moods by day of week (0 = Monday ... 6 = Sunday)
    final moodsByDay = <int, List<double>>{};
    
    for (final mood in _moodHistory) {
      final daysAgo = now.difference(mood.timestamp).inDays;
      if (daysAgo < 7) {
        // Get day index (0 = Monday)
        int dayIndex = (mood.timestamp.weekday - 1); // weekday: 1=Mon to 7=Sun
        
        // Convert emotion to numeric value (0 = low, 0.5 = neutral, 1 = high)
        double moodValue = _emotionToValue(mood.emotion);
        
        moodsByDay.putIfAbsent(dayIndex, () => []);
        moodsByDay[dayIndex]!.add(moodValue);
      }
    }
    
    // Calculate average for each day
    for (int i = 0; i < 7; i++) {
      if (moodsByDay.containsKey(i) && moodsByDay[i]!.isNotEmpty) {
        weekData[i] = moodsByDay[i]!.reduce((a, b) => a + b) / moodsByDay[i]!.length;
      }
    }
    
    return weekData;
  }

  /// Calculate current streak (consecutive days of logging)
  int getCurrentStreak() {
    if (_moodHistory.isEmpty) return 0;

    // Get unique dates (normalized to midnight)
    final uniqueDates = _moodHistory
        .map((m) => DateTime(m.timestamp.year, m.timestamp.month, m.timestamp.day))
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a)); // Sort desc (newest first)

    if (uniqueDates.isEmpty) return 0;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    // Check if the most recent log is today or yesterday
    // If last log was before yesterday, streak is broken -> 0
    if (uniqueDates.first != today && uniqueDates.first != yesterday) {
      return 0;
    }

    int streak = 1;
    // Iterate and check for consecutive days
    for (int i = 0; i < uniqueDates.length - 1; i++) {
      final current = uniqueDates[i];
      final next = uniqueDates[i + 1];
      
      final difference = current.difference(next).inDays;
      if (difference == 1) {
        streak++;
      } else {
        break;
      }
    }

    return streak;
  }
  
  /// Helper to convert emotion string to value (0-1)
  double _emotionToValue(String emotion) {
    switch (emotion.toLowerCase()) {
      // Low energy / negative
      case 'heavy':
      case 'sad':
      case 'depressed':
      case 'anxious':
      case 'stressed':
      case 'angry':
      case 'frustrated':
        return 0.2;
      
      // Slightly low
      case 'tired':
      case 'worried':
      case 'nervous':
        return 0.35;
      
      // Neutral / calm
      case 'calm':
      case 'neutral':
      case 'okay':
      case 'fine':
        return 0.5;
      
      // Slightly positive
      case 'content':
      case 'relaxed':
      case 'hopeful':
        return 0.65;
      
      // High energy / positive
      case 'energetic':
      case 'happy':
      case 'excited':
      case 'joyful':
      case 'grateful':
        return 0.8;
      
      default:
        return 0.5; // Default neutral
    }
  }
  
  /// Get pattern description for the week
  String getWeeklyPatternDescription() {
    final weekData = getWeeklyMoodData();
    final average = weekData.reduce((a, b) => a + b) / weekData.length;
    
    // Calculate variance
    double variance = 0;
    for (final v in weekData) {
      variance += (v - average) * (v - average);
    }
    variance /= weekData.length;
    
    // Determine pattern
    if (variance < 0.03) {
      return 'Stable pattern detected';
    } else if (variance < 0.08) {
      return 'Slight fluctuations this week';
    } else {
      return 'Variable mood pattern';
    }
  }
  
  /// Get pattern color (green = stable, yellow = variable, red = concerning)
  Color getPatternColor() {
    final weekData = getWeeklyMoodData();
    final average = weekData.reduce((a, b) => a + b) / weekData.length;
    
    double variance = 0;
    for (final v in weekData) {
      variance += (v - average) * (v - average);
    }
    variance /= weekData.length;
    
    if (variance < 0.03) {
      return const Color(0xFF4ADE80); // Green
    } else if (variance < 0.08) {
      return const Color(0xFFFBBF24); // Yellow
    } else {
      return const Color(0xFFF87171); // Red
    }
  }
  
  /// Get current day index (0 = Mon, 6 = Sun)
  int get todayIndex => DateTime.now().weekday - 1;
}
