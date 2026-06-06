import 'dart:math';
import '../config/constants.dart';
import '../models/message_model.dart';

/// Topic Change Agent
/// Detects when to change conversation topics to lighten the mood
/// 
/// Triggers:
/// 1. User is calm but sad for a while
/// 2. User seems annoyed or frustrated
/// 3. Conversation is stuck in negative loop
/// 
/// Actions:
/// - Suggest movies, TV shows, sports, music
/// - Ask about user's interests
/// - Share fun random topics
class TopicChangeAgent {
  final Random _random = Random();
  
  // Track emotion history for detecting patterns
  final List<String> _recentEmotions = [];
  final List<bool> _recentAnnoyanceIndicators = [];
  int _sadMessageCount = 0;
  int _annoyedMessageCount = 0;
  DateTime? _lastTopicChange;
  String? _userLanguage;
  
  // Configuration
  static const int sadThreshold = 3; // Sad messages before topic change
  static const int annoyedThreshold = 2; // Annoyed messages before topic change
  static const int minMinutesBetweenTopicChanges = 5;

  /// Analyze message and determine if topic change is needed
  TopicChangeResult analyze({
    required String userMessage,
    required EmotionData emotion,
    required List<MessageModel> recentMessages,
  }) {
    // Track emotions
    _recentEmotions.add(emotion.primaryEmotion);
    if (_recentEmotions.length > 10) _recentEmotions.removeAt(0);
    
    // Detect language from user message
    _detectLanguage(userMessage);
    
    // Check for annoyance indicators
    final isAnnoyed = _detectAnnoyance(userMessage, emotion);
    _recentAnnoyanceIndicators.add(isAnnoyed);
    if (_recentAnnoyanceIndicators.length > 5) _recentAnnoyanceIndicators.removeAt(0);
    
    // Check for prolonged sadness
    final isSad = _isSadEmotion(emotion.primaryEmotion);
    if (isSad) {
      _sadMessageCount++;
    } else if (_isPositiveEmotion(emotion.primaryEmotion)) {
      _sadMessageCount = 0; // Reset on positive emotion
    }
    
    // Check for annoyance buildup
    if (isAnnoyed) {
      _annoyedMessageCount++;
    } else {
      _annoyedMessageCount = (_annoyedMessageCount > 0) ? _annoyedMessageCount - 1 : 0;
    }
    
    // Decide if topic change is needed
    final shouldChangeTopic = _shouldChangeTopic();
    
    if (shouldChangeTopic) {
      final topicChange = _selectTopicChange();
      _lastTopicChange = DateTime.now();
      _sadMessageCount = 0;
      _annoyedMessageCount = 0;
      
      return TopicChangeResult(
        shouldChangeTopic: true,
        topicType: topicChange.type,
        topicMessage: topicChange.message,
        detectedLanguage: _userLanguage,
      );
    }
    
    return TopicChangeResult(
      shouldChangeTopic: false,
      detectedLanguage: _userLanguage,
    );
  }
  
  /// Detect if topic change is warranted
  bool _shouldChangeTopic() {
    // Don't change topics too frequently
    if (_lastTopicChange != null) {
      final minutesSinceLastChange = DateTime.now().difference(_lastTopicChange!).inMinutes;
      if (minutesSinceLastChange < minMinutesBetweenTopicChanges) {
        return false;
      }
    }
    
    // Check for prolonged sadness
    if (_sadMessageCount >= sadThreshold) {
      print('TopicChangeAgent: Prolonged sadness detected ($sadMessageCount messages)');
      return true;
    }
    
    // Check for annoyance
    if (_annoyedMessageCount >= annoyedThreshold) {
      print('TopicChangeAgent: Annoyance detected ($annoyedMessageCount messages)');
      return true;
    }
    
    // Check for emotion pattern: all recent emotions are negative
    if (_recentEmotions.length >= 4) {
      final lastFour = _recentEmotions.sublist(_recentEmotions.length - 4);
      final recentNegative = lastFour.every((e) => _isNegativeEmotion(e));
      if (recentNegative) {
        print('TopicChangeAgent: Negative emotion pattern detected');
        return true;
      }
    }
    
    return false;
  }
  
  /// Detect annoyance from message content and emotion
  bool _detectAnnoyance(String message, EmotionData emotion) {
    final lowered = message.toLowerCase();
    
    // Direct annoyance indicators
    final annoyanceWords = [
      'annoyed', 'annoying', 'frustrated', 'irritated', 'ugh',
      'whatever', 'fine', 'okay fine', 'leave me alone',
      'stop', 'not now', 'dont want to talk', 'don\'t want',
      'not in the mood', 'drop it', 'enough', 'stop asking',
      'irritating', 'boring', 'bored', 'same thing',
    ];
    
    // Short dismissive responses
    final shortDismissive = ['ok', 'okay', 'fine', 'k', 'hmm', 'mhm', 'idk', 'nothing'];
    
    for (final word in annoyanceWords) {
      if (lowered.contains(word)) return true;
    }
    
    // Short responses after several exchanges might indicate annoyance
    if (message.length < 5 && shortDismissive.contains(lowered.trim())) {
      // Check if this is a pattern
      if (_recentAnnoyanceIndicators.where((a) => a).length >= 1) {
        return true;
      }
    }
    
    // Emotion indicates frustration
    if (['frustrated', 'annoyed', 'angry'].contains(emotion.primaryEmotion.toLowerCase())) {
      return true;
    }
    
    return false;
  }
  
  /// Detect language from user message
  void _detectLanguage(String message) {
    final lowered = message.toLowerCase();
    
    // Hindi indicators (romanized)
    final hindiPatterns = [
      'kya', 'hai', 'nahi', 'mujhe', 'mera', 'tera', 'tumhara',
      'kaise', 'kyun', 'kahan', 'accha', 'theek', 'haan', 'han',
      'bhai', 'yaar', 'dost', 'karo', 'batao', 'bolo', 'samajh',
      'pata', 'dekho', 'suno', 'chal', 'rehne', 'jaane', 'aana',
      'bohot', 'bahut', 'bilkul', 'abhi', 'baad', 'pehle',
      'mein', 'maine', 'hum', 'tum', 'aap', 'woh', 'yeh',
    ];
    
    // Telugu indicators (romanized)
    final teluguPatterns = [
      'emi', 'ela', 'enduku', 'nenu', 'naku', 'meeru', 'nee',
      'chala', 'bagundi', 'pattindi', 'undi', 'ledu', 'kavali',
      'ante', 'aythe', 'kani', 'mari', 'inka',
    ];
    
    // Tamil indicators (romanized)
    final tamilPatterns = [
      'enna', 'epdi', 'yaar', 'naan', 'nee', 'ungal',
      'seri', 'illa', 'iruku', 'poiduchu', 'vaa', 'po',
    ];
    
    int hindiScore = 0;
    int teluguScore = 0;
    int tamilScore = 0;
    
    for (final word in lowered.split(RegExp(r'\s+'))) {
      if (hindiPatterns.contains(word)) hindiScore++;
      if (teluguPatterns.contains(word)) teluguScore++;
      if (tamilPatterns.contains(word)) tamilScore++;
    }
    
    // Determine language
    if (hindiScore > 1 || (hindiScore == 1 && message.length < 20)) {
      _userLanguage = 'Hindi (romanized)';
    } else if (teluguScore > 1) {
      _userLanguage = 'Telugu (romanized)';
    } else if (tamilScore > 1) {
      _userLanguage = 'Tamil (romanized)';
    } else if (_userLanguage == null) {
      _userLanguage = 'English';
    }
    
    print('TopicChangeAgent: Detected language: $_userLanguage');
  }
  
  /// Select a topic change
  _TopicChange _selectTopicChange() {
    final types = TopicType.values;
    final selectedType = types[_random.nextInt(types.length)];
    
    List<String> messages;
    switch (selectedType) {
      case TopicType.movies:
        messages = AppConstants.topicChangeMovies;
        break;
      case TopicType.series:
        messages = AppConstants.topicChangeSeries;
        break;
      case TopicType.sports:
        messages = AppConstants.topicChangeSports;
        break;
      case TopicType.music:
        messages = AppConstants.topicChangeMusic;
        break;
      case TopicType.general:
        messages = AppConstants.topicChangeGeneral;
        break;
    }
    
    return _TopicChange(
      type: selectedType,
      message: messages[_random.nextInt(messages.length)],
    );
  }
  
  /// Check if emotion indicates sadness
  bool _isSadEmotion(String emotion) {
    return ['sad', 'down', 'low', 'upset', 'hopeless', 'lonely'].contains(emotion.toLowerCase());
  }
  
  /// Check if emotion is positive
  bool _isPositiveEmotion(String emotion) {
    return ['happy', 'excited', 'grateful', 'content', 'joyful'].contains(emotion.toLowerCase());
  }
  
  /// Check if emotion is negative
  bool _isNegativeEmotion(String emotion) {
    return ['sad', 'anxious', 'stressed', 'angry', 'frustrated', 'lonely', 'hopeless']
        .contains(emotion.toLowerCase());
  }
  
  /// Get language instruction for Gemini prompt
  String getLanguageInstruction() {
    if (_userLanguage == null || _userLanguage == 'English') {
      return '';
    }
    
    return '''
LANGUAGE REQUIREMENT:
The user is typing in $_userLanguage typed in English script.
You MUST respond in the same language using English letters (romanized).
Do NOT respond in English. Match their language style.
Examples for Hindi: "haan bhai", "kya hua", "batao na"
''';
  }
  
  /// Reset tracking
  void reset() {
    _recentEmotions.clear();
    _recentAnnoyanceIndicators.clear();
    _sadMessageCount = 0;
    _annoyedMessageCount = 0;
    _lastTopicChange = null;
  }
}

/// Result of topic change analysis
class TopicChangeResult {
  final bool shouldChangeTopic;
  final TopicType? topicType;
  final String? topicMessage;
  final String? detectedLanguage;

  TopicChangeResult({
    required this.shouldChangeTopic,
    this.topicType,
    this.topicMessage,
    this.detectedLanguage,
  });
}

/// Types of topics to switch to
enum TopicType {
  movies,
  series,
  sports,
  music,
  general,
}

class _TopicChange {
  final TopicType type;
  final String message;

  _TopicChange({required this.type, required this.message});
}
