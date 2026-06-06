import 'package:cloud_firestore/cloud_firestore.dart';

/// Model for per-user rate limiting
/// Stored in 'rate_limits/{uid}' documents
class RateLimitModel {
  final String uid;
  final DateTime? lastProactiveAt;
  final DateTime? proactiveCountWindowStart;
  final int proactiveCount;
  final DateTime? emotionalSupportWindowStart;
  final int emotionalSupportCount;
  final DateTime? lastCampaignAt;
  final int campaignCount;

  RateLimitModel({
    required this.uid,
    this.lastProactiveAt,
    this.proactiveCountWindowStart,
    this.proactiveCount = 0,
    this.emotionalSupportWindowStart,
    this.emotionalSupportCount = 0,
    this.lastCampaignAt,
    this.campaignCount = 0,
  });

  factory RateLimitModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return RateLimitModel(
      uid: doc.id,
      lastProactiveAt: (data['lastProactiveAt'] as Timestamp?)?.toDate(),
      proactiveCountWindowStart: (data['proactiveCountWindowStart'] as Timestamp?)?.toDate(),
      proactiveCount: data['proactiveCount'] ?? 0,
      emotionalSupportWindowStart: (data['emotionalSupportWindowStart'] as Timestamp?)?.toDate(),
      emotionalSupportCount: data['emotionalSupportCount'] ?? 0,
      lastCampaignAt: (data['lastCampaignAt'] as Timestamp?)?.toDate(),
      campaignCount: data['campaignCount'] ?? 0,
    );
  }
  
  factory RateLimitModel.empty(String uid) {
    return RateLimitModel(uid: uid);
  }

  Map<String, dynamic> toFirestore() {
    return {
      'lastProactiveAt': lastProactiveAt != null 
          ? Timestamp.fromDate(lastProactiveAt!) 
          : null,
      'proactiveCountWindowStart': proactiveCountWindowStart != null 
          ? Timestamp.fromDate(proactiveCountWindowStart!) 
          : null,
      'proactiveCount': proactiveCount,
      'emotionalSupportWindowStart': emotionalSupportWindowStart != null 
          ? Timestamp.fromDate(emotionalSupportWindowStart!) 
          : null,
      'emotionalSupportCount': emotionalSupportCount,
      'lastCampaignAt': lastCampaignAt != null 
          ? Timestamp.fromDate(lastCampaignAt!) 
          : null,
      'campaignCount': campaignCount,
    };
  }

  /// Check if proactive message can be sent (max 1 per 2 days)
  bool canSendProactive({int maxPerTwoDays = 1}) {
    if (lastProactiveAt == null) return true;
    
    final hoursSinceLastProactive = DateTime.now().difference(lastProactiveAt!).inHours;
    return hoursSinceLastProactive >= 48; // 2 days
  }

  /// Check if emotional support message can be sent (max 2 per week)
  bool canSendEmotionalSupport({int maxPerWeek = 2}) {
    // Reset window if it's been more than a week
    if (emotionalSupportWindowStart == null) return true;
    
    final now = DateTime.now();
    final daysSinceWindowStart = now.difference(emotionalSupportWindowStart!).inDays;
    
    // If window has expired, reset and allow
    if (daysSinceWindowStart >= 7) return true;
    
    // Otherwise check count
    return emotionalSupportCount < maxPerWeek;
  }

  /// Get updated model after sending a proactive message
  RateLimitModel afterProactive() {
    final now = DateTime.now();
    return RateLimitModel(
      uid: uid,
      lastProactiveAt: now,
      proactiveCountWindowStart: proactiveCountWindowStart ?? now,
      proactiveCount: proactiveCount + 1,
      emotionalSupportWindowStart: emotionalSupportWindowStart,
      emotionalSupportCount: emotionalSupportCount,
      lastCampaignAt: lastCampaignAt,
      campaignCount: campaignCount,
    );
  }

  /// Get updated model after sending an emotional support message
  RateLimitModel afterEmotionalSupport() {
    final now = DateTime.now();
    final windowStart = emotionalSupportWindowStart;
    final daysSinceWindowStart = windowStart != null 
        ? now.difference(windowStart).inDays 
        : 7;
    
    // Reset window if expired
    if (daysSinceWindowStart >= 7) {
      return RateLimitModel(
        uid: uid,
        lastProactiveAt: now,
        proactiveCountWindowStart: proactiveCountWindowStart ?? now,
        proactiveCount: proactiveCount + 1,
        emotionalSupportWindowStart: now, // New window
        emotionalSupportCount: 1,
        lastCampaignAt: lastCampaignAt,
        campaignCount: campaignCount,
      );
    }
    
    return RateLimitModel(
      uid: uid,
      lastProactiveAt: now,
      proactiveCountWindowStart: proactiveCountWindowStart ?? now,
      proactiveCount: proactiveCount + 1,
      emotionalSupportWindowStart: emotionalSupportWindowStart,
      emotionalSupportCount: emotionalSupportCount + 1,
      lastCampaignAt: lastCampaignAt,
      campaignCount: campaignCount,
    );
  }

  /// Get updated model after sending a campaign message
  RateLimitModel afterCampaign() {
    final now = DateTime.now();
    return RateLimitModel(
      uid: uid,
      lastProactiveAt: now, // Campaigns count against rate limit
      proactiveCountWindowStart: proactiveCountWindowStart ?? now,
      proactiveCount: proactiveCount + 1,
      emotionalSupportWindowStart: emotionalSupportWindowStart,
      emotionalSupportCount: emotionalSupportCount,
      lastCampaignAt: now,
      campaignCount: campaignCount + 1,
    );
  }
}
