import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'dart:ui';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import '../providers/auth_provider.dart';
import '../providers/mood_provider.dart';
import '../providers/chat_provider.dart';
import '../services/firestore_service.dart';
import '../services/gemini_service.dart';
import '../models/message_model.dart';
import '../widgets/terms_dialog.dart';
import 'chat_screen.dart';
import 'insights_screen.dart';
import 'profile_screen.dart';

/// Home Screen - Mindwell Style Dashboard
/// Features: Glassmorphism, Mood Check-in, Weekly Flow Chart, For You Cards
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  int _currentNavIndex = 0;
  double _moodValue = 0.5; // 0 = Heavy, 0.5 = Calm, 1 = Energetic
  
  late AnimationController _blobController;
  
  // Dynamic content for "For You" section
  String _reflectionContent = 'Take a moment to reflect on your day...';
  String _dailyTaskContent = 'Check in with yourself and notice how you feel.';
  bool _isLoadingForYou = true;
  List<MessageModel> _todaysMessages = [];
  
  // Terms acceptance
  bool _termsAccepted = true; // Assume true until checked

  @override
  void initState() {
    super.initState();
    _blobController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();
    
    // Check authentication and initialize mood after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAuthenticationAndTerms();
    });
  }
  
  void _initializeMood() {
    final moodProvider = context.read<MoodProvider>();
    final auth = context.read<AuthProvider>();
    
    // Sync local state with provider
    _moodValue = moodProvider.currentMoodValue;
    
    // Initialize mood tracking if user is authenticated
    if (auth.user != null) {
      moodProvider.initialize(auth.user!.uid);
    }
  }
  
  void _checkAuthenticationAndTerms() async {
    final auth = context.read<AuthProvider>();
    print('HomeScreen: Checking auth, user = ${auth.user?.uid}');
    
    if (auth.user == null) {
      print('HomeScreen: User not authenticated, redirecting to auth screen');
      Navigator.of(context).pushReplacementNamed('/auth');
      return;
    }
    
    // Check if terms have been accepted
    final hasAccepted = await TermsService.hasAcceptedTerms();
    
    if (!hasAccepted && mounted) {
      setState(() {
        _termsAccepted = false;
      });
      // Show terms dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => TermsDialog(
          onAccepted: () {
            setState(() {
              _termsAccepted = true;
            });
            _initializeMood();
            _loadDynamicContent();
          },
        ),
      );
    } else {
      setState(() {
        _termsAccepted = true;
      });
      _initializeMood();
      _loadDynamicContent();
    }
  }
  
  /// Load dynamic content for "For You" section based on user's chat history
  Future<void> _loadDynamicContent() async {
    final auth = context.read<AuthProvider>();
    print('HomeScreen: _loadDynamicContent called');
    print('HomeScreen: auth.user = ${auth.user?.uid}');
    
    if (auth.user == null) {
      print('HomeScreen: No user logged in, skipping dynamic content');
      if (mounted) {
        setState(() {
          _isLoadingForYou = false;
        });
      }
      return;
    }
    
    try {
      final firestoreService = FirestoreService();
      print('HomeScreen: Getting context for AI...');
      final contextData = await firestoreService.getContextForAI(auth.user!.uid);
      final moodProvider = context.read<MoodProvider>();
      
      // Get today's messages for reflection
      print('HomeScreen: Getting conversation...');
      final conversation = await firestoreService.getOrCreateConversation(auth.user!.uid);
      print('HomeScreen: Conversation ID: ${conversation.conversationId}');
      
      print('HomeScreen: Getting today\'s messages...');
      final todaysMessages = await firestoreService.getTodaysMessages(conversation.conversationId);
      print('HomeScreen: Retrieved ${todaysMessages.length} messages for today');
      
      // Debug: Show sender breakdown
      final userMsgCount = todaysMessages.where((m) => m.sender == 'user').length;
      final aiMsgCount = todaysMessages.where((m) => m.sender == 'ai' || m.sender == 'assistant').length;
      print('HomeScreen: User messages: $userMsgCount, AI messages: $aiMsgCount');
      
      final emotionalPatterns = contextData['emotionalPatterns'] as Map<String, dynamic>? ?? {};
      
      // Generate dynamic reflection based on today's conversations
      print('HomeScreen: Generating reflection...');
      String reflectionContent = _generateReflection(todaysMessages);
      print('HomeScreen: Reflection generated: ${reflectionContent.substring(0, math.min(50, reflectionContent.length))}...');
      
      // Generate dynamic daily task based on mood and patterns
      String dailyTaskContent = _generateDailyTask(
        moodProvider.currentMoodValue,
        emotionalPatterns,
      );
      
      if (mounted) {
        setState(() {
          _todaysMessages = todaysMessages;
          _reflectionContent = reflectionContent;
          _dailyTaskContent = dailyTaskContent;
          _isLoadingForYou = false;
        });
        print('HomeScreen: State updated with ${_todaysMessages.length} messages');
      }
    } catch (e, stackTrace) {
      print('HomeScreen: Error loading dynamic content: $e');
      print('HomeScreen: Stack trace: $stackTrace');
      if (mounted) {
        setState(() {
          _isLoadingForYou = false;
        });
      }
    }
  }
  
  /// Generate a personalized reflection based on today's messages
  String _generateReflection(List<MessageModel> messages) {
    if (messages.isEmpty) {
      return '"You haven\'t chatted today yet. Start a conversation to get your daily reflection!"';
    }
    
    // Get only user messages for analysis
    final userMessages = messages.where((m) => m.sender == 'user').toList();
    
    if (userMessages.isEmpty) {
      return '"Start sharing your thoughts to get personalized reflections about your day."';
    }
    
    // Analyze emotions from messages
    final emotions = <String>[];
    for (final msg in messages) {
      if (msg.emotion?.primaryEmotion != null) {
        emotions.add(msg.emotion!.primaryEmotion.toLowerCase());
      }
    }
    
    // Count emotion frequencies
    final emotionCounts = <String, int>{};
    for (final e in emotions) {
      emotionCounts[e] = (emotionCounts[e] ?? 0) + 1;
    }
    
    // Find dominant emotion
    String dominantEmotion = 'neutral';
    if (emotionCounts.isNotEmpty) {
      dominantEmotion = emotionCounts.entries
          .reduce((a, b) => a.value > b.value ? a : b)
          .key;
    }
    
    // Extract key topics from user messages
    final allUserText = userMessages.map((m) => m.text).join(' ').toLowerCase();
    
    // Detect common themes
    final themes = <String>[];
    if (_containsAnyWord(allUserText, ['work', 'job', 'office', 'boss', 'meeting', 'project'])) {
      themes.add('work');
    }
    if (_containsAnyWord(allUserText, ['family', 'mom', 'dad', 'parents', 'siblings', 'brother', 'sister'])) {
      themes.add('family');
    }
    if (_containsAnyWord(allUserText, ['friend', 'friends', 'hangout', 'social'])) {
      themes.add('social');
    }
    if (_containsAnyWord(allUserText, ['tired', 'exhausted', 'sleep', 'rest', 'energy'])) {
      themes.add('energy');
    }
    if (_containsAnyWord(allUserText, ['study', 'exam', 'college', 'school', 'class', 'assignment'])) {
      themes.add('studies');
    }
    if (_containsAnyWord(allUserText, ['love', 'relationship', 'partner', 'dating'])) {
      themes.add('relationships');
    }
    if (_containsAnyWord(allUserText, ['health', 'sick', 'doctor', 'medicine', 'exercise'])) {
      themes.add('health');
    }
    
    // Build personalized reflection
    final messageCount = userMessages.length;
    final timeOfDay = _getTimeOfDayDescription();
    
    // Generate a more personalized reflection based on detected patterns
    String reflection = '';
    
    if (themes.isNotEmpty) {
      final themeStr = themes.length == 1 
          ? themes.first 
          : '${themes.take(themes.length - 1).join(', ')} and ${themes.last}';
      
      if (dominantEmotion == 'happy' || dominantEmotion == 'excited') {
        reflection = '"Today you\'ve been feeling positive while discussing $themeStr. Your energy is uplifting! 🌟"';
      } else if (dominantEmotion == 'sad' || dominantEmotion == 'lonely') {
        reflection = '"You\'ve opened up about $themeStr today. Remember, it\'s okay to feel this way, and sharing helps. 💙"';
      } else if (dominantEmotion == 'anxious' || dominantEmotion == 'stressed') {
        reflection = '"$themeStr seems to be on your mind today. Take a breath - you\'re handling things well. 🌿"';
      } else if (dominantEmotion == 'angry' || dominantEmotion == 'frustrated') {
        reflection = '"You\'ve expressed some frustration about $themeStr. Your feelings are valid. 💪"';
      } else {
        reflection = '"Today you\'ve been reflecting on $themeStr. You shared $messageCount thoughts with me this $timeOfDay."';
      }
    } else {
      // No specific themes detected
      if (dominantEmotion == 'happy' || dominantEmotion == 'excited') {
        reflection = '"You\'ve been in good spirits today! Keep that positive energy flowing. ✨"';
      } else if (dominantEmotion == 'sad' || dominantEmotion == 'lonely') {
        reflection = '"Today had some tough moments. Thank you for sharing with me - you\'re not alone. 💙"';
      } else if (dominantEmotion == 'anxious' || dominantEmotion == 'stressed') {
        reflection = '"I sense some worry in your messages today. Remember to take things one step at a time. 🌱"';
      } else {
        reflection = '"You shared $messageCount messages with me today. Each conversation helps build our connection. 💫"';
      }
    }
    
    return reflection;
  }
  
  bool _containsAnyWord(String text, List<String> words) {
    for (final word in words) {
      if (text.contains(word)) return true;
    }
    return false;
  }
  
  String _getTimeOfDayDescription() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'morning';
    if (hour < 17) return 'afternoon';
    return 'evening';
  }
  
  /// Generate a personalized daily task based on mood and patterns
  String _generateDailyTask(double moodValue, Map<String, dynamic> patterns) {
    // Get mood category
    final moodCategory = moodValue < 0.33 
        ? 'low' 
        : moodValue < 0.66 
            ? 'calm' 
            : 'high';
    
    // Check for concerning patterns
    final concerningPatterns = patterns['concerningPatterns'] as List<dynamic>? ?? [];
    
    // Generate task based on mood and patterns
    if (concerningPatterns.contains('frequent_anxiety')) {
      return 'Try a 5-minute breathing exercise to help calm your nervous system. 🌬️';
    }
    
    if (concerningPatterns.contains('prolonged_sadness')) {
      return 'Take a short walk outside today, even for 10 minutes. Nature can help. 🌿';
    }
    
    final tasks = {
      'low': [
        'Practice box breathing: 4 seconds in, 4 hold, 4 out. Repeat 3 times. 🌬️',
        'Write down 3 things you\'re grateful for, no matter how small. ✨',
        'Reach out to one person who makes you feel supported today. 💙',
        'Take a 5-minute break to stretch and move your body. 🧘',
      ],
      'calm': [
        'Box breathing exercise for 2 minutes to maintain your balance. 🌬️',
        'Spend 10 minutes doing something that brings you joy. 🌟',
        'Practice mindful observation: notice 5 things around you right now. 👀',
        'Write a short journal entry about your current state of mind. 📝',
      ],
      'high': [
        'Channel your energy into a productive task you\'ve been putting off. ⚡',
        'Practice grounding: feel your feet on the floor and take deep breaths. 🌍',
        'Share your positive energy by doing something kind for someone. 💫',
        'Use your motivation to start that new habit you\'ve been thinking about. 🚀',
      ],
    };
    
    final taskList = tasks[moodCategory] ?? tasks['calm']!;
    final random = math.Random();
    return taskList[random.nextInt(taskList.length)];
  }
  
  /// Show full reflection content in a modal
  void _showReflectionModal() {
    // Get user messages from today
    final userMessages = _todaysMessages.where((m) => m.sender == 'user').toList();
    final messageCount = userMessages.length;
    
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Color(0xFF1A1A2E),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              // Header with refresh button
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      color: Color(0xFF8B5CF6),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Your Daily Reflection',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          DateFormat('EEEE, MMMM d').format(DateTime.now()),
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.5),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Refresh button
                  GestureDetector(
                    onTap: () {
                      Navigator.of(ctx).pop(); // Close modal first
                      _loadDynamicContent(); // Refresh content
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.refresh,
                        color: Colors.white.withOpacity(0.7),
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              
              // Today's stats
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildStatItem(
                      icon: Icons.chat_bubble_outline,
                      value: messageCount.toString(),
                      label: 'Messages',
                    ),
                    Container(
                      width: 1,
                      height: 40,
                      color: Colors.white.withOpacity(0.1),
                    ),
                    _buildStatItem(
                      icon: Icons.mood,
                      value: _getDominantEmotion(),
                      label: 'Feeling',
                    ),
                    Container(
                      width: 1,
                      height: 40,
                      color: Colors.white.withOpacity(0.1),
                    ),
                    _buildStatItem(
                      icon: Icons.topic_outlined,
                      value: _getTopicsCount().toString(),
                      label: 'Topics',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              
              // Reflection content
              Text(
                'Today\'s Insight',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.7),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF8B5CF6).withOpacity(0.2),
                      const Color(0xFF6366F1).withOpacity(0.1),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF8B5CF6).withOpacity(0.3),
                  ),
                ),
                child: Text(
                  _reflectionContent,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    height: 1.6,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
              
              // Show conversation snippets if available
              if (userMessages.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(
                  'What You Shared Today',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.7),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 12),
                ...userMessages.take(5).map((msg) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat('HH:mm').format(msg.timestamp),
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.4),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            msg.text.length > 100 
                                ? '${msg.text.substring(0, 100)}...' 
                                : msg.text,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.8),
                              fontSize: 14,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )).toList(),
                if (userMessages.length > 5)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '+ ${userMessages.length - 5} more messages',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.5),
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
              
              const SizedBox(height: 24),
              // Close button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Close',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
  
  Widget _buildStatItem({
    required IconData icon,
    required String value,
    required String label,
  }) {
    return Column(
      children: [
        Icon(icon, color: const Color(0xFF8B5CF6), size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withOpacity(0.5),
            fontSize: 11,
          ),
        ),
      ],
    );
  }
  
  String _getDominantEmotion() {
    if (_todaysMessages.isEmpty) return '—';
    
    final emotions = <String>[];
    for (final msg in _todaysMessages) {
      if (msg.emotion?.primaryEmotion != null) {
        emotions.add(msg.emotion!.primaryEmotion.toLowerCase());
      }
    }
    
    if (emotions.isEmpty) return 'Calm';
    
    final emotionCounts = <String, int>{};
    for (final e in emotions) {
      emotionCounts[e] = (emotionCounts[e] ?? 0) + 1;
    }
    
    final dominant = emotionCounts.entries
        .reduce((a, b) => a.value > b.value ? a : b)
        .key;
    
    // Capitalize first letter
    return dominant[0].toUpperCase() + dominant.substring(1);
  }
  
  int _getTopicsCount() {
    if (_todaysMessages.isEmpty) return 0;
    
    final userMessages = _todaysMessages.where((m) => m.sender == 'user').toList();
    if (userMessages.isEmpty) return 0;
    
    final allUserText = userMessages.map((m) => m.text).join(' ').toLowerCase();
    
    int count = 0;
    if (_containsAnyWord(allUserText, ['work', 'job', 'office', 'boss', 'meeting', 'project'])) count++;
    if (_containsAnyWord(allUserText, ['family', 'mom', 'dad', 'parents', 'siblings'])) count++;
    if (_containsAnyWord(allUserText, ['friend', 'friends', 'hangout', 'social'])) count++;
    if (_containsAnyWord(allUserText, ['tired', 'exhausted', 'sleep', 'rest', 'energy'])) count++;
    if (_containsAnyWord(allUserText, ['study', 'exam', 'college', 'school', 'class'])) count++;
    if (_containsAnyWord(allUserText, ['love', 'relationship', 'partner', 'dating'])) count++;
    if (_containsAnyWord(allUserText, ['health', 'sick', 'doctor', 'medicine', 'exercise'])) count++;
    
    return count == 0 ? 1 : count; // At least 1 if they chatted
  }
  
  /// Extract duration in seconds from task text
  int _extractDurationFromTask(String task) {
    // Look for patterns like "2 minutes", "5-minute", "10 mins", etc.
    final RegExp durationPattern = RegExp(r'(\d+)\s*(?:minute|min|minutes|mins)', caseSensitive: false);
    final match = durationPattern.firstMatch(task);
    if (match != null) {
      final minutes = int.tryParse(match.group(1) ?? '2') ?? 2;
      return minutes * 60; // Convert to seconds
    }
    // Default to 2 minutes if no duration found
    return 2 * 60;
  }
  
  /// Show timer dialog for daily task
  void _showTimerDialog() {
    final taskDurationSeconds = _extractDurationFromTask(_dailyTaskContent);
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _TimerDialog(
        taskContent: _dailyTaskContent,
        durationSeconds: taskDurationSeconds,
      ),
    );
  }

  @override
  void dispose() {
    _blobController.dispose();
    super.dispose();
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _getMoodEmoji() {
    if (_moodValue < 0.33) return '😔';
    if (_moodValue < 0.66) return '😊';
    return '⚡';
  }
  
  /// Show info dialog about mood check-in
  void _showMoodInfoDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: const Row(
          children: [
            Icon(Icons.info_outline, color: Color(0xFF2B2BEE)),
            SizedBox(width: 12),
            Text(
              'Mood Check-In',
              style: TextStyle(color: Colors.white, fontSize: 18),
            ),
          ],
        ),
        content: Text(
          'Use this slider to log how you\'re feeling right now.\n\n'
          '😔 Heavy - Low energy, feeling drained\n'
          '😊 Calm - Balanced, peaceful\n'
          '⚡ Energetic - High energy, active\n\n'
          'Your mood is tracked over time and helps personalize your AI conversations and insights.',
          style: TextStyle(
            color: Colors.white.withOpacity(0.8),
            fontSize: 14,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Got it',
              style: TextStyle(color: Color(0xFF2B2BEE)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final userName = auth.user?.name?.split(' ').first ?? 'there';
    
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A12),
      body: Stack(
        children: [
          // Ambient Background Blobs
          _buildAmbientBackground(),
          
          // Main Content
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header
                        _buildHeader(userName)
                            .animate()
                            .fadeIn(duration: 500.ms)
                            .slideY(begin: -0.2),
                        
                        const SizedBox(height: 16),
                        
                        // Mood Check-In Card
                        _buildMoodCheckIn()
                            .animate()
                            .fadeIn(duration: 600.ms, delay: 100.ms)
                            .slideY(begin: 0.1),
                        
                        const SizedBox(height: 16),
                        
                        // Weekly Flow Chart
                        _buildWeeklyFlowChart()
                            .animate()
                            .fadeIn(duration: 600.ms, delay: 200.ms)
                            .slideY(begin: 0.1),
                        
                        const SizedBox(height: 24),
                        
                        // For You Section
                        _buildForYouSection()
                            .animate()
                            .fadeIn(duration: 600.ms, delay: 300.ms),
                        
                        const SizedBox(height: 100), // Space for nav
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          // Bottom Navigation
          Positioned(
            bottom: 24,
            left: 24,
            right: 24,
            child: _buildBottomNavigation(),
          ),
        ],
      ),
    );
  }

  /// Animated ambient background blobs
  Widget _buildAmbientBackground() {
    return AnimatedBuilder(
      animation: _blobController,
      builder: (context, child) {
        final t = _blobController.value;
        return Stack(
          children: [
            // Primary blob - top left
            Positioned(
              top: -MediaQuery.of(context).size.height * 0.1 + 
                   (20 * math.sin(t * 6.28)),
              left: -MediaQuery.of(context).size.width * 0.1,
              child: Container(
                width: MediaQuery.of(context).size.width * 0.8,
                height: MediaQuery.of(context).size.width * 0.8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF2B2BEE).withOpacity(0.4),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            // Purple blob - bottom right
            Positioned(
              bottom: -MediaQuery.of(context).size.height * 0.1,
              right: -MediaQuery.of(context).size.width * 0.1,
              child: Container(
                width: MediaQuery.of(context).size.width * 0.8,
                height: MediaQuery.of(context).size.width * 0.8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF581C87).withOpacity(0.3),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Header with date, greeting, and profile
  Widget _buildHeader(String userName) {
    final now = DateTime.now();
    final dateFormat = DateFormat('EEEE, MMM d');
    
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateFormat.format(now).toUpperCase(),
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.5),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 4),
                ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [Colors.white, Color(0xFF94A3B8)],
                  ).createShader(bounds),
                  child: Text(
                    '${_getGreeting()}, $userName',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // Profile Avatar
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF2B2BEE).withOpacity(0.5),
                  const Color(0xFF7C3AED).withOpacity(0.5),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2B2BEE).withOpacity(0.3),
                  blurRadius: 12,
                  spreadRadius: 2,
                ),
              ],
            ),
            padding: const EdgeInsets.all(3),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withOpacity(0.1),
                  width: 2,
                ),
                image: DecorationImage(
                  image: NetworkImage(
                    'https://ui-avatars.com/api/?name=${Uri.encodeComponent(userName)}&background=2B2BEE&color=fff',
                  ),
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Mood Check-In Glass Card
  Widget _buildMoodCheckIn() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.03),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withOpacity(0.08),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'How are you feeling?',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Check in with yourself right now.',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                              fontSize: 14,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => _showMoodInfoDialog(),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.05),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.help_outline,
                          color: Colors.white.withOpacity(0.5),
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: 32),
                
                // Mood Slider
                Stack(
                  alignment: Alignment.center,
                  children: [
                    // Track
                    Container(
                      height: 8,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: (_moodValue * 100).toInt(),
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF3B82F6),
                                    Color(0xFF2B2BEE),
                                    Color(0xFF8B5CF6),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 100 - (_moodValue * 100).toInt(),
                            child: const SizedBox(),
                          ),
                        ],
                      ),
                    ),
                    
                    // Slider
                    SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 8,
                        activeTrackColor: Colors.transparent,
                        inactiveTrackColor: Colors.transparent,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 24,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 32,
                        ),
                        thumbColor: Colors.transparent, // Hidden - emoji shows instead
                        overlayColor: Colors.white.withOpacity(0.1),
                      ),
                      child: Slider(
                        value: _moodValue,
                        onChanged: (value) {
                          setState(() {
                            _moodValue = value;
                          });
                        },
                        onChangeEnd: (value) {
                          // Save mood to provider when user finishes sliding
                          final auth = context.read<AuthProvider>();
                          final moodProvider = context.read<MoodProvider>();
                          moodProvider.setCurrentMood(
                            value,
                            uid: auth.user?.uid,
                          );
                        },
                      ),
                    ),
                    
                    // Emoji on thumb
                    Positioned(
                      left: 24 + (_moodValue * (MediaQuery.of(context).size.width - 112)) - 24,
                      child: IgnorePointer(
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.white.withOpacity(0.3),
                                blurRadius: 20,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              _getMoodEmoji(),
                              style: const TextStyle(fontSize: 24),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: 16),
                
                // Labels
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'HEAVY',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.4),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      'CALM',
                      style: TextStyle(
                        color: _moodValue > 0.33 && _moodValue < 0.66 
                            ? Colors.white 
                            : Colors.white.withOpacity(0.4),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      'ENERGETIC',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.4),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Weekly Flow Chart Glass Card
  Widget _buildWeeklyFlowChart() {
    return Consumer<MoodProvider>(
      builder: (context, moodProvider, child) {
        final weeklyData = moodProvider.getWeeklyMoodData();
        final patternDescription = moodProvider.getWeeklyPatternDescription();
        final patternColor = moodProvider.getPatternColor();
        final todayIndex = moodProvider.todayIndex;
        
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.03),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.08),
                  ),
                ),
                child: Column(
                  children: [
                    // Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Your Weekly Flow',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: patternColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  patternDescription,
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.5),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.insights,
                            color: Colors.white.withOpacity(0.5),
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    
                    const SizedBox(height: 24),
                    
                    // Chart
                    SizedBox(
                      height: 120,
                      child: CustomPaint(
                        size: const Size(double.infinity, 120),
                        painter: _WeeklyChartPainter(
                          data: weeklyData,
                          todayIndex: todayIndex,
                        ),
                      ),
                    ),
                    
                    const SizedBox(height: 12),
                    
                    // Day Labels
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: ['M', 'T', 'W', 'T', 'F', 'S', 'S'].asMap().entries.map((entry) {
                        final isToday = entry.key == todayIndex;
                        return Text(
                          entry.value,
                          style: TextStyle(
                            color: isToday ? Colors.white : Colors.white.withOpacity(0.4),
                            fontSize: 12,
                            fontWeight: isToday ? FontWeight.bold : FontWeight.w500,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// For You Horizontal Scroll Section
  Widget _buildForYouSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'For You',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'See all',
                style: TextStyle(
                  color: const Color(0xFF2B2BEE),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        
        const SizedBox(height: 12),
        
        // Horizontal Cards
        SizedBox(
          height: 160,
          child: _isLoadingForYou
              ? Center(
                  child: CircularProgressIndicator(
                    color: const Color(0xFF2B2BEE),
                    strokeWidth: 2,
                  ),
                )
              : ListView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  children: [
                    _buildForYouCard(
                      icon: Icons.auto_awesome,
                      label: 'REFLECTION',
                      accentColor: const Color(0xFF8B5CF6),
                      content: _reflectionContent,
                      actionText: 'View Journal',
                      onTap: _showReflectionModal,
                    ),
                    const SizedBox(width: 16),
                    _buildForYouCard(
                      icon: Icons.spa,
                      label: 'DAILY TASK',
                      accentColor: const Color(0xFF14B8A6),
                      content: _dailyTaskContent,
                      actionText: 'Start Now',
                      hasButton: true,
                      onTap: _showTimerDialog,
                    ),
                    const SizedBox(width: 16),
                  ],
                ),
        ),
      ],
    );
  }

  /// Individual For You Card
  Widget _buildForYouCard({
    required IconData icon,
    required String label,
    required Color accentColor,
    required String content,
    required String actionText,
    bool hasButton = false,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Stack(
            children: [
              Container(
                width: 260,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.03),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.08),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, color: accentColor, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          label,
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: Text(
                        content,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.9),
                          fontSize: 14,
                          height: 1.4,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (hasButton)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: accentColor.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          actionText,
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      Row(
                        children: [
                          Text(
                            actionText,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward,
                            color: Colors.white.withOpacity(0.6),
                            size: 14,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              // Left accent border
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20),
                      bottomLeft: Radius.circular(20),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }



  /// Glassmorphism Bottom Navigation
  Widget _buildBottomNavigation() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: const Color(0xFF0A0A12).withOpacity(0.85),
            borderRadius: BorderRadius.circular(20),
            border: Border(
              top: BorderSide(color: Colors.white.withOpacity(0.08)),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, -5),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(0, Icons.home_rounded, 'Home'),
              _buildNavItem(1, Icons.bubble_chart, 'Insights'),
              _buildNavItem(2, Icons.chat_bubble_rounded, 'Chat'),
              _buildNavItem(3, Icons.person_rounded, 'Profile'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final isSelected = _currentNavIndex == index;
    return GestureDetector(
      onTap: () {
        if (index == _currentNavIndex) return;
        
        setState(() {
          _currentNavIndex = index;
        });
        
        // Navigate to different screens
        switch (index) {
          case 0:
            // Already on home
            break;
          case 1:
            // Navigate to Insights
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const InsightsScreen(),
              ),
            );
            break;
          case 2:
            // Navigate to Chat
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const _ChatScreenWrapper(),
              ),
            );
            break;
          case 3:
            // Navigate to Profile
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const ProfileScreen(),
              ),
            );
            break;
        }
      },
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 70,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected 
                  ? const Color(0xFF2B2BEE) 
                  : Colors.white.withOpacity(0.4),
              size: 26,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: isSelected 
                    ? const Color(0xFF2B2BEE) 
                    : Colors.white.withOpacity(0.4),
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Custom painter for weekly mood chart
class _WeeklyChartPainter extends CustomPainter {
  final List<double> data;
  final int todayIndex;
  
  _WeeklyChartPainter({
    required this.data,
    required this.todayIndex,
  });
  
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF2B2BEE)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF2B2BEE).withOpacity(0.4),
          const Color(0xFF2B2BEE).withOpacity(0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    // Use provided data points (normalized 0-1)
    final points = data.length == 7 ? data : [0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5];
    
    final path = Path();
    final fillPath = Path();
    
    final stepX = size.width / (points.length - 1);
    
    // Start fill path
    fillPath.moveTo(0, size.height);
    
    for (int i = 0; i < points.length; i++) {
      final x = i * stepX;
      final y = size.height * (1 - points[i]);
      
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.lineTo(x, y);
      } else {
        // Smooth curve using cubic bezier
        final prevX = (i - 1) * stepX;
        final prevY = size.height * (1 - points[i - 1]);
        final ctrlX1 = prevX + stepX / 3;
        final ctrlX2 = x - stepX / 3;
        
        path.cubicTo(ctrlX1, prevY, ctrlX2, y, x, y);
        fillPath.cubicTo(ctrlX1, prevY, ctrlX2, y, x, y);
      }
    }
    
    // Complete fill path
    fillPath.lineTo(size.width, size.height);
    fillPath.close();
    
    // Draw fill
    canvas.drawPath(fillPath, fillPaint);
    
    // Draw line
    canvas.drawPath(path, paint);
    
    // Draw current day point indicator
    final currentX = todayIndex * stepX;
    final currentY = size.height * (1 - points[todayIndex]);
    
    final dotPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    
    final glowPaint = Paint()
      ..color = Colors.white.withOpacity(0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    
    canvas.drawCircle(Offset(currentX, currentY), 8, glowPaint);
    canvas.drawCircle(Offset(currentX, currentY), 4, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _WeeklyChartPainter oldDelegate) {
    return oldDelegate.data != data || oldDelegate.todayIndex != todayIndex;
  }
}

/// Wrapper to reset nav index when returning from chat
class _ChatScreenWrapper extends StatelessWidget {
  const _ChatScreenWrapper();

  @override
  Widget build(BuildContext context) {
    return const ChatScreen();
  }
}

/// Timer Dialog for Daily Tasks
class _TimerDialog extends StatefulWidget {
  final String taskContent;
  final int durationSeconds;
  
  const _TimerDialog({
    required this.taskContent,
    required this.durationSeconds,
  });
  
  @override
  State<_TimerDialog> createState() => _TimerDialogState();
}

class _TimerDialogState extends State<_TimerDialog> with TickerProviderStateMixin {
  late int _remainingSeconds;
  late AnimationController _progressController;
  bool _isRunning = false;
  bool _isCompleted = false;
  
  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.durationSeconds;
    _progressController = AnimationController(
      vsync: this,
      duration: Duration(seconds: widget.durationSeconds),
    );
  }
  
  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }
  
  void _startTimer() {
    setState(() {
      _isRunning = true;
    });
    _progressController.forward();
    _countDown();
  }
  
  void _countDown() async {
    while (_remainingSeconds > 0 && _isRunning && mounted) {
      await Future.delayed(const Duration(seconds: 1));
      if (mounted && _isRunning) {
        setState(() {
          _remainingSeconds--;
        });
      }
    }
    if (mounted && _remainingSeconds == 0) {
      setState(() {
        _isCompleted = true;
        _isRunning = false;
      });
    }
  }
  
  void _pauseTimer() {
    setState(() {
      _isRunning = false;
    });
    _progressController.stop();
  }
  
  void _resetTimer() {
    setState(() {
      _remainingSeconds = widget.durationSeconds;
      _isRunning = false;
      _isCompleted = false;
    });
    _progressController.reset();
  }
  
  String _formatTime(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
  
  @override
  Widget build(BuildContext context) {
    final progress = 1 - (_remainingSeconds / widget.durationSeconds);
    
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A2E),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: Colors.white.withOpacity(0.1),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF14B8A6).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.spa,
                    color: Color(0xFF14B8A6),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Daily Task',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(
                    Icons.close,
                    color: Colors.white.withOpacity(0.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            
            // Task content
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                widget.taskContent,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.9),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 32),
            
            // Timer display
            if (_isCompleted)
              Column(
                children: [
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF14B8A6).withOpacity(0.2),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.check_circle,
                        color: Color(0xFF14B8A6),
                        size: 64,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Well done! 🎉',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You completed your daily task!',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 14,
                    ),
                  ),
                ],
              )
            else
              Column(
                children: [
                  // Circular progress indicator
                  SizedBox(
                    width: 160,
                    height: 160,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Background circle
                        SizedBox(
                          width: 160,
                          height: 160,
                          child: CircularProgressIndicator(
                            value: 1.0,
                            strokeWidth: 8,
                            backgroundColor: Colors.white.withOpacity(0.1),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white.withOpacity(0.1),
                            ),
                          ),
                        ),
                        // Progress circle
                        SizedBox(
                          width: 160,
                          height: 160,
                          child: CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 8,
                            backgroundColor: Colors.transparent,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFF14B8A6),
                            ),
                          ),
                        ),
                        // Time display
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formatTime(_remainingSeconds),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 36,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'monospace',
                              ),
                            ),
                            Text(
                              _isRunning ? 'remaining' : 'tap to start',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.5),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            
            const SizedBox(height: 32),
            
            // Control buttons
            if (!_isCompleted)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Reset button
                  IconButton(
                    onPressed: _resetTimer,
                    icon: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.refresh,
                        color: Colors.white.withOpacity(0.7),
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Play/Pause button
                  GestureDetector(
                    onTap: _isRunning ? _pauseTimer : _startTimer,
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: Color(0xFF14B8A6),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _isRunning ? Icons.pause : Icons.play_arrow,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Placeholder for symmetry
                  const SizedBox(width: 48),
                ],
              )
            else
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF14B8A6),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
