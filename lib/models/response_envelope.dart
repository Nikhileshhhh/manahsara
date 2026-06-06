/// Response Envelope for Atomic Multi-Message Delivery
/// 
/// Ensures that split messages are delivered atomically as a single
/// conversational turn, preventing partial emotional delivery.
class ResponseEnvelope {
  final String turnId;
  final int chunkIndex;
  final int totalChunks;
  final String text;
  final bool isFinalChunk;
  final DateTime timestamp;

  ResponseEnvelope({
    required this.turnId,
    required this.chunkIndex,
    required this.totalChunks,
    required this.text,
    required this.isFinalChunk,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  /// Check if this envelope completes the response
  bool get isComplete => isFinalChunk;
  
  /// Check if this is the first chunk
  bool get isFirstChunk => chunkIndex == 0;

  factory ResponseEnvelope.single(String text, String turnId) {
    return ResponseEnvelope(
      turnId: turnId,
      chunkIndex: 0,
      totalChunks: 1,
      text: text,
      isFinalChunk: true,
    );
  }

  factory ResponseEnvelope.fromChunks(List<String> chunks, String turnId, int index) {
    return ResponseEnvelope(
      turnId: turnId,
      chunkIndex: index,
      totalChunks: chunks.length,
      text: chunks[index],
      isFinalChunk: index == chunks.length - 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'turnId': turnId,
      'chunkIndex': chunkIndex,
      'totalChunks': totalChunks,
      'text': text,
      'isFinalChunk': isFinalChunk,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory ResponseEnvelope.fromMap(Map<String, dynamic> map) {
    return ResponseEnvelope(
      turnId: map['turnId'] ?? '',
      chunkIndex: map['chunkIndex'] ?? 0,
      totalChunks: map['totalChunks'] ?? 1,
      text: map['text'] ?? '',
      isFinalChunk: map['isFinalChunk'] ?? true,
      timestamp: map['timestamp'] != null 
          ? DateTime.parse(map['timestamp']) 
          : DateTime.now(),
    );
  }

  @override
  String toString() {
    return 'ResponseEnvelope(turnId: $turnId, chunk: $chunkIndex/$totalChunks, final: $isFinalChunk)';
  }
}

/// Helper to generate unique turn IDs
class TurnIdGenerator {
  static String generate() {
    final now = DateTime.now();
    return '${now.millisecondsSinceEpoch}_${now.microsecond}';
  }
}
