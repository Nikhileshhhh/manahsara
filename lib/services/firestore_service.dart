import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user_model.dart';
import '../models/message_model.dart';
import '../models/conversation_model.dart';
import '../models/mood_model.dart';
import '../models/notification_log_model.dart';
import '../models/rate_limit_model.dart';
import '../config/constants.dart';
import '../config/env.dart';

/// Firestore service for data operations
class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // ============== USER OPERATIONS ==============

  /// Get user by ID
  Future<UserModel?> getUser(String uid) async {
    final doc = await _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .get();
    
    if (doc.exists) {
      return UserModel.fromFirestore(doc);
    }
    return null;
  }

  /// Update user
  Future<void> updateUser(UserModel user) async {
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(user.uid)
        .update(user.toFirestore());
  }
  
  /// Update just the user's name (extracted from conversation)
  Future<void> updateUserName(String uid, String name) async {
    print('FirestoreService: Updating user name for $uid to "$name"');
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .update({'name': name});
  }
  
  /// Update user's last app open time
  Future<void> updateLastAppOpen(String uid) async {
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .update({'lastAppOpen': Timestamp.now()});
  }
  
  /// Update user's last emotion
  Future<void> updateLastEmotion(String uid, String emotion, double confidence) async {
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .update({
      'lastEmotion': {
        'value': emotion,
        'confidence': confidence,
        'timestamp': Timestamp.now(),
      },
    });
  }
  
  /// Register FCM token for user (multi-device support)
  Future<void> registerFcmToken(String uid, String token) async {
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .update({
      'fcmTokens': FieldValue.arrayUnion([token]),
    });
  }
  
  /// Unregister FCM token for user
  Future<void> unregisterFcmToken(String uid, String token) async {
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .update({
      'fcmTokens': FieldValue.arrayRemove([token]),
    });
  }
  
  /// Update user preferences
  Future<void> updateUserPreferences(String uid, UserPreferences preferences) async {
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .update({'preferences': preferences.toMap()});
  }
  
  /// Get users eligible for proactive messages
  Future<List<UserModel>> getUsersForProactiveCheck({int limit = 100}) async {
    final query = await _firestore
        .collection(AppConstants.usersCollection)
        .where('preferences.allowProactive', isEqualTo: true)
        .where('preferences.doNotDisturb', isEqualTo: false)
        .limit(limit)
        .get();
    
    return query.docs.map((doc) => UserModel.fromFirestore(doc)).toList();
  }

  // ============== CONVERSATION OPERATIONS ==============

  /// Get or create conversation for user
  /// uses deterministic ID 'conv_$uid' to ensure cross-device sync
  /// Also migrates legacy conversations to the new ID
  Future<ConversationModel> getOrCreateConversation(String uid) async {
    final deterministicId = 'conv_$uid';
    final docRef = _firestore.collection(AppConstants.conversationsCollection).doc(deterministicId);
    
    final doc = await docRef.get();

    if (doc.exists) {
      return ConversationModel.fromFirestore(doc);
    }

    // Check for legacy conversations (old random IDs) and migrate
    print('FirestoreService: No conv_$uid found, checking for legacy conversations...');
    try {
      final legacyQuery = await _firestore
          .collection(AppConstants.conversationsCollection)
          .where('uid', isEqualTo: uid)
          .orderBy('updatedAt', descending: true)
          .limit(1)
          .get();
      
      if (legacyQuery.docs.isNotEmpty) {
        final legacyConv = ConversationModel.fromFirestore(legacyQuery.docs.first);
        print('FirestoreService: Found legacy conversation: ${legacyConv.conversationId}');
        
        // Migrate: copy messages from legacy to new conversation ID
        await _migrateMessages(legacyConv.conversationId, deterministicId);
        
        // Create new conversation with deterministic ID (copy metadata)
        final newConversation = ConversationModel(
          conversationId: deterministicId,
          uid: uid,
          createdAt: legacyConv.createdAt,
          updatedAt: DateTime.now(),
          lastMessage: legacyConv.lastMessage,
          messageCount: legacyConv.messageCount,
          detectedLanguageStyle: legacyConv.detectedLanguageStyle,
        );
        await docRef.set(newConversation.toFirestore());
        print('FirestoreService: Migrated legacy conversation to $deterministicId');
        return newConversation;
      }
    } catch (e) {
      // If query fails (e.g., missing index), just create new conversation
      print('FirestoreService: Legacy query failed (probably missing index): $e');
    }

    // Create new conversation with deterministic ID
    final conversation = ConversationModel(
      conversationId: deterministicId,
      uid: uid,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await docRef.set(conversation.toFirestore());
    return conversation;
  }
  
  /// Migrate messages from legacy conversation to new deterministic conversation
  Future<void> _migrateMessages(String oldConvId, String newConvId) async {
    print('FirestoreService: Migrating messages from $oldConvId to $newConvId');
    
    // Get all messages from old conversation
    final oldMessages = await _firestore
        .collection(AppConstants.messagesCollection)
        .where('conversationId', isEqualTo: oldConvId)
        .get();
    
    print('FirestoreService: Found ${oldMessages.docs.length} messages to migrate');
    
    // Update each message's conversationId to the new one
    final batch = _firestore.batch();
    for (final doc in oldMessages.docs) {
      batch.update(doc.reference, {'conversationId': newConvId});
    }
    await batch.commit();
    print('FirestoreService: Migration complete');
  }

  /// Update conversation last message
  Future<void> updateConversationLastMessage(
    String conversationId,
    String lastMessage,
  ) async {
    await _firestore
        .collection(AppConstants.conversationsCollection)
        .doc(conversationId)
        .update({
      'lastMessage': lastMessage,
      'updatedAt': Timestamp.now(),
      'messageCount': FieldValue.increment(1),
    });
  }

  /// Update conversation language style
  Future<void> updateConversationLanguageStyle(
    String conversationId,
    String languageStyle,
  ) async {
    await _firestore
        .collection(AppConstants.conversationsCollection)
        .doc(conversationId)
        .update({
      'detectedLanguageStyle': languageStyle,
      'updatedAt': Timestamp.now(),
    });
  }

  // ============== MESSAGE OPERATIONS ==============

  /// Add message to conversation
  /// 
  /// Uses FieldValue.serverTimestamp() for consistent ordering across devices.
  /// This is critical for cross-device sync - client clocks may differ.
  Future<MessageModel> addMessage({
    required String conversationId,
    required String text,
    required String sender,
    EmotionData? emotion,
    MessageOrigin origin = MessageOrigin.user,
    MessageMeta? meta,
  }) async {
    final messageRef = _firestore
        .collection(AppConstants.messagesCollection)
        .doc();

    // Create the message model with current client time for return value
    // The Firestore document will use server timestamp for ordering
    final clientTimestamp = DateTime.now();
    final message = MessageModel(
      messageId: messageRef.id,
      conversationId: conversationId,
      text: text,
      sender: sender,
      timestamp: clientTimestamp,
      emotion: emotion,
      origin: origin,
      meta: meta,
    );

    // Write to Firestore with SERVER timestamp for consistent ordering
    final firestoreData = message.toFirestore();
    firestoreData['timestamp'] = FieldValue.serverTimestamp();
    
    await messageRef.set(firestoreData);
    
    // Update conversation
    await updateConversationLastMessage(conversationId, text);

    return message;
  }
  
  /// Add proactive message to conversation
  Future<MessageModel> addProactiveMessage({
    required String conversationId,
    required String text,
    required String trigger,
    String? notificationId,
    String? campaignId,
  }) async {
    return addMessage(
      conversationId: conversationId,
      text: text,
      sender: AppConstants.senderAgent,
      origin: campaignId != null ? MessageOrigin.campaign : MessageOrigin.proactive,
      meta: MessageMeta(
        notificationId: notificationId,
        campaignId: campaignId,
        trigger: trigger,
        scheduledAt: DateTime.now(),
      ),
    );
  }

  /// Stream messages for conversation
  Stream<List<MessageModel>> streamMessages(String conversationId) {
    return _firestore
        .collection(AppConstants.messagesCollection)
        .where('conversationId', isEqualTo: conversationId)
        .orderBy('timestamp', descending: true)
        .limit(AppConstants.maxMessagesPerLoad)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => MessageModel.fromFirestore(doc))
            .toList());
  }

  /// Get recent messages for context
  Future<List<MessageModel>> getRecentMessages(
    String conversationId, {
    int limit = 10,
  }) async {
    final query = await _firestore
        .collection(AppConstants.messagesCollection)
        .where('conversationId', isEqualTo: conversationId)
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .get();

    return query.docs
        .map((doc) => MessageModel.fromFirestore(doc))
        .toList()
        .reversed
        .toList();
  }
  
  /// Get today's messages for daily reflection
  Future<List<MessageModel>> getTodaysMessages(String conversationId) async {
    // Get start of today
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    
    print('FirestoreService: Getting today\'s messages for conversation: $conversationId');
    print('FirestoreService: Start of day: $startOfDay');
    
    try {
      // First, try to get all recent messages and filter client-side
      // This avoids composite index issues
      final query = await _firestore
          .collection(AppConstants.messagesCollection)
          .where('conversationId', isEqualTo: conversationId)
          .orderBy('timestamp', descending: true)
          .limit(100) // Get last 100 messages
          .get();
      
      print('FirestoreService: Found ${query.docs.length} total messages');
      
      // Filter to today's messages client-side
      final allMessages = query.docs
          .map((doc) => MessageModel.fromFirestore(doc))
          .toList();
      
      final todaysMessages = allMessages.where((msg) {
        return msg.timestamp.isAfter(startOfDay) || 
               msg.timestamp.isAtSameMomentAs(startOfDay);
      }).toList();
      
      // Sort by timestamp ascending (oldest first)
      todaysMessages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      
      print('FirestoreService: Found ${todaysMessages.length} messages from today');
      
      // Debug: Print first few messages
      for (var i = 0; i < todaysMessages.length && i < 3; i++) {
        print('FirestoreService: Message ${i + 1}: ${todaysMessages[i].sender} - ${todaysMessages[i].text.substring(0, min(50, todaysMessages[i].text.length))}...');
      }
      
      return todaysMessages;
    } catch (e) {
      print('FirestoreService: Error getting today\'s messages: $e');
      return [];
    }
  }
  
  // Helper for min
  int min(int a, int b) => a < b ? a : b;

  // ============== MOOD OPERATIONS ==============

  /// Add mood entry
  Future<MoodModel> addMood({
    required String uid,
    required String emotion,
    required double confidenceScore,
    String? trigger,
  }) async {
    final moodRef = _firestore
        .collection(AppConstants.moodHistoryCollection)
        .doc();

    final mood = MoodModel(
      moodId: moodRef.id,
      uid: uid,
      emotion: emotion,
      confidenceScore: confidenceScore,
      timestamp: DateTime.now(),
      trigger: trigger,
    );

    await moodRef.set(mood.toFirestore());
    
    // Also update user's lastEmotion
    await updateLastEmotion(uid, emotion, confidenceScore);
    
    return mood;
  }

  /// Get mood history for user
  Future<List<MoodModel>> getMoodHistory(
    String uid, {
    int days = 7,
  }) async {
    final startDate = DateTime.now().subtract(Duration(days: days));
    
    final query = await _firestore
        .collection(AppConstants.moodHistoryCollection)
        .where('uid', isEqualTo: uid)
        .where('timestamp', isGreaterThan: Timestamp.fromDate(startDate))
        .orderBy('timestamp', descending: true)
        .get();

    return query.docs
        .map((doc) => MoodModel.fromFirestore(doc))
        .toList();
  }

  /// Stream mood history
  Stream<List<MoodModel>> streamMoodHistory(String uid, {int days = 7}) {
    final startDate = DateTime.now().subtract(Duration(days: days));
    
    return _firestore
        .collection(AppConstants.moodHistoryCollection)
        .where('uid', isEqualTo: uid)
        .where('timestamp', isGreaterThan: Timestamp.fromDate(startDate))
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => MoodModel.fromFirestore(doc))
            .toList());
  }

  /// Get mood statistics
  Future<MoodStats> getMoodStats(String uid, {int days = 7}) async {
    final moods = await getMoodHistory(uid, days: days);
    return MoodStats.fromMoods(moods);
  }
  
  /// Get emotion trend (for detecting dips)
  Future<EmotionTrend> getEmotionTrend(String uid, {int days = 7}) async {
    final moods = await getMoodHistory(uid, days: days);
    
    if (moods.isEmpty) {
      return EmotionTrend(
        negativeCount: 0,
        totalCount: 0,
        hasEmotionDip: false,
        trend: 'stable',
      );
    }
    
    int negativeCount = 0;
    for (final mood in moods) {
      if (AppConstants.negativeEmotions.contains(mood.emotion.toLowerCase())) {
        negativeCount++;
      }
    }
    
    final hasEmotionDip = negativeCount >= Env.emotionDipThreshold;
    
    // Determine trend
    String trend = 'stable';
    if (moods.length >= 3) {
      // Compare first half to second half
      final midpoint = moods.length ~/ 2;
      final recentMoods = moods.sublist(0, midpoint);
      final olderMoods = moods.sublist(midpoint);
      
      int recentNegative = recentMoods.where((m) => 
          AppConstants.negativeEmotions.contains(m.emotion.toLowerCase())).length;
      int olderNegative = olderMoods.where((m) => 
          AppConstants.negativeEmotions.contains(m.emotion.toLowerCase())).length;
      
      if (recentNegative > olderNegative) {
        trend = 'declining';
      } else if (recentNegative < olderNegative) {
        trend = 'improving';
      }
    }
    
    return EmotionTrend(
      negativeCount: negativeCount,
      totalCount: moods.length,
      hasEmotionDip: hasEmotionDip,
      trend: trend,
    );
  }

  // ============== NOTIFICATION LOG OPERATIONS ==============
  
  /// Add notification log entry
  Future<NotificationLogModel> addNotificationLog({
    required String uid,
    required NotificationType type,
    required ProactiveTrigger trigger,
    required String text,
    String? campaignId,
    String dispatchedBy = 'orchestrator',
    bool optedOut = false,
    String? messageId,
    Map<String, dynamic>? metadata,
  }) async {
    final logRef = _firestore
        .collection(AppConstants.notificationsLogCollection)
        .doc();
    
    final log = NotificationLogModel(
      id: logRef.id,
      uid: uid,
      type: type,
      trigger: trigger,
      text: text,
      sentAt: DateTime.now(),
      delivered: false,
      campaignId: campaignId,
      dispatchedBy: dispatchedBy,
      optedOut: optedOut,
      messageId: messageId,
      metadata: metadata,
    );
    
    await logRef.set(log.toFirestore());
    return log;
  }
  
  /// Update notification log delivery status
  Future<void> updateNotificationLogDelivery(String logId, bool delivered) async {
    await _firestore
        .collection(AppConstants.notificationsLogCollection)
        .doc(logId)
        .update({'delivered': delivered});
  }
  
  /// Get notification logs for user
  Future<List<NotificationLogModel>> getNotificationLogs(
    String uid, {
    int days = 30,
    int limit = 50,
  }) async {
    final startDate = DateTime.now().subtract(Duration(days: days));
    
    final query = await _firestore
        .collection(AppConstants.notificationsLogCollection)
        .where('uid', isEqualTo: uid)
        .where('sentAt', isGreaterThan: Timestamp.fromDate(startDate))
        .orderBy('sentAt', descending: true)
        .limit(limit)
        .get();
    
    return query.docs
        .map((doc) => NotificationLogModel.fromFirestore(doc))
        .toList();
  }

  // ============== RATE LIMIT OPERATIONS ==============
  
  /// Get rate limit for user
  Future<RateLimitModel> getRateLimit(String uid) async {
    final doc = await _firestore
        .collection(AppConstants.rateLimitsCollection)
        .doc(uid)
        .get();
    
    if (doc.exists) {
      return RateLimitModel.fromFirestore(doc);
    }
    
    return RateLimitModel.empty(uid);
  }
  
  /// Update rate limit for user
  Future<void> updateRateLimit(RateLimitModel rateLimit) async {
    await _firestore
        .collection(AppConstants.rateLimitsCollection)
        .doc(rateLimit.uid)
        .set(rateLimit.toFirestore(), SetOptions(merge: true));
  }
  
  /// Check if user can receive proactive message
  Future<bool> canSendProactive(String uid) async {
    final rateLimit = await getRateLimit(uid);
    return rateLimit.canSendProactive(maxPerTwoDays: Env.maxProactivePerTwoDays);
  }
  
  /// Check if user can receive emotional support message
  Future<bool> canSendEmotionalSupport(String uid) async {
    final rateLimit = await getRateLimit(uid);
    return rateLimit.canSendEmotionalSupport(maxPerWeek: Env.maxEmotionalSupportPerWeek);
  }
  
  /// Record proactive message sent
  Future<void> recordProactiveSent(String uid, {bool isEmotionalSupport = false}) async {
    final rateLimit = await getRateLimit(uid);
    final updated = isEmotionalSupport 
        ? rateLimit.afterEmotionalSupport()
        : rateLimit.afterProactive();
    await updateRateLimit(updated);
  }

  // ============== MEMORY OPERATIONS ==============

  /// Get user's emotional patterns
  Future<Map<String, dynamic>> getEmotionalPatterns(String uid) async {
    final moods = await getMoodHistory(uid, days: 30);
    
    if (moods.isEmpty) {
      return {
        'dominantMood': 'neutral',
        'moodVariability': 0.0,
        'patterns': [],
      };
    }

    // Calculate mood frequencies
    final moodCounts = <String, int>{};
    for (final mood in moods) {
      moodCounts[mood.emotion] = (moodCounts[mood.emotion] ?? 0) + 1;
    }

    // Find dominant mood
    String dominantMood = 'neutral';
    int maxCount = 0;
    moodCounts.forEach((mood, count) {
      if (count > maxCount) {
        maxCount = count;
        dominantMood = mood;
      }
    });

    // Calculate variability
    final uniqueMoods = moodCounts.keys.length;
    final variability = uniqueMoods / moods.length;

    return {
      'dominantMood': dominantMood,
      'moodVariability': variability,
      'moodCounts': moodCounts,
      'totalEntries': moods.length,
    };
  }

  /// Get context for AI response
  Future<Map<String, dynamic>> getContextForAI(String uid) async {
    final user = await getUser(uid);
    final conversation = await getOrCreateConversation(uid);
    final recentMessages = await getRecentMessages(conversation.conversationId);
    final patterns = await getEmotionalPatterns(uid);

    return {
      'userName': user?.name ?? 'friend',
      'preferences': user?.preferences.toMap() ?? {},
      'recentMessages': recentMessages.map((m) => <String, dynamic>{
          'text': m.text,
          'sender': m.sender,
          'emotion': m.emotion?.primaryEmotion,
        }).toList(),
      'emotionalPatterns': patterns,
      'detectedLanguageStyle': conversation.detectedLanguageStyle,
    };
  }
}

/// Emotion trend data for detecting dips
class EmotionTrend {
  final int negativeCount;
  final int totalCount;
  final bool hasEmotionDip;
  final String trend; // 'improving', 'declining', 'stable'

  EmotionTrend({
    required this.negativeCount,
    required this.totalCount,
    required this.hasEmotionDip,
    required this.trend,
  });
  
  double get negativeRatio => totalCount > 0 ? negativeCount / totalCount : 0;
}
