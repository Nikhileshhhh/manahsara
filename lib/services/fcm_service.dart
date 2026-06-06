import 'dart:math';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../config/constants.dart';
import '../models/notification_log_model.dart';

/// Firebase Cloud Messaging service for notifications
class FCMService {
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  
  Function(String)? _onTokenRefresh;
  Function(RemoteMessage)? _onMessageReceived;
  Function(String, Map<String, dynamic>)? _onProactiveReceived;

  /// Initialize FCM
  Future<void> initialize({
    Function(String)? onTokenRefresh,
    Function(RemoteMessage)? onMessageReceived,
    Function(String, Map<String, dynamic>)? onProactiveReceived,
  }) async {
    _onTokenRefresh = onTokenRefresh;
    _onMessageReceived = onMessageReceived;
    _onProactiveReceived = onProactiveReceived;

    // Request permission
    await _requestPermission();

    // Initialize local notifications
    await _initializeLocalNotifications();

    // Get initial token
    final token = await _messaging.getToken();
    if (token != null && _onTokenRefresh != null) {
      _onTokenRefresh!(token);
    }

    // Listen for token refresh
    _messaging.onTokenRefresh.listen((token) {
      if (_onTokenRefresh != null) {
        _onTokenRefresh!(token);
      }
    });

    // Handle foreground messages
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Handle background message tap
    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageOpenedApp);
  }

  /// Request notification permission
  Future<void> _requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      print('FCM: User granted permission');
    } else if (settings.authorizationStatus == AuthorizationStatus.provisional) {
      print('FCM: User granted provisional permission');
    } else {
      print('FCM: User declined permission');
    }
  }

  /// Initialize local notifications
  Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );
  }

  /// Handle foreground message
  void _handleForegroundMessage(RemoteMessage message) {
    if (_onMessageReceived != null) {
      _onMessageReceived!(message);
    }

    // Check if this is a proactive message
    final data = message.data;
    if (data.containsKey('origin') && 
        (data['origin'] == 'proactive' || data['origin'] == 'campaign')) {
      if (_onProactiveReceived != null) {
        _onProactiveReceived!(data['conversationId'] ?? '', data);
      }
    }

    // Show local notification
    _showLocalNotification(
      title: message.notification?.title ?? 'ManahSara',
      body: message.notification?.body ?? '',
      payload: data,
    );
  }

  /// Handle message opened app
  void _handleMessageOpenedApp(RemoteMessage message) {
    if (_onMessageReceived != null) {
      _onMessageReceived!(message);
    }
    
    // Handle proactive message tap - navigate to chat
    final data = message.data;
    if (data.containsKey('conversationId')) {
      // Navigation will be handled by the app
      print('FCM: User tapped proactive notification for conversation ${data['conversationId']}');
    }
  }

  /// Handle notification tap
  void _onNotificationTap(NotificationResponse response) {
    // Navigate to chat screen
    // This would be handled by the app's navigation
    print('FCM: Notification tapped with payload: ${response.payload}');
  }

  /// Show local notification
  Future<void> _showLocalNotification({
    required String title,
    required String body,
    Map<String, dynamic>? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'manahsara_channel',
      'ManahSara Notifications',
      channelDescription: 'Notifications from ManahSara',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
      payload: payload?.toString(),
    );
  }

  /// Send custom notification with specific title and body
  Future<void> sendCustomNotification({
    required String title,
    required String body,
    Map<String, dynamic>? data,
  }) async {
    await _showLocalNotification(
      title: title,
      body: body,
      payload: data,
    );
  }

  /// Send proactive check-in notification (legacy method)
  Future<void> sendProactiveNotification(ProactiveTrigger trigger) async {
    final random = Random();
    String message;
    String title = 'ManahSara 💙';

    switch (trigger) {
      case ProactiveTrigger.morning:
        message = AppConstants.morningGreetings[
            random.nextInt(AppConstants.morningGreetings.length)];
        title = 'Good Morning ☀️';
        break;
      case ProactiveTrigger.evening:
        message = AppConstants.eveningCheckins[
            random.nextInt(AppConstants.eveningCheckins.length)];
        title = 'Evening Check-in 💫';
        break;
      case ProactiveTrigger.inactivity:
        message = AppConstants.inactivityMessages[
            random.nextInt(AppConstants.inactivityMessages.length)];
        break;
      case ProactiveTrigger.moodFollowUp:
        message = AppConstants.moodFollowUpMessages[
            random.nextInt(AppConstants.moodFollowUpMessages.length)];
        break;
      case ProactiveTrigger.emotionDip:
        message = AppConstants.emotionalSupportMessages[
            random.nextInt(AppConstants.emotionalSupportMessages.length)];
        break;
      case ProactiveTrigger.positiveEngagement:
        message = AppConstants.humorMessages[
            random.nextInt(AppConstants.humorMessages.length)];
        title = 'ManahSara 😄';
        break;
      case ProactiveTrigger.randomFriendly:
      case ProactiveTrigger.campaign:
      case ProactiveTrigger.unknown:
        message = AppConstants.casualMessages[
            random.nextInt(AppConstants.casualMessages.length)];
        break;
    }

    await _showLocalNotification(
      title: title,
      body: message,
      payload: {'trigger': trigger.value, 'origin': 'proactive'},
    );
  }

  /// Get current FCM token
  Future<String?> getToken() async {
    return await _messaging.getToken();
  }

  /// Subscribe to topic
  Future<void> subscribeToTopic(String topic) async {
    await _messaging.subscribeToTopic(topic);
  }

  /// Unsubscribe from topic
  Future<void> unsubscribeFromTopic(String topic) async {
    await _messaging.unsubscribeFromTopic(topic);
  }
  
  /// Subscribe to proactive notifications topic
  Future<void> subscribeToProactiveNotifications() async {
    await subscribeToTopic('proactive_all');
  }
  
  /// Unsubscribe from proactive notifications topic
  Future<void> unsubscribeFromProactiveNotifications() async {
    await unsubscribeFromTopic('proactive_all');
  }
}

// Re-export ProactiveTrigger for use in legacy code
// The canonical version is now in notification_log_model.dart
