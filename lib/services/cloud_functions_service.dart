import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import '../config/env.dart';

/// Service for calling Cloud Functions
/// Provides authenticated HTTP calls to backend endpoints
class CloudFunctionsService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  
  /// Get the base URL for Cloud Functions
  String get _baseUrl {
    final url = Env.cloudFunctionBaseUrl;
    if (url.isEmpty) {
      // Use emulator URL in development
      return 'http://localhost:5001/edumate-d2aea/asia-south1';
    }
    return url;
  }
  
  /// Get authenticated headers with Firebase ID token
  Future<Map<String, String>> _getHeaders() async {
    final user = _auth.currentUser;
    String? idToken;
    
    if (user != null) {
      idToken = await user.getIdToken();
    }
    
    return {
      'Content-Type': 'application/json',
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    };
  }

  /// Send proactive notification to a user
  Future<ProactiveSendResult> sendProactiveNotification({
    required String uid,
    required String text,
    String? title,
    String? trigger,
    String? campaignId,
    String priority = 'normal',
  }) async {
    try {
      final headers = await _getHeaders();
      final body = jsonEncode({
        'uid': uid,
        'text': text,
        'title': title,
        'trigger': trigger,
        'campaignId': campaignId,
        'priority': priority,
      });

      final response = await http.post(
        Uri.parse('$_baseUrl/sendProactiveNotification'),
        headers: headers,
        body: body,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ProactiveSendResult(
          success: true,
          messageId: data['messageId'],
          conversationId: data['conversationId'],
        );
      } else {
        final error = jsonDecode(response.body);
        return ProactiveSendResult(
          success: false,
          error: error['error'] ?? 'Unknown error',
        );
      }
    } catch (e) {
      print('CloudFunctionsService: Error sending proactive: $e');
      return ProactiveSendResult(
        success: false,
        error: e.toString(),
      );
    }
  }

  /// Bridge a campaign notification to chat
  Future<ProactiveSendResult> bridgeCampaignNotification({
    required String uid,
    required String campaignId,
    required String text,
    String? title,
  }) async {
    try {
      final headers = await _getHeaders();
      final body = jsonEncode({
        'uid': uid,
        'campaignId': campaignId,
        'text': text,
        'title': title,
      });

      final response = await http.post(
        Uri.parse('$_baseUrl/bridgeCampaignNotification'),
        headers: headers,
        body: body,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ProactiveSendResult(
          success: true,
          messageId: data['messageId'],
          bridged: true,
        );
      } else {
        final error = jsonDecode(response.body);
        return ProactiveSendResult(
          success: false,
          error: error['error'] ?? 'Unknown error',
        );
      }
    } catch (e) {
      print('CloudFunctionsService: Error bridging campaign: $e');
      return ProactiveSendResult(
        success: false,
        error: e.toString(),
      );
    }
  }

  /// Batch send proactive notifications to multiple users
  Future<List<ProactiveSendResult>> batchSendProactive({
    required List<String> uids,
    required String text,
    String? title,
    String? trigger,
  }) async {
    final results = <ProactiveSendResult>[];
    
    for (final uid in uids) {
      final result = await sendProactiveNotification(
        uid: uid,
        text: text,
        title: title,
        trigger: trigger,
      );
      results.add(result);
      
      // Small delay to avoid overwhelming the server
      await Future.delayed(const Duration(milliseconds: 100));
    }
    
    return results;
  }

  /// Check if Cloud Functions are available
  Future<bool> checkAvailability() async {
    if (Env.cloudFunctionBaseUrl.isEmpty) {
      print('CloudFunctionsService: Cloud Functions URL not configured');
      return false;
    }
    
    try {
      // Simple health check - just verify the endpoint exists
      final response = await http.get(
        Uri.parse('$_baseUrl/sendProactiveNotification'),
      ).timeout(const Duration(seconds: 5));
      
      // 405 Method Not Allowed is expected for GET on POST endpoint
      return response.statusCode == 405 || response.statusCode == 200;
    } catch (e) {
      print('CloudFunctionsService: Health check failed: $e');
      return false;
    }
  }
}

/// Result of sending a proactive notification
class ProactiveSendResult {
  final bool success;
  final String? messageId;
  final String? conversationId;
  final String? error;
  final bool bridged;

  ProactiveSendResult({
    required this.success,
    this.messageId,
    this.conversationId,
    this.error,
    this.bridged = false,
  });

  @override
  String toString() {
    if (success) {
      return 'ProactiveSendResult(success: true, messageId: $messageId)';
    }
    return 'ProactiveSendResult(success: false, error: $error)';
  }
}
