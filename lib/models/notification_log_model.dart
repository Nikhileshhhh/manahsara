import 'package:cloud_firestore/cloud_firestore.dart';

/// Model for notification audit log entries
/// Stored in 'notifications_log' collection
class NotificationLogModel {
  final String id;
  final String uid;
  final NotificationType type;
  final ProactiveTrigger trigger;
  final String text;
  final DateTime sentAt;
  final bool delivered;
  final String? campaignId;
  final String dispatchedBy; // 'cloudFunction' | 'orchestrator' | 'campaign'
  final bool optedOut; // Whether user was opted out at time of attempt
  final String? messageId; // Reference to the message doc created in chat
  final Map<String, dynamic>? metadata;

  NotificationLogModel({
    required this.id,
    required this.uid,
    required this.type,
    required this.trigger,
    required this.text,
    required this.sentAt,
    this.delivered = false,
    this.campaignId,
    this.dispatchedBy = 'orchestrator',
    this.optedOut = false,
    this.messageId,
    this.metadata,
  });

  factory NotificationLogModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return NotificationLogModel(
      id: doc.id,
      uid: data['uid'] ?? '',
      type: NotificationType.fromString(data['type'] ?? 'proactive'),
      trigger: ProactiveTrigger.fromString(data['trigger'] ?? 'unknown'),
      text: data['text'] ?? '',
      sentAt: (data['sentAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      delivered: data['delivered'] ?? false,
      campaignId: data['campaignId'],
      dispatchedBy: data['dispatchedBy'] ?? 'orchestrator',
      optedOut: data['optedOut'] ?? false,
      messageId: data['messageId'],
      metadata: data['metadata'],
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'uid': uid,
      'type': type.value,
      'trigger': trigger.value,
      'text': text,
      'sentAt': Timestamp.fromDate(sentAt),
      'delivered': delivered,
      'campaignId': campaignId,
      'dispatchedBy': dispatchedBy,
      'optedOut': optedOut,
      'messageId': messageId,
      'metadata': metadata,
    };
  }

  NotificationLogModel copyWith({
    bool? delivered,
    String? messageId,
    Map<String, dynamic>? metadata,
  }) {
    return NotificationLogModel(
      id: id,
      uid: uid,
      type: type,
      trigger: trigger,
      text: text,
      sentAt: sentAt,
      delivered: delivered ?? this.delivered,
      campaignId: campaignId,
      dispatchedBy: dispatchedBy,
      optedOut: optedOut,
      messageId: messageId ?? this.messageId,
      metadata: metadata ?? this.metadata,
    );
  }
}

/// Type of notification sent
enum NotificationType {
  proactive('proactive'),
  campaign('campaign'),
  system('system'),
  crisis('crisis');

  final String value;
  const NotificationType(this.value);

  static NotificationType fromString(String value) {
    return NotificationType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => NotificationType.proactive,
    );
  }
}

/// Trigger that caused the proactive message
enum ProactiveTrigger {
  morning('morning'),
  evening('evening'),
  inactivity('inactivity'),
  emotionDip('emotion_dip'),
  positiveEngagement('positive_engagement'),
  randomFriendly('random_friendly'),
  moodFollowUp('mood_follow_up'),
  campaign('campaign'),
  unknown('unknown');

  final String value;
  const ProactiveTrigger(this.value);

  static ProactiveTrigger fromString(String value) {
    return ProactiveTrigger.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ProactiveTrigger.unknown,
    );
  }
}
