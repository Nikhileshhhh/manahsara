import 'package:cloud_firestore/cloud_firestore.dart';

/// Message model for chat
/// 
/// Uses dual timestamps for cross-device sync:
/// - `timestamp`: Server timestamp for backend ordering (may be null initially)
/// - `clientCreatedAt`: Client timestamp for stable UI ordering (always set)
class MessageModel {
  final String messageId;
  final String conversationId;
  final String text;
  final String sender; // 'user' or 'agent' or 'system'
  final DateTime timestamp;
  final DateTime clientCreatedAt;  // For stable UI ordering
  final EmotionData? emotion;
  final bool isRead;
  final MessageOrigin origin; // Where the message came from
  final MessageMeta? meta; // Additional metadata for proactive/campaign messages

  MessageModel({
    required this.messageId,
    required this.conversationId,
    required this.text,
    required this.sender,
    required this.timestamp,
    DateTime? clientCreatedAt,
    this.emotion,
    this.isRead = false,
    this.origin = MessageOrigin.user,
    this.meta,
  }) : clientCreatedAt = clientCreatedAt ?? timestamp;

  bool get isFromUser => sender == 'user';
  bool get isFromAgent => sender == 'agent';
  bool get isFromSystem => sender == 'system';
  bool get isProactive => origin == MessageOrigin.proactive;
  bool get isCampaign => origin == MessageOrigin.campaign;

  factory MessageModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final serverTimestamp = (data['timestamp'] as Timestamp?)?.toDate();
    final clientTimestamp = (data['clientCreatedAt'] as Timestamp?)?.toDate();
    
    // Use clientCreatedAt if timestamp is null (during server resolution)
    final effectiveTimestamp = serverTimestamp ?? clientTimestamp ?? DateTime.now();
    
    return MessageModel(
      messageId: doc.id,
      conversationId: data['conversationId'] ?? '',
      text: data['text'] ?? '',
      sender: data['sender'] ?? 'user',
      timestamp: effectiveTimestamp,
      clientCreatedAt: clientTimestamp ?? effectiveTimestamp,
      emotion: data['emotion'] != null 
          ? EmotionData.fromMap(data['emotion']) 
          : null,
      isRead: data['isRead'] ?? false,
      origin: MessageOrigin.fromString(data['origin'] ?? 'user'),
      meta: data['meta'] != null ? MessageMeta.fromMap(data['meta']) : null,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'conversationId': conversationId,
      'text': text,
      'sender': sender,
      'timestamp': Timestamp.fromDate(timestamp),
      'clientCreatedAt': Timestamp.fromDate(clientCreatedAt),
      'emotion': emotion?.toMap(),
      'isRead': isRead,
      'origin': origin.value,
      'meta': meta?.toMap(),
    };
  }

  MessageModel copyWith({
    String? text,
    EmotionData? emotion,
    bool? isRead,
    MessageOrigin? origin,
    MessageMeta? meta,
  }) {
    return MessageModel(
      messageId: messageId,
      conversationId: conversationId,
      text: text ?? this.text,
      sender: sender,
      timestamp: timestamp,
      emotion: emotion ?? this.emotion,
      isRead: isRead ?? this.isRead,
      origin: origin ?? this.origin,
      meta: meta ?? this.meta,
    );
  }
}

/// Origin of the message
enum MessageOrigin {
  user('user'),
  proactive('proactive'),
  campaign('campaign'),
  system('system');

  final String value;
  const MessageOrigin(this.value);

  static MessageOrigin fromString(String value) {
    return MessageOrigin.values.firstWhere(
      (e) => e.value == value,
      orElse: () => MessageOrigin.user,
    );
  }
}

/// Additional metadata for proactive/campaign messages
class MessageMeta {
  final String? notificationId;
  final String? campaignId;
  final String? trigger; // What triggered this proactive message
  final DateTime? scheduledAt;

  MessageMeta({
    this.notificationId,
    this.campaignId,
    this.trigger,
    this.scheduledAt,
  });

  factory MessageMeta.fromMap(Map<String, dynamic> map) {
    return MessageMeta(
      notificationId: map['notificationId'],
      campaignId: map['campaignId'],
      trigger: map['trigger'],
      scheduledAt: (map['scheduledAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'notificationId': notificationId,
      'campaignId': campaignId,
      'trigger': trigger,
      'scheduledAt': scheduledAt != null ? Timestamp.fromDate(scheduledAt!) : null,
    };
  }
}

/// Emotion data detected from message
class EmotionData {
  final String primaryEmotion;
  final double confidence;
  final Map<String, double> emotionScores;
  final bool isCrisis;
  final bool isDistressed;

  EmotionData({
    required this.primaryEmotion,
    required this.confidence,
    this.emotionScores = const {},
    this.isCrisis = false,
    this.isDistressed = false,
  });

  factory EmotionData.fromMap(Map<String, dynamic> map) {
    // Safely convert emotionScores - Firestore may return int or double
    final rawScores = map['emotionScores'] as Map<String, dynamic>? ?? {};
    final safeScores = <String, double>{};
    rawScores.forEach((key, value) {
      if (value is num) {
        safeScores[key] = value.toDouble();
      }
    });
    
    return EmotionData(
      primaryEmotion: map['primaryEmotion'] ?? 'neutral',
      confidence: (map['confidence'] as num?)?.toDouble() ?? 0.5,
      emotionScores: safeScores,
      isCrisis: map['isCrisis'] ?? false,
      isDistressed: map['isDistressed'] ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'primaryEmotion': primaryEmotion,
      'confidence': confidence,
      'emotionScores': emotionScores,
      'isCrisis': isCrisis,
      'isDistressed': isDistressed,
    };
  }

  /// Check if emotion indicates user needs extra care
  bool get needsSupport => 
      isCrisis || 
      isDistressed || 
      ['sad', 'anxious', 'stressed', 'lonely'].contains(primaryEmotion.toLowerCase());
  
  /// Check if emotion is negative (for trend detection)
  bool get isNegative =>
      ['sad', 'anxious', 'stressed', 'lonely', 'angry', 'hopeless', 'distress']
          .contains(primaryEmotion.toLowerCase());
}
