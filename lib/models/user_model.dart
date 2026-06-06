import 'package:cloud_firestore/cloud_firestore.dart';

/// User model for ManahSara
class UserModel {
  final String uid;
  final String name;
  final String email;
  final DateTime createdAt;
  final UserPreferences preferences;
  final List<String> fcmTokens; // Multiple device tokens
  final String? avatarUrl;
  final String timezone; // User's local timezone
  final DateTime? lastAppOpen;
  final LastEmotion? lastEmotion;

  UserModel({
    required this.uid,
    required this.name,
    required this.email,
    required this.createdAt,
    required this.preferences,
    this.fcmTokens = const [],
    this.avatarUrl,
    this.timezone = 'Asia/Kolkata',
    this.lastAppOpen,
    this.lastEmotion,
  });

  factory UserModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    
    // Handle fcmTokens migration: single token -> array
    List<String> tokens = [];
    if (data['fcmTokens'] != null) {
      tokens = List<String>.from(data['fcmTokens']);
    } else if (data['fcmToken'] != null) {
      tokens = [data['fcmToken']];
    }
    
    return UserModel(
      uid: doc.id,
      name: data['name'] ?? '',
      email: data['email'] ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      preferences: UserPreferences.fromMap(data['preferences'] ?? {}),
      fcmTokens: tokens,
      avatarUrl: data['avatarUrl'],
      timezone: data['timezone'] ?? 'Asia/Kolkata',
      lastAppOpen: (data['lastAppOpen'] as Timestamp?)?.toDate(),
      lastEmotion: data['lastEmotion'] != null 
          ? LastEmotion.fromMap(data['lastEmotion']) 
          : null,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'email': email,
      'createdAt': Timestamp.fromDate(createdAt),
      'preferences': preferences.toMap(),
      'fcmTokens': fcmTokens,
      'avatarUrl': avatarUrl,
      'timezone': timezone,
      'lastAppOpen': lastAppOpen != null ? Timestamp.fromDate(lastAppOpen!) : null,
      'lastEmotion': lastEmotion?.toMap(),
    };
  }

  UserModel copyWith({
    String? name,
    String? email,
    UserPreferences? preferences,
    List<String>? fcmTokens,
    String? avatarUrl,
    String? timezone,
    DateTime? lastAppOpen,
    LastEmotion? lastEmotion,
  }) {
    return UserModel(
      uid: uid,
      name: name ?? this.name,
      email: email ?? this.email,
      createdAt: createdAt,
      preferences: preferences ?? this.preferences,
      fcmTokens: fcmTokens ?? this.fcmTokens,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      timezone: timezone ?? this.timezone,
      lastAppOpen: lastAppOpen ?? this.lastAppOpen,
      lastEmotion: lastEmotion ?? this.lastEmotion,
    );
  }
}

/// User preferences for customization
class UserPreferences {
  final bool darkMode;
  final bool notificationsEnabled;
  final String preferredTone; // casual, formal, motivational
  final bool humorEnabled;
  final int morningCheckInHour;
  final int eveningCheckInHour;
  
  // Proactive messaging preferences
  final bool allowProactive;
  final int quietHoursStart; // 22 = 10 PM
  final int quietHoursEnd;   // 8 = 8 AM
  final bool humorOptIn;     // Allow humor in proactive messages
  final DateTime? snoozedUntil;
  final bool doNotDisturb;
  final bool lateNightMessagesEnabled; // Override quiet hours

  UserPreferences({
    this.darkMode = false,
    this.notificationsEnabled = true,
    this.preferredTone = 'casual',
    this.humorEnabled = true,
    this.morningCheckInHour = 8,
    this.eveningCheckInHour = 20,
    this.allowProactive = true,
    this.quietHoursStart = 22,
    this.quietHoursEnd = 8,
    this.humorOptIn = true,
    this.snoozedUntil,
    this.doNotDisturb = false,
    this.lateNightMessagesEnabled = false,
  });

  factory UserPreferences.fromMap(Map<String, dynamic> map) {
    return UserPreferences(
      darkMode: map['darkMode'] ?? false,
      notificationsEnabled: map['notificationsEnabled'] ?? true,
      preferredTone: map['preferredTone'] ?? 'casual',
      humorEnabled: map['humorEnabled'] ?? true,
      morningCheckInHour: map['morningCheckInHour'] ?? 8,
      eveningCheckInHour: map['eveningCheckInHour'] ?? 20,
      allowProactive: map['allowProactive'] ?? true,
      quietHoursStart: map['quietHoursStart'] ?? 22,
      quietHoursEnd: map['quietHoursEnd'] ?? 8,
      humorOptIn: map['humorOptIn'] ?? true,
      snoozedUntil: (map['snoozedUntil'] as Timestamp?)?.toDate(),
      doNotDisturb: map['doNotDisturb'] ?? false,
      lateNightMessagesEnabled: map['lateNightMessagesEnabled'] ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'darkMode': darkMode,
      'notificationsEnabled': notificationsEnabled,
      'preferredTone': preferredTone,
      'humorEnabled': humorEnabled,
      'morningCheckInHour': morningCheckInHour,
      'eveningCheckInHour': eveningCheckInHour,
      'allowProactive': allowProactive,
      'quietHoursStart': quietHoursStart,
      'quietHoursEnd': quietHoursEnd,
      'humorOptIn': humorOptIn,
      'snoozedUntil': snoozedUntil != null ? Timestamp.fromDate(snoozedUntil!) : null,
      'doNotDisturb': doNotDisturb,
      'lateNightMessagesEnabled': lateNightMessagesEnabled,
    };
  }

  UserPreferences copyWith({
    bool? darkMode,
    bool? notificationsEnabled,
    String? preferredTone,
    bool? humorEnabled,
    int? morningCheckInHour,
    int? eveningCheckInHour,
    bool? allowProactive,
    int? quietHoursStart,
    int? quietHoursEnd,
    bool? humorOptIn,
    DateTime? snoozedUntil,
    bool? doNotDisturb,
    bool? lateNightMessagesEnabled,
  }) {
    return UserPreferences(
      darkMode: darkMode ?? this.darkMode,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      preferredTone: preferredTone ?? this.preferredTone,
      humorEnabled: humorEnabled ?? this.humorEnabled,
      morningCheckInHour: morningCheckInHour ?? this.morningCheckInHour,
      eveningCheckInHour: eveningCheckInHour ?? this.eveningCheckInHour,
      allowProactive: allowProactive ?? this.allowProactive,
      quietHoursStart: quietHoursStart ?? this.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? this.quietHoursEnd,
      humorOptIn: humorOptIn ?? this.humorOptIn,
      snoozedUntil: snoozedUntil ?? this.snoozedUntil,
      doNotDisturb: doNotDisturb ?? this.doNotDisturb,
      lateNightMessagesEnabled: lateNightMessagesEnabled ?? this.lateNightMessagesEnabled,
    );
  }
  
  /// Check if currently in quiet hours
  bool isInQuietHours(int currentHour) {
    if (lateNightMessagesEnabled) return false;
    
    // Handle wrap-around (e.g., 22:00 to 08:00)
    if (quietHoursStart > quietHoursEnd) {
      return currentHour >= quietHoursStart || currentHour < quietHoursEnd;
    }
    return currentHour >= quietHoursStart && currentHour < quietHoursEnd;
  }
  
  /// Check if proactive messages are currently allowed
  bool canReceiveProactive() {
    if (!allowProactive) return false;
    if (doNotDisturb) return false;
    if (snoozedUntil != null && DateTime.now().isBefore(snoozedUntil!)) {
      return false;
    }
    return true;
  }
}

/// Last detected emotion for the user
class LastEmotion {
  final String value;
  final double confidence;
  final DateTime timestamp;

  LastEmotion({
    required this.value,
    required this.confidence,
    required this.timestamp,
  });

  factory LastEmotion.fromMap(Map<String, dynamic> map) {
    return LastEmotion(
      value: map['value'] ?? 'neutral',
      confidence: (map['confidence'] ?? 0.5).toDouble(),
      timestamp: (map['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'value': value,
      'confidence': confidence,
      'timestamp': Timestamp.fromDate(timestamp),
    };
  }
}
