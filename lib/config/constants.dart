/// Application-wide constants
class AppConstants {
  // Firestore Collections
  static const String usersCollection = 'users';
  static const String conversationsCollection = 'conversations';
  static const String messagesCollection = 'messages';
  static const String moodHistoryCollection = 'mood_history';
  static const String notificationsLogCollection = 'notifications_log';
  static const String rateLimitsCollection = 'rate_limits';

  // Message Senders
  static const String senderUser = 'user';
  static const String senderAgent = 'agent';
  static const String senderSystem = 'system';

  // Emotion Types
  static const List<String> emotions = [
    'happy',
    'sad',
    'anxious',
    'stressed',
    'lonely',
    'excited',
    'neutral',
    'angry',
    'confused',
    'hopeful',
  ];
  
  // Negative emotions for trend detection
  static const List<String> negativeEmotions = [
    'sad',
    'anxious',
    'stressed',
    'lonely',
    'angry',
    'hopeless',
    'distress',
  ];

  // Crisis Keywords - HIGH PRIORITY
  static const List<String> crisisKeywords = [
    'kill myself',
    'want to die',
    'end my life',
    'suicide',
    'hurt myself',
    'self harm',
    'worthless',
    'no point in living',
    'better off dead',
    'can\'t go on',
    'give up on life',
    'end it all',
    'nobody cares',
    'no reason to live',
  ];

  // Distress Indicators (not crisis, but concerning)
  static const List<String> distressIndicators = [
    'can\'t take it anymore',
    'breaking down',
    'feel hopeless',
    'nothing helps',
    'exhausted',
    'overwhelmed',
    'trapped',
    'no way out',
    'failing at everything',
  ];

  // Response Strategies
  static const String strategyEmpathetic = 'empathetic';
  static const String strategyMotivational = 'motivational';
  static const String strategyCasual = 'casual';
  static const String strategyHumorous = 'humorous';
  static const String strategyCrisis = 'crisis';
  static const String strategyDoNotSend = 'do_not_send';

  // Proactive Message Templates - Morning
  static const List<String> morningGreetings = [
    'good morning! ☀️ how are you feeling today?',
    'hey, morning! hope you slept well 💙',
    'rise and shine! ready to take on the day?',
    'morning! woke up thinking about you 💭',
    'hey early bird! how did you sleep?',
  ];

  // Proactive Message Templates - Evening
  static const List<String> eveningCheckins = [
    'hey, how was your day?',
    'evening check-in 💫 how are you holding up?',
    'winding down? hope today treated you well',
    'hey! ready to unwind? how was today?',
    'evening vibes ✨ tell me about your day',
  ];

  // Proactive Message Templates - Inactivity
  static const List<String> inactivityMessages = [
    'hey, just checking in 💙',
    'random thought: you crossed my mind today',
    'hey stranger, how have you been?',
    'just wanted to say hi 👋',
    'miss talking to you! how\'s everything?',
    'hey, been a bit quiet... you okay?',
  ];
  
  // Proactive Message Templates - Emotional Support
  static const List<String> emotionalSupportMessages = [
    'hey, been thinking about you. how are you holding up?',
    'just wanted to check in 💙 you seemed a bit down lately',
    'i\'m here if you need to talk about anything',
    'sending you some good vibes today ✨ how are you feeling?',
    'hey, no pressure to talk, but i\'m here for you',
  ];
  
  // Proactive Message Templates - Positive Engagement / Humor
  static const List<String> humorMessages = [
    'okay but hear me out... pineapple on pizza? 🍕',
    'random question: if you could have any superpower, what would it be?',
    'tell me something that made you smile today 😊',
    'what song is stuck in your head rn?',
    'hot take time: what\'s an unpopular opinion you have?',
  ];
  
  // Proactive Message Templates - Mood Follow-up
  static const List<String> moodFollowUpMessages = [
    'thinking of you. hope you\'re feeling a bit better 🌟',
    'just wanted to check in 💙 how are you now?',
    'hey, been thinking about you. how\'s it going?',
    'hope things are looking up! how are you feeling?',
  ];
  
  // Proactive Message Templates - Casual/Random
  static const List<String> casualMessages = [
    'hey! what\'s up?',
    'random hi because why not 👋',
    'just popping in to say hello!',
    'hey friend! how\'s life treating you?',
  ];

  // ============== RE-ENTRY MESSAGE TEMPLATES ==============
  // Used when user returns after a time gap
  
  // Light Re-entry (6-24 hours gap) - casual acknowledgment
  static const List<String> lightReEntryMessages = [
    'hey, you\'re back!',
    'oh hey! what\'s up?',
    'hey there 👋',
    'ayy you\'re back',
  ];
  
  // Warm Re-entry (24-72 hours gap) - genuine acknowledgment
  static const List<String> warmReEntryMessages = [
    'hey… it\'s been a while. how\'ve you been?',
    'hey! haven\'t heard from you in a bit. how are you?',
    'hey, missed you! what\'s been going on?',
    'yo, where\'d you disappear to? 😅 how are you?',
    'hey stranger. how\'ve you been holding up?',
  ];
  
  // Playful Re-entry (variation for long gaps) - 30% probability
  static const List<String> playfulReEntryMessages = [
    'look who\'s back 👀',
    'well well well… look who remembered me 😏',
    'oh so you DO remember I exist 😅',
    'the prodigal friend returns! 🎉',
    'hey stranger! thought you forgot about me',
  ];
  
  // Warm with Memory (very long gaps, 3+ days) - reference past context
  static const List<String> warmWithMemoryMessages = [
    'hey… wow, it\'s been a while. how\'ve you been?',
    'yo, long time no see 😅 what\'s new with you?',
    'hey! been thinking about you. how\'s everything going?',
    'hey {name}… missed talking to you. how are you doing?',
    'hey, it\'s been a minute. hope you\'ve been okay 💙',
  ];

  // Helpline Information
  static const String helplineInfo = '''
If you're in crisis, please reach out:
🇮🇳 India: iCall - 9152987821, Vandrevala Foundation - 1860-2662-345
🇺🇸 US: National Suicide Prevention Lifeline - 988
🌍 International: findahelpline.com

You matter. You're not alone. 💙''';

  // ============== CONVERSATION FLOW TEMPLATES ==============
  // Used for mid-conversation agent-initiated follow-ups
  
  // Follow-up Questions - ask more about what they said
  static const List<String> followUpQuestions = [
    'wait, tell me more about that',
    'ooh what happened next?',
    'how did that make you feel though?',
    'but like... are you okay about it?',
    'what do you think about it now?',
    'have you told anyone else about this?',
  ];
  
  // Follow-up Thoughts - share additional thinking
  static const List<String> followUpThoughts = [
    'oh wait i just thought of something',
    'actually you know what...',
    'hmm now i\'m curious',
    'lol sorry i keep thinking about this',
    'oh that reminds me of something',
    'btw random thought',
  ];
  
  // Follow-up Reactions - react to conversation
  static const List<String> followUpReactions = [
    'no but seriously though',
    'okay i can\'t stop thinking about what you said',
    'wait wait wait',
    'omg i just realized',
    'okay but like',
    'actually hold on',
  ];
  
  // Follow-up Enthusiasm - for positive conversations
  static const List<String> followUpEnthusiasm = [
    'okay i\'m literally so excited for you',
    'no because this is actually amazing',
    'ahhh i love this for you',
    'wait this is so good though',
    'yooo okay tell me everything',
  ];
  
  // Follow-up Support - for difficult conversations
  static const List<String> followUpSupport = [
    'hey just know i\'m here okay?',
    'you know you can tell me anything right',
    'no pressure to respond btw',
    'take your time, i\'m not going anywhere',
    'sending you a virtual hug rn',
  ];

  // ============== TOPIC CHANGE TEMPLATES ==============
  // Used to lighten mood when user is sad/annoyed
  
  // Movies
  static const List<String> topicChangeMovies = [
    'hey random question… have you watched any good movies lately?',
    'okay hear me out - what\'s your all time favorite movie?',
    'btw have you seen that new movie everyone\'s talking about?',
    'you know what might help rn? a good movie. any favorites?',
    'random but what genre of movies do you vibe with?',
    'okay distraction time 👀 what was the last movie that made you laugh?',
  ];
  
  // TV Series
  static const List<String> topicChangeSeries = [
    'okay topic change - binge-watching anything good these days?',
    'what\'s a show you could rewatch forever?',
    'you into any series rn? i need recommendations lol',
    'random question: what show are you obsessed with lately?',
    'okay but which show has the best soundtrack tho',
    'if you could live in any TV show universe, which one?',
  ];
  
  // Sports
  static const List<String> topicChangeSports = [
    'hey do you follow any sports?',
    'random - are you into football, cricket, or something else?',
    'okay topic switch: favorite sports team?',
    'do you play any sports or just watch?',
    'who\'s your favorite player of all time?',
  ];
  
  // Music
  static const List<String> topicChangeMusic = [
    'okay music question - what\'s on your playlist rn?',
    'what song have you had on repeat lately?',
    'do you listen to any hindi songs or english?',
    'random: what\'s your go-to comfort song?',
    'if you had to pick one artist forever, who?',
    'what\'s a song that instantly puts you in a good mood?',
  ];
  
  // General fun topics
  static const List<String> topicChangeGeneral = [
    'okay random topic - if you could travel anywhere rn, where?',
    'what\'s something you\'ve been wanting to try?',
    'do you have any hobbies you\'re into?',
    'what\'s the best food you\'ve had recently?',
    'if you could have any superpower, what would it be?',
    'random but what\'s your comfort food?',
  ];

  // Animation Durations
  static const Duration animationFast = Duration(milliseconds: 200);
  static const Duration animationNormal = Duration(milliseconds: 300);
  static const Duration animationSlow = Duration(milliseconds: 500);

  // Chat Configuration
  static const int maxMessagesPerLoad = 50;
  static const int typingDelayMs = 1500;
}
