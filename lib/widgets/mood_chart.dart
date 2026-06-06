import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../config/theme.dart';
import '../models/mood_model.dart';

/// Mood Chart Widget - displays emotional trends
class MoodChart extends StatelessWidget {
  final List<MoodModel> moods;
  final int days;

  const MoodChart({
    super.key,
    required this.moods,
    this.days = 7,
  });

  @override
  Widget build(BuildContext context) {
    if (moods.isEmpty) {
      return _buildEmptyChart();
    }

    return SizedBox(
      height: 200,
      child: LineChart(
        LineChartData(
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: 1,
            getDrawingHorizontalLine: (value) {
              return FlLine(
                color: AppTheme.textLight.withOpacity(0.2),
                strokeWidth: 1,
              );
            },
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                getTitlesWidget: (value, meta) {
                  String emoji;
                  switch (value.toInt()) {
                    case 1:
                      emoji = '😢';
                      break;
                    case 2:
                      emoji = '😐';
                      break;
                    case 3:
                      emoji = '😊';
                      break;
                    default:
                      return const SizedBox.shrink();
                  }
                  return Text(emoji, style: const TextStyle(fontSize: 16));
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  final date = DateTime.now().subtract(
                    Duration(days: days - 1 - value.toInt()),
                  );
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _formatDay(date),
                      style: TextStyle(
                        color: AppTheme.textLight,
                        fontSize: 12,
                      ),
                    ),
                  );
                },
                reservedSize: 30,
                interval: 1,
              ),
            ),
          ),
          borderData: FlBorderData(show: false),
          minX: 0,
          maxX: (days - 1).toDouble(),
          minY: 0,
          maxY: 4,
          lineBarsData: [
            LineChartBarData(
              spots: _getMoodSpots(),
              isCurved: true,
              color: AppTheme.primaryColor,
              barWidth: 3,
              dotData: FlDotData(
                show: true,
                getDotPainter: (spot, percent, barData, index) {
                  return FlDotCirclePainter(
                    radius: 5,
                    color: AppTheme.primaryColor,
                    strokeWidth: 2,
                    strokeColor: Colors.white,
                  );
                },
              ),
              belowBarData: BarAreaData(
                show: true,
                color: AppTheme.primaryColor.withOpacity(0.1),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<FlSpot> _getMoodSpots() {
    final Map<int, List<double>> dayMoods = {};

    for (final mood in moods) {
      final daysAgo = DateTime.now().difference(mood.timestamp).inDays;
      if (daysAgo < days) {
        final x = days - 1 - daysAgo;
        dayMoods[x] ??= [];
        dayMoods[x]!.add(_moodToScore(mood.emotion));
      }
    }

    final spots = <FlSpot>[];
    for (int i = 0; i < days; i++) {
      if (dayMoods.containsKey(i) && dayMoods[i]!.isNotEmpty) {
        final avg = dayMoods[i]!.reduce((a, b) => a + b) / dayMoods[i]!.length;
        spots.add(FlSpot(i.toDouble(), avg));
      }
    }

    return spots;
  }

  double _moodToScore(String mood) {
    switch (mood.toLowerCase()) {
      case 'happy':
      case 'excited':
      case 'hopeful':
        return 3;
      case 'neutral':
        return 2;
      case 'sad':
      case 'anxious':
      case 'stressed':
      case 'lonely':
      case 'angry':
      case 'confused':
        return 1;
      default:
        return 2;
    }
  }

  String _formatDay(DateTime date) {
    final weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return weekdays[date.weekday - 1];
  }

  Widget _buildEmptyChart() {
    return Container(
      height: 200,
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.insights_outlined,
            size: 48,
            color: AppTheme.textLight,
          ),
          const SizedBox(height: 12),
          Text(
            'No mood data yet',
            style: TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
