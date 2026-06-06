import 'package:cloud_firestore/cloud_firestore.dart';

/// Research Metrics Service
/// 
/// Tracks and logs research-grade metrics for paper publication:
/// - Cross-device message delivery latency
/// - Message completeness (no drops)
/// - Language consistency (% non-English leakage)
/// - Gemini success vs fallback rate
/// - Presence ping accuracy
class ResearchMetricsService {
  static final ResearchMetricsService _instance = ResearchMetricsService._internal();
  factory ResearchMetricsService() => _instance;
  ResearchMetricsService._internal();
  
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  
  // Counters for session
  int _geminiSuccessCount = 0;
  int _geminiFallbackCount = 0;
  int _languageLeakCount = 0;
  int _totalResponses = 0;
  int _presencePingsSent = 0;
  int _presencePingsFalsePositive = 0;
  final List<int> _messageLatenciesMs = [];
  
  /// Log Gemini response success
  void logGeminiSuccess() {
    _geminiSuccessCount++;
    _totalResponses++;
    print('ResearchMetrics: Gemini SUCCESS (${_geminiSuccessCount}/${_totalResponses})');
  }
  
  /// Log Gemini fallback used
  void logGeminiFallback(String reason) {
    _geminiFallbackCount++;
    _totalResponses++;
    print('ResearchMetrics: Gemini FALLBACK - $reason (${_geminiFallbackCount}/${_totalResponses})');
  }
  
  /// Log language consistency check
  void logLanguageCheck({
    required String expectedLanguage,
    required String responseLanguage,
    required bool isConsistent,
  }) {
    if (!isConsistent) {
      _languageLeakCount++;
      print('ResearchMetrics: LANGUAGE LEAK - Expected $expectedLanguage, got $responseLanguage');
    }
  }
  
  /// Log message delivery latency
  void logMessageLatency(int latencyMs) {
    _messageLatenciesMs.add(latencyMs);
    print('ResearchMetrics: Message latency ${latencyMs}ms');
  }
  
  /// Log presence ping
  void logPresencePing({bool wasFalsePositive = false}) {
    _presencePingsSent++;
    if (wasFalsePositive) {
      _presencePingsFalsePositive++;
    }
    print('ResearchMetrics: Presence ping sent (false positive: $wasFalsePositive)');
  }
  
  /// Get current metrics summary
  Map<String, dynamic> getMetricsSummary() {
    final avgLatency = _messageLatenciesMs.isEmpty 
        ? 0.0 
        : _messageLatenciesMs.reduce((a, b) => a + b) / _messageLatenciesMs.length;
    
    return {
      'geminiSuccessRate': _totalResponses > 0 
          ? (_geminiSuccessCount / _totalResponses * 100).toStringAsFixed(1) 
          : 'N/A',
      'geminiFallbackRate': _totalResponses > 0 
          ? (_geminiFallbackCount / _totalResponses * 100).toStringAsFixed(1) 
          : 'N/A',
      'languageLeakCount': _languageLeakCount,
      'totalResponses': _totalResponses,
      'avgMessageLatencyMs': avgLatency.toStringAsFixed(1),
      'presencePingAccuracy': _presencePingsSent > 0 
          ? (100 - (_presencePingsFalsePositive / _presencePingsSent * 100)).toStringAsFixed(1)
          : 'N/A',
    };
  }
  
  /// Print metrics summary to console
  void printMetricsSummary() {
    final summary = getMetricsSummary();
    print('');
    print('═══════════════════════════════════════════');
    print('       RESEARCH METRICS SUMMARY');
    print('═══════════════════════════════════════════');
    print('Gemini Success Rate: ${summary['geminiSuccessRate']}%');
    print('Gemini Fallback Rate: ${summary['geminiFallbackRate']}%');
    print('Language Leaks: ${summary['languageLeakCount']}');
    print('Total Responses: ${summary['totalResponses']}');
    print('Avg Message Latency: ${summary['avgMessageLatencyMs']}ms');
    print('Presence Ping Accuracy: ${summary['presencePingAccuracy']}%');
    print('═══════════════════════════════════════════');
    print('');
  }
  
  /// Reset counters for new session
  void resetCounters() {
    _geminiSuccessCount = 0;
    _geminiFallbackCount = 0;
    _languageLeakCount = 0;
    _totalResponses = 0;
    _presencePingsSent = 0;
    _presencePingsFalsePositive = 0;
    _messageLatenciesMs.clear();
  }
  
  /// Save metrics to Firestore for analysis
  Future<void> saveMetricsToFirestore(String uid) async {
    try {
      await _firestore.collection('research_metrics').add({
        'uid': uid,
        'timestamp': FieldValue.serverTimestamp(),
        'metrics': getMetricsSummary(),
        'rawData': {
          'geminiSuccessCount': _geminiSuccessCount,
          'geminiFallbackCount': _geminiFallbackCount,
          'languageLeakCount': _languageLeakCount,
          'totalResponses': _totalResponses,
          'presencePingsSent': _presencePingsSent,
          'presencePingsFalsePositive': _presencePingsFalsePositive,
          'messageLatenciesMs': _messageLatenciesMs,
        },
      });
      print('ResearchMetrics: Saved to Firestore');
    } catch (e) {
      print('ResearchMetrics: Error saving to Firestore: $e');
    }
  }
}
