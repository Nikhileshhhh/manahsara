import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'dart:ui';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import '../providers/mood_provider.dart';
import '../providers/auth_provider.dart';
import '../models/mood_model.dart';

/// Insights Screen - Mindwell Style
/// Features: Mood trend chart, Summary stats, Weekly highlight, Recent logs
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> with TickerProviderStateMixin {
  late AnimationController _blobController;

  @override
  void initState() {
    super.initState();
    _blobController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat(reverse: true);
    
    // Ensure mood data is loaded
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoodData();
    });
  }
  
  void _loadMoodData() {
    final auth = context.read<AuthProvider>();
    final moodProvider = context.read<MoodProvider>();
    
    if (auth.user != null) {
      moodProvider.initialize(auth.user!.uid);
      print('InsightsScreen: Initialized mood data for user ${auth.user!.uid}');
    } else {
      print('InsightsScreen: No user logged in');
    }
  }

  @override
  void dispose() {
    _blobController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101022),
      body: Stack(
        children: [
          // Ambient Background
          _buildAmbientBackground(),
          
          // Main Content
          Consumer<MoodProvider>(
            builder: (context, moodProvider, child) {
              final weeklyData = moodProvider.getWeeklyMoodData();
              final todayIndex = moodProvider.todayIndex;
              final patternDescription = moodProvider.getWeeklyPatternDescription();
              
              // Calculate stats
              double avg = weeklyData.reduce((a, b) => a + b) / weeklyData.length;
              String avgString = (avg * 5).toStringAsFixed(1);
              
              String dominantVibe = moodProvider.currentMoodLabel;
              if (avg > 0.6) dominantVibe = 'Happy';
              else if (avg < 0.4) dominantVibe = 'Heavy';
              else dominantVibe = 'Calm';
              
              return Column(
                children: [
                  // Glass Nav Bar
                  _buildNavBar(),
                  
                  // Scrollable Content
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                      child: Column(
                        children: [
                          const SizedBox(height: 16),
                          
                          // Hero Chart Section
                          _buildHeroChart(weeklyData, todayIndex, patternDescription)
                              .animate()
                              .fadeIn(duration: 500.ms)
                              .slideY(begin: 0.1),
                          
                          const SizedBox(height: 16),
                          
                          // Summary Stats
                          _buildSummaryStats(dominantVibe, avgString, avg)
                              .animate()
                              .fadeIn(duration: 500.ms, delay: 100.ms)
                              .slideY(begin: 0.1),
                          
                          const SizedBox(height: 16),
                          
                          // Insight Card
                          _buildInsightCard(moodProvider, avg, dominantVibe)
                              .animate()
                              .fadeIn(duration: 500.ms, delay: 200.ms)
                              .slideY(begin: 0.1),
                          
                          const SizedBox(height: 24),
                          
                          // Recent Logs
                          _buildRecentLogs(moodProvider)
                              .animate()
                              .fadeIn(duration: 500.ms, delay: 300.ms),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// Ambient background blobs
  Widget _buildAmbientBackground() {
    return AnimatedBuilder(
      animation: _blobController,
      builder: (context, child) {
        return Stack(
          children: [
            Positioned(
              top: -MediaQuery.of(context).size.height * 0.2,
              left: -MediaQuery.of(context).size.width * 0.1,
              child: Container(
                width: 500,
                height: 500,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF2B2BEE).withOpacity(0.2),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -MediaQuery.of(context).size.height * 0.1,
              right: -MediaQuery.of(context).size.width * 0.1,
              child: Container(
                width: 400,
                height: 400,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF8B5CF6).withOpacity(0.1),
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

  /// Glassmorphism Navigation Bar
  Widget _buildNavBar() {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top + 8,
            left: 16,
            right: 16,
            bottom: 12,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFF101022).withOpacity(0.8),
            border: Border(
              bottom: BorderSide(
                color: Colors.white.withOpacity(0.05),
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Back Button
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(
                  Icons.arrow_back,
                  color: Colors.white.withOpacity(0.9),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              
              // Title
              const Text(
                'Weekly Insights',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.3,
                ),
              ),
              
              // Calendar Button
              IconButton(
                onPressed: () {},
                icon: Icon(
                  Icons.calendar_today_outlined,
                  color: Colors.white.withOpacity(0.9),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Hero Mood Trend Chart
  Widget _buildHeroChart(List<double> data, int todayIndex, String pattern) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withOpacity(0.08),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 30,
              ),
            ],
          ),
          child: Column(
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MOOD TRENDS',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.6),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          pattern,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Last 7 Days',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.5),
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF22C55E).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFF22C55E).withOpacity(0.2),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.trending_up,
                              color: Color(0xFF4ADE80),
                              size: 16,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Tracked',
                              style: TextStyle(
                                color: Color(0xFF4ADE80),
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              
              const SizedBox(height: 20),
              
              // Chart
              SizedBox(
                height: 160,
                child: CustomPaint(
                  size: const Size(double.infinity, 160),
                  painter: _MoodTrendChartPainter(data, todayIndex),
                ),
              ),
              
              const SizedBox(height: 16),
              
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
    );
  }

  /// Summary Stats Cards
  Widget _buildSummaryStats(String vibe, String avgScore, double avgValue) {
    return Row(
      children: [
        // Dominant Vibe
        Expanded(
          child: _buildStatCard(
            icon: Icons.sentiment_satisfied,
            iconColor: const Color(0xFFFACC15),
            label: 'Dominant Vibe',
            value: vibe,
            progress: 0.7,
            progressColor: const Color(0xFFFACC15),
          ),
        ),
        const SizedBox(width: 16),
        // Avg Mood
        Expanded(
          child: _buildStatCard(
            icon: Icons.stacked_bar_chart,
            iconColor: const Color(0xFF2B2BEE),
            label: 'Avg Mood',
            value: avgScore,
            valueSuffix: '/5',
            progress: avgValue, // 0-1
            progressColor: const Color(0xFF2B2BEE),
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    String? valueSuffix,
    required double progress,
    required Color progressColor,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withOpacity(0.08),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: iconColor, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: value,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (valueSuffix != null)
                      TextSpan(
                        text: valueSuffix,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.4),
                          fontSize: 16,
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: FractionallySizedBox(
                  widthFactor: progress.clamp(0.0, 1.0),
                  alignment: Alignment.centerLeft,
                  child: Container(
                    decoration: BoxDecoration(
                      color: progressColor,
                      borderRadius: BorderRadius.circular(2),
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

  /// Weekly Insight Card with Image
  Widget _buildInsightCard(MoodProvider moodProvider, double avgMood, String dominantVibe) {
    // Generate dynamic weekly highlight based on mood data
    final streak = moodProvider.getCurrentStreak();
    final moodHistory = moodProvider.moodHistory;
    final weeklyPattern = moodProvider.getWeeklyPatternDescription();
    
    String weeklyHighlight;
    
    if (moodHistory.isEmpty) {
      weeklyHighlight = "Start checking in with your mood to see personalized insights here! Your journey to self-awareness begins with a single check-in.";
    } else if (streak >= 7) {
      weeklyHighlight = "🎉 Amazing! You've been checking in for $streak days straight! Your consistency is helping build a clear picture of your emotional patterns.";
    } else if (streak >= 3) {
      weeklyHighlight = "Great progress! You're on a $streak-day streak. Your $dominantVibe vibes are dominating this week with an average mood score of ${(avgMood * 5).toStringAsFixed(1)}/5.";
    } else if (avgMood > 0.65) {
      weeklyHighlight = "You're having a great week! Your mood has been mostly $dominantVibe with positive energy. Keep up whatever you're doing! ✨";
    } else if (avgMood < 0.35) {
      weeklyHighlight = "This week has been a bit heavy. Remember, it's okay to have tough days. Consider trying some gentle self-care activities. 💙";
    } else {
      weeklyHighlight = "$weeklyPattern Your emotional balance looks healthy with a $dominantVibe overall vibe. Regular check-ins help track your journey better!";
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withOpacity(0.08),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image with overlay
              Stack(
                children: [
                  Container(
                    height: 120,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        topRight: Radius.circular(16),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFFFFB347).withOpacity(0.3),
                          const Color(0xFF6B5B95).withOpacity(0.3),
                          const Color(0xFF111118),
                        ],
                      ),
                    ),
                    child: Opacity(
                      opacity: 0.6,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(16),
                            topRight: Radius.circular(16),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              const Color(0xFFFF9F43).withOpacity(0.4),
                              const Color(0xFF8B5CF6).withOpacity(0.2),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Gradient overlay
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 80,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            const Color(0xFF111118),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Badge
                  Positioned(
                    top: 16,
                    right: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.4),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.1),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome,
                            color: Colors.white,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            'Insight',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              // Content
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Weekly Highlight',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      weeklyHighlight,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Recent Logs Section
  Widget _buildRecentLogs(MoodProvider moodProvider) {
    // Filter logic:
    // 1. Sort by timestamp desc (already done by Firestore, but safe to assume)
    // 2. Filter out consecutive logs closer than 30 mins UNLESS mood changed
    // 3. Take top 5
    
    final allLogs = moodProvider.moodHistory;
    final filteredLogs = <MoodModel>[];
    
    if (allLogs.isNotEmpty) {
      filteredLogs.add(allLogs.first);
      
      for (int i = 1; i < allLogs.length; i++) {
        final current = allLogs[i];
        final prev = filteredLogs.last; // This is actually the "next" chronological log since we are iterating desc list
        
        final timeDiff = prev.timestamp.difference(current.timestamp).abs();
        final hasMoodChanged = current.emotion != prev.emotion;
        
        // Keep if mood changed OR it's been more than 1 hour
        if (hasMoodChanged || timeDiff.inMinutes > 60) {
          filteredLogs.add(current);
        }
      }
    }
    
    final displayLogs = filteredLogs.take(5).toList();

    return Column(
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Recent Logs',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (displayLogs.isNotEmpty)
                TextButton(
                  onPressed: () {},
                  child: const Text(
                    'See All',
                    style: TextStyle(
                      color: Color(0xFF2B2BEE),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
        
        const SizedBox(height: 12),
        
        if (displayLogs.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            alignment: Alignment.center,
            child: Text(
              'No mood logs yet.\nCheck in from the home screen!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withOpacity(0.4),
                fontSize: 14,
              ),
            ),
          )
        else
          ...displayLogs.map((mood) {
            String emoji = '😐';
            Color color = Colors.grey;
            String title = 'Mood Check-in';
            
            // Determine style based on emotion
            switch (mood.emotion.toLowerCase()) {
              case 'energetic':
              case 'happy':
              case 'excited':
                emoji = '⚡';
                color = const Color(0xFFFACC15); // Yellow
                title = 'High Energy';
                break;
              case 'calm':
              case 'relaxed':
              case 'peaceful':
                emoji = '😌';
                color = const Color(0xFFEC4899); // Pink
                title = 'Calm & Balanced';
                break;
              case 'heavy':
              case 'sad':
              case 'tired':
                emoji = '😴';
                color = const Color(0xFF6366F1); // Indigo
                title = 'Low Energy';
                break;
              default:
                emoji = '✨';
                color = const Color(0xFF2B2BEE); // Blue
                title = mood.emotion[0].toUpperCase() + mood.emotion.substring(1);
            }
            
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildLogItem(
                emoji: emoji,
                emojiColor: color,
                title: title,
                time: _formatTimestamp(mood.timestamp),
              ),
            );
          }),
      ],
    );
  }

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final date = DateTime(timestamp.year, timestamp.month, timestamp.day);
    
    if (date == today) {
      return 'Today, ${DateFormat('h:mm a').format(timestamp)}';
    } else if (date == yesterday) {
      return 'Yesterday, ${DateFormat('h:mm a').format(timestamp)}';
    } else {
      return DateFormat('MMM d, h:mm a').format(timestamp);
    }
  }

  Widget _buildLogItem({
    required String emoji,
    required Color emojiColor,
    required String title,
    required String time,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withOpacity(0.08),
            ),
          ),
          child: Row(
            children: [
              // Emoji Container
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: emojiColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: emojiColor.withOpacity(0.3),
                  ),
                ),
                child: Center(
                  child: Text(
                    emoji,
                    style: const TextStyle(fontSize: 24),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              // Content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      time,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.4),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              // Arrow
              Icon(
                Icons.chevron_right,
                color: Colors.white.withOpacity(0.2),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Floating Action Button
  Widget _buildFloatingActionButton() {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2B2BEE).withOpacity(0.5),
            blurRadius: 20,
          ),
        ],
      ),
      child: FloatingActionButton(
        onPressed: () {},
        backgroundColor: const Color(0xFF2B2BEE),
        elevation: 0,
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }
}

/// Custom painter for mood trend chart
class _MoodTrendChartPainter extends CustomPainter {
  final List<double> data;
  final int todayIndex;

  _MoodTrendChartPainter(this.data, this.todayIndex);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF2B2BEE)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Grid lines
    final gridPaint = Paint()
      ..color = Colors.white.withOpacity(0.05)
      ..strokeWidth = 0.5;

    for (int i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        gridPaint,
      );
    }

    // Use actual data (default to valid list if empty)
    final points = data.length == 7 ? data : [0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5];
    
    final path = Path();
    final fillPath = Path();
    
    final stepX = size.width / (points.length - 1);
    
    fillPath.moveTo(0, size.height);

    for (int i = 0; i < points.length; i++) {
      final x = i * stepX;
      // Invert Y because 1.0 (high mood) should be at top (0)
      final y = size.height * (1 - points[i]);
      
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.lineTo(x, y);
      } else {
        final prevX = (i - 1) * stepX;
        final prevY = size.height * (1 - points[i - 1]);
        final ctrlX1 = prevX + stepX / 2;
        final ctrlX2 = x - stepX / 2;
        
        path.cubicTo(ctrlX1, prevY, ctrlX2, y, x, y);
        fillPath.cubicTo(ctrlX1, prevY, ctrlX2, y, x, y);
      }
    }

    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    // Gradient fill
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF2B2BEE).withOpacity(0.5),
          const Color(0xFF2B2BEE).withOpacity(0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawPath(fillPath, fillPaint);

    // Glow effect
    final glowPaint = Paint()
      ..color = const Color(0xFF2B2BEE).withOpacity(0.5)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    canvas.drawPath(path, glowPaint);
    canvas.drawPath(path, paint);

    // Current point
    final currentX = todayIndex * stepX;
    final currentY = size.height * (1 - points[todayIndex]);

    canvas.drawCircle(
      Offset(currentX, currentY),
      6,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(currentX, currentY),
      6,
      Paint()
        ..color = const Color(0xFF2B2BEE)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _MoodTrendChartPainter oldDelegate) {
    return oldDelegate.data != data || oldDelegate.todayIndex != todayIndex;
  }
}
