import 'dart:math';

/// Humanization Agent
/// 
/// This agent transforms AI-generated responses into natural, human-like messages
/// that feel like texts from a real friend, not an AI assistant.
/// 
/// CORE PRINCIPLE: React emotionally FIRST, questions LAST
/// 
/// It runs AFTER response generation but BEFORE sending to user.
class HumanizationAgent {
  final Random _random = Random();
  
  // Casual fillers to inject naturally
  static const List<String> _fillers = [
    'honestly',
    'ngl',
    'kinda',
    'yeahhh',
    'hmm',
    'tbh',
    'lowkey',
    'like',
    'idk',
    'fr',
    'actually',
    'wait',
    'okay so',
  ];
  
  // Sentence starters for emotional reactions
  static const List<String> _emotionalStarters = [
    'aww',
    'ohh',
    'ahh',
    'oof',
    'damn',
    'wait',
    'omg',
    'yo',
    'bruh',
    'ayy',
    'yooo',
    'okay okay',
    'hey hey',
  ];
  
  // Robotic phrases to remove - EXPANDED LIST
  static const List<String> _roboticPhrases = [
    // Classic AI assistant phrases
    'I understand how you feel',
    'I\'m here to help',
    'As an AI',
    'I am an AI',
    'I\'m just an AI',
    'I don\'t have feelings',
    'I cannot',
    'I am not able to',
    'It sounds like you',
    'It seems like you',
    'I appreciate you sharing',
    'Thank you for sharing',
    'I\'m sorry to hear that',
    'That must be difficult',
    'Would you like to',
    'Is there anything else',
    'How can I assist',
    'I\'m here for you',
    'Please let me know',
    'Feel free to',
    
    // Additional formal/robotic phrases
    'I\'m happy to help',
    'Great question',
    'Certainly',
    'Absolutely',
    'Let\'s explore that',
    'That\'s a great point',
    'I can definitely help',
    'Allow me to',
    'I would be glad to',
    'Rest assured',
    'Please don\'t hesitate',
    'I completely understand',
    'That\'s perfectly valid',
    'I hear you',
    'That\'s very understandable',
    'I can imagine',
    'I can see why',
    'That makes total sense',
    'Of course',
    'Absolutely',
    'Definitely',
    'For sure',
  ];
  
  // Therapy/clinical phrases to remove
  static const List<String> _clinicalPhrases = [
    'validate',
    'process your emotions',
    'coping mechanism',
    'self-care',
    'boundaries',
    'mental health journey',
    'healing journey',
    'safe space',
    'support system',
    'reach out',
    'professional help',
    'seek help',
    'talk to someone',
    'it\'s okay to feel',
    'it\'s normal to feel',
    'your feelings are valid',
    'take care of yourself',
  ];

  // Phrases that indicate question-first responses
  static const List<String> _questionStarters = [
    'what',
    'how',
    'why',
    'can you',
    'could you',
    'would you',
    'do you',
    'did you',
    'are you',
    'is there',
  ];

  /// Main humanization method
  /// Transforms a response to feel like it's from a real friend
  /// 
  /// DETERMINISTIC PATTERN ENFORCED:
  /// 1. Emotion validation sentence
  /// 2. Short pause (line break)
  /// 3. Reflection
  /// 4. Optional question
  Future<String> humanize({
    required String text, 
    String? emotion,
    String? strategy,
    bool isCrisis = false,
    bool isReEntry = false,
    bool isRomanized = false,
  }) async {
    if (text.trim().isEmpty) {
      return "hmm let me think about that…";
    }
    
    // For re-entry, we might want to be a bit more careful/warm
    
    if (isCrisis) {
      // For crisis, be warm but don't over-casualize
      return _softHumanize(text);
    }
    
    String result = text;
    
    // Step 1: Remove robotic phrases (most important!)
    result = _removeRoboticPhrases(result);
    
    // Step 2: Convert to lowercase texting style
    result = _toLowercaseStyle(result);
    
    // Skip English-specific transformations for Romanized languages
    if (!isRomanized) {
      // Step 3: Add contractions and casual variants
      result = _addContractions(result);
      
      // Step 4: Add casual fillers
      result = _addFillers(result);
    }
    
    // Step 5: Add natural pauses (...)
    result = _addNaturalPauses(result);
    
    // Step 6: Break up long sentences
    result = _breakUpSentences(result);
    
    // Step 7: Add slight imperfections
    result = _addImperfections(result);
    
    // Step 8: Clean up and format
    result = _cleanUp(result);
    
    // Step 9: Add emotional reaction (if emotion provided and not re-entry/crisis)
    // Skip for Romanized as the prompt/fallback should handle language-specific emotions
    if (emotion != null && !isReEntry && !isCrisis && !isRomanized) {
      result = addEmotionalReaction(result, emotion);
    }
    
    // Step 10: Reorder to emotion-first
    if (!isReEntry) {
      result = reorderToEmotionFirst(result);
    }
    
    // Step 11: DETERMINISTIC - Enforce max 2 message pacing
    result = _enforceMessagePacing(result);
    
    return result;
  }
  
  /// DETERMINISTIC response shaping for mental health safety
  /// 
  /// Enforces pattern: Emotion → Validation → Reflection → Question
  /// This is NOT random - it guarantees emotional continuity.
  String shapeResponse({
    required String response,
    required String emotion,
    required String languageStyle,
    bool isHighEmotion = false,
  }) {
    // Don't shape empty responses
    if (response.trim().isEmpty) return response;
    
    // Get language-appropriate emotional starter
    final starter = _getLanguageAwareStarter(emotion, languageStyle);
    final validation = _getLanguageAwareValidation(emotion, languageStyle);
    
    // Check if response already has emotional structure
    if (_hasEmotionalStructure(response)) {
      return response;
    }
    
    // Build deterministic structure
    final buffer = StringBuffer();
    buffer.writeln(starter);
    if (isHighEmotion && validation.isNotEmpty) {
      buffer.writeln(validation);
    }
    buffer.write(response);
    
    return buffer.toString().trim();
  }
  
  /// Get language-aware emotional starter
  String _getLanguageAwareStarter(String emotion, String languageStyle) {
    final isLow = ['sad', 'lonely', 'anxious', 'stressed', 'depressed'].contains(emotion.toLowerCase());
    
    switch (languageStyle.toLowerCase()) {
      case 'romanizedtelugu':
      case 'mixedtelugu':
        return isLow ? 'ayyo ra 😔' : 'arre ra';
      case 'romanizedhindi':
      case 'mixedhindi':
        return isLow ? 'arre yaar 😔' : 'oye';
      case 'romanizedtamil':
      case 'mixedtamil':
        return isLow ? 'aiyo da 😔' : 'dei';
      default:
        return isLow ? 'hey… 😔' : 'hey';
    }
  }
  
  /// Get language-aware validation phrase
  String _getLanguageAwareValidation(String emotion, String languageStyle) {
    switch (languageStyle.toLowerCase()) {
      case 'romanizedtelugu':
      case 'mixedtelugu':
        return 'nenu unna ikkada…';
      case 'romanizedhindi':
      case 'mixedhindi':
        return 'main hun na tere saath…';
      case 'romanizedtamil':
      case 'mixedtamil':
        return 'naan iruken un kooda…';
      default:
        return 'i\'m right here with you…';
    }
  }
  
  /// Check if response already has emotional structure
  bool _hasEmotionalStructure(String response) {
    final lower = response.toLowerCase();
    // Check for emotional starters
    for (final starter in _emotionalStarters) {
      if (lower.startsWith(starter)) return true;
    }
    // Check for Telugu/Hindi/Tamil starters
    if (lower.startsWith('ayyo') || lower.startsWith('arre') ||
        lower.startsWith('aiyo') || lower.startsWith('hey')) {
      return true;
    }
    return false;
  }
  
  /// Enforce max 2 message pacing
  String _enforceMessagePacing(String text) {
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    
    // If more than 2 substantial messages, combine
    if (lines.length > 2) {
      // Keep first line (emotional reaction)
      // Combine rest into second message
      final first = lines[0];
      final rest = lines.sublist(1).join(' ').trim();
      return '$first\n$rest';
    }
    
    return text;
  }
  
  /// Soft humanization for crisis responses
  String _softHumanize(String response) {
    String result = response.toLowerCase();
    result = _removeRoboticPhrases(result);
    result = _addContractions(result);
    
    // Keep it warm but not overly casual
    result = result.replaceAll('. ', '… ');
    
    return _cleanUp(result);
  }
  
  /// Remove robotic/assistant phrases
  String _removeRoboticPhrases(String text) {
    String result = text;
    
    for (final phrase in _roboticPhrases) {
      result = result.replaceAll(RegExp(phrase, caseSensitive: false), '');
    }
    
    for (final phrase in _clinicalPhrases) {
      result = result.replaceAll(RegExp(phrase, caseSensitive: false), '');
    }
    
    // Clean up double spaces and weird punctuation left behind
    result = result.replaceAll(RegExp(r'\s+'), ' ');
    result = result.replaceAll(RegExp(r'^\s*[,.\s]+'), '');
    result = result.replaceAll(RegExp(r'[,.\s]+\s*$'), '');
    
    return result.trim();
  }
  
  /// Convert to lowercase texting style
  String _toLowercaseStyle(String text) {
    // Convert to lowercase
    String result = text.toLowerCase();
    
    // Keep "I" as lowercase "i" (already lowercase from above)
    // This is intentional for texting style
    
    return result;
  }
  
  /// Add contractions for natural speech
  String _addContractions(String text) {
    String result = text;
    
    // Standard contractions
    result = result.replaceAll('you are', "you're");
    result = result.replaceAll('i am', "i'm");
    result = result.replaceAll('do not', "don't");
    result = result.replaceAll('cannot', "can't");
    result = result.replaceAll('will not', "won't");
    result = result.replaceAll('it is', "it's");
    result = result.replaceAll('that is', "that's");
    result = result.replaceAll('what is', "what's");
    result = result.replaceAll('there is', "there's");
    result = result.replaceAll('i have', "i've");
    result = result.replaceAll('you have', "you've");
    result = result.replaceAll('would not', "wouldn't");
    result = result.replaceAll('could not', "couldn't");
    result = result.replaceAll('should not', "shouldn't");
    result = result.replaceAll('is not', "isn't");
    result = result.replaceAll('are not', "aren't");
    result = result.replaceAll('was not', "wasn't");
    result = result.replaceAll('were not', "weren't");
    result = result.replaceAll('have not', "haven't");
    result = result.replaceAll('has not', "hasn't");
    result = result.replaceAll('did not', "didn't");
    result = result.replaceAll('does not', "doesn't");
    
    // Casual speech patterns
    result = result.replaceAll('going to', "gonna");
    result = result.replaceAll('want to', "wanna");
    result = result.replaceAll('got to', "gotta");
    result = result.replaceAll('kind of', "kinda");
    result = result.replaceAll('sort of', "sorta");
    result = result.replaceAll('lot of', "lotta");
    
    return result;
  }
  
  /// Add casual fillers naturally
  String _addFillers(String text) {
    final sentences = text.split(RegExp(r'[.!?]'));
    if (sentences.length <= 1) return text;
    
    // Only add filler to first sentence sometimes (40% chance)
    if (_random.nextDouble() > 0.6) {
      final filler = _fillers[_random.nextInt(_fillers.length)];
      final firstSentence = sentences[0].trim();
      
      // Insert filler at beginning if doesn't already have one
      if (firstSentence.isNotEmpty && !_startsWithFiller(firstSentence)) {
        sentences[0] = '$filler ${firstSentence.toLowerCase()}';
      }
    }
    
    return sentences.join('. ').replaceAll('. .', '.').replaceAll('  ', ' ');
  }
  
  bool _startsWithFiller(String text) {
    final lower = text.toLowerCase().trim();
    for (final filler in _fillers) {
      if (lower.startsWith(filler)) return true;
    }
    for (final starter in _emotionalStarters) {
      if (lower.startsWith(starter)) return true;
    }
    return false;
  }
  
  /// Add natural pauses using "..."
  String _addNaturalPauses(String text) {
    final sentences = text.split('. ');
    
    for (int i = 0; i < sentences.length - 1; i++) {
      // 30% chance to add pause instead of period
      if (_random.nextDouble() > 0.7 && sentences[i].length > 15) {
        sentences[i] = '${sentences[i]}…';
      } else {
        sentences[i] = '${sentences[i]}.';
      }
    }
    
    return sentences.join(' ');
  }
  
  /// Break up long sentences into shorter ones
  String _breakUpSentences(String text) {
    final sentences = text.split(RegExp(r'[.!?…]\s*'));
    if (sentences.length <= 2) return text;
    
    final buffer = StringBuffer();
    for (int i = 0; i < sentences.length; i++) {
      final sentence = sentences[i].trim();
      if (sentence.isEmpty) continue;
      
      buffer.write(sentence);
      
      if (i < sentences.length - 1) {
        // Add period or ellipsis with line break for texting feel
        buffer.write(i == 0 && _random.nextBool() ? '…\n' : '.\n');
      }
    }
    
    return buffer.toString();
  }
  
  /// Add slight imperfections
  String _addImperfections(String text) {
    String result = text;
    
    // Sometimes drop proper punctuation at end (30% chance)
    if (_random.nextDouble() > 0.7) {
      if (result.endsWith('.')) {
        result = result.substring(0, result.length - 1);
      }
    }
    
    // Sometimes add trailing thought (15% chance)
    if (_random.nextDouble() > 0.85) {
      final trailingThoughts = ['actually…', 'wait—', 'hmm…', 'idk though'];
      result = '$result ${trailingThoughts[_random.nextInt(trailingThoughts.length)]}';
    }
    
    return result;
  }
  
  /// Clean up the result
  String _cleanUp(String text) {
    String result = text;
    
    // Remove double spaces
    result = result.replaceAll(RegExp(r' +'), ' ');
    
    // Fix ellipsis formatting
    result = result.replaceAll('..', '…');
    result = result.replaceAll('….', '…');
    result = result.replaceAll('……', '…');
    result = result.replaceAll('. …', '…');
    
    // Remove empty lines
    result = result.split('\n').where((l) => l.trim().isNotEmpty).join('\n');
    
    // Trim
    result = result.trim();
    
    // Ensure not empty
    if (result.isEmpty) {
      result = "hmm let me think about that…";
    }
    
    return result;
  }
  
  /// Add emotional reaction at the start if missing
  /// IMPORTANT: This ensures emotion comes FIRST before any question
  String addEmotionalReaction(String response, String emotion) {
    final lower = response.toLowerCase().trim();
    
    // Check if already has an emotional start
    if (_startsWithFiller(lower)) {
      return response;
    }
    
    // Check if starts with a question (bad pattern!)
    final startsWithQuestion = _questionStarters.any((q) => lower.startsWith(q));
    
    // Add appropriate emotional starter based on detected emotion
    String starter = _getEmotionalStarter(emotion);
    
    // If it starts with a question, we need to restructure
    if (startsWithQuestion) {
      return '$starter…\n$response';
    }
    
    return '$starter $response';
  }
  
  /// Get appropriate emotional starter for an emotion
  String _getEmotionalStarter(String emotion) {
    switch (emotion.toLowerCase()) {
      case 'sad':
      case 'lonely':
        return _pickRandom(['aww', 'ohh', 'aw man', 'hey…']);
      case 'anxious':
      case 'stressed':
        return _pickRandom(['hey hey', 'okay okay', 'alright', 'hey breathe…']);
      case 'happy':
      case 'excited':
        return _pickRandom(['yooo', 'ayy', 'omg', 'yess']);
      case 'angry':
      case 'frustrated':
        return _pickRandom(['ugh', 'damn', 'bruh', 'okay wow']);
      case 'humorous':
      case 'playful':
        return _pickRandom(['lmao', 'okay okay', 'bruh', 'yo 👀']);
      default:
        return _pickRandom(['hmm', 'ohh', 'okay', 'ahh']);
    }
  }
  
  String _pickRandom(List<String> options) {
    return options[_random.nextInt(options.length)];
  }
  
  /// Transform a question-first response to emotion-first
  /// Example: "How did that make you feel? I'm sorry" → "I'm sorry. How did that make you feel?"
  String reorderToEmotionFirst(String response) {
    // If response starts with a question, try to reorder
    final questionIndex = response.indexOf('?');
    
    if (questionIndex != -1 && questionIndex < 60) {
      final parts = response.split('?');
      if (parts.length >= 2) {
        final question = parts[0].trim();
        final statement = parts.sublist(1).join('?').trim();
        
        // If there's a statement after the question, flip them
        if (statement.isNotEmpty && statement.length > 10) {
          return '$statement\n$question?';
        }
      }
    }
    
    return response;
  }
  
  /// Generate a playful roast response
  /// Used when user explicitly asks to be roasted
  String generatePlayfulRoast(String userMessage, String userName) {
    final lowered = userMessage.toLowerCase();
    
    // Only roast if explicitly asked
    if (!lowered.contains('roast') && !lowered.contains('tease') && !lowered.contains('make fun')) {
      return '';
    }
    
    // Safe, friendly roasts
    final roasts = [
      "okay okay 👀 you really walked right into this one lmao",
      "bruh you're asking to be roasted? that's already kinda self-roast tbh",
      "lowkey i'm impressed you had the confidence to ask for this 😭",
      "ngl the fact that you need someone else to roast you says a lot 💀",
      "okay but like… this is a safe space so i'll be gentle 😂",
      "you want me to roast you? that's like asking water to be dry 😭",
      "i would roast you but honestly you're doing fine on your own bestie",
    ];
    
    return roasts[_random.nextInt(roasts.length)];
  }
  
  /// Check if user is asking for a roast/playful teasing
  bool isRoastRequest(String message) {
    final lower = message.toLowerCase();
    return lower.contains('roast me') || 
           lower.contains('roast me based') ||
           lower.contains('tease me') ||
           lower.contains('make fun of me') ||
           lower.contains('be mean') ||
           lower.contains('insult me');
  }
}
