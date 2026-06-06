import 'package:cloud_firestore/cloud_firestore.dart';

/// Conversation model
class ConversationModel {
  final String conversationId;
  final String uid;
  final String? lastMessage;
  final DateTime updatedAt;
  final DateTime createdAt;
  final int messageCount;
  final String? detectedLanguageStyle;

  ConversationModel({
    required this.conversationId,
    required this.uid,
    this.lastMessage,
    required this.updatedAt,
    required this.createdAt,
    this.messageCount = 0,
    this.detectedLanguageStyle,
  });

  factory ConversationModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return ConversationModel(
      conversationId: doc.id,
      uid: data['uid'] ?? '',
      lastMessage: data['lastMessage'],
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      messageCount: data['messageCount'] ?? 0,
      detectedLanguageStyle: data['detectedLanguageStyle'],
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'uid': uid,
      'lastMessage': lastMessage,
      'updatedAt': Timestamp.fromDate(updatedAt),
      'createdAt': Timestamp.fromDate(createdAt),
      'messageCount': messageCount,
      'detectedLanguageStyle': detectedLanguageStyle,
    };
  }

  ConversationModel copyWith({
    String? lastMessage,
    DateTime? updatedAt,
    int? messageCount,
    String? detectedLanguageStyle,
  }) {
    return ConversationModel(
      conversationId: conversationId,
      uid: uid,
      lastMessage: lastMessage ?? this.lastMessage,
      updatedAt: updatedAt ?? this.updatedAt,
      createdAt: createdAt,
      messageCount: messageCount ?? this.messageCount,
      detectedLanguageStyle: detectedLanguageStyle ?? this.detectedLanguageStyle,
    );
  }
}
