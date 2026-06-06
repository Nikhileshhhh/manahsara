import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';

/// Authentication Provider for state management
class AuthProvider extends ChangeNotifier {
  final AuthService _authService = AuthService();
  
  // Configure GoogleSignIn with web client ID for web platform
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    clientId: kIsWeb 
        ? '407471768668-0d8gm7fjnlj8u8rdld0oqmucsp2rfnp8.apps.googleusercontent.com'
        : null,
    scopes: ['email', 'profile'],
  );
  
  UserModel? _user;
  bool _isLoading = false;
  String? _error;

  UserModel? get user => _user;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => _user != null;

  /// Initialize auth state
  Future<void> initialize() async {
    final currentUser = _authService.currentUser;
    if (currentUser != null) {
      _user = await _authService.getUserData(currentUser.uid);
      notifyListeners();
    }
  }

  /// Sign up with email
  Future<bool> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    _setLoading(true);
    _clearError();

    try {
      _user = await _authService.signUpWithEmail(
        email: email,
        password: password,
        name: name,
      );
      _setLoading(false);
      return _user != null;
    } catch (e) {
      _setError(e.toString());
      _setLoading(false);
      return false;
    }
  }

  /// Sign in with email
  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    _setLoading(true);
    _clearError();

    try {
      print('AuthProvider: Attempting sign in with email: $email');
      _user = await _authService.signInWithEmail(
        email: email,
        password: password,
      );
      print('AuthProvider: Sign in result - user: ${_user?.email}');
      _setLoading(false);
      return _user != null;
    } on FirebaseAuthException catch (e) {
      print('AuthProvider: Firebase Auth error: ${e.code} - ${e.message}');
      String errorMessage;
      switch (e.code) {
        case 'user-not-found':
          errorMessage = 'No account found with this email.';
          break;
        case 'wrong-password':
          errorMessage = 'Incorrect password.';
          break;
        case 'invalid-email':
          errorMessage = 'Invalid email address.';
          break;
        case 'user-disabled':
          errorMessage = 'This account has been disabled.';
          break;
        case 'too-many-requests':
          errorMessage = 'Too many attempts. Please try again later.';
          break;
        case 'invalid-credential':
          errorMessage = 'Invalid email or password.';
          break;
        default:
          errorMessage = 'Login failed: ${e.message}';
      }
      _setError(errorMessage);
      _setLoading(false);
      return false;
    } catch (e) {
      print('AuthProvider: Sign in error: $e');
      _setError(e.toString());
      _setLoading(false);
      return false;
    }
  }

  /// Sign in with Google
  Future<bool> signInWithGoogle() async {
    _setLoading(true);
    _clearError();

    try {
      UserCredential userCredential;
      
      // For web, use Firebase Auth's signInWithPopup directly
      // This avoids the deprecated google_sign_in signIn method and People API issues
      if (kIsWeb) {
        final GoogleAuthProvider googleProvider = GoogleAuthProvider();
        googleProvider.addScope('email');
        googleProvider.addScope('profile');
        
        try {
          userCredential = await FirebaseAuth.instance.signInWithPopup(googleProvider);
        } on FirebaseAuthException catch (e) {
          // Handle popup closed by user gracefully
          if (e.code == 'popup-closed-by-user') {
            print('AuthProvider: User closed the Google sign-in popup');
            _setLoading(false);
            return false; // Not an error, just cancelled
          }
          // Handle popup blocked
          if (e.code == 'popup-blocked') {
            _setError('Popup was blocked. Please allow popups for this site.');
            _setLoading(false);
            return false;
          }
          rethrow;
        }
      } else {
        // For mobile platforms, use google_sign_in package
        final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
        
        if (googleUser == null) {
          _setLoading(false);
          return false; // User cancelled
        }

        // Get authentication details
        final GoogleSignInAuthentication googleAuth = await googleUser.authentication;

        // Create Firebase credential
        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        userCredential = await FirebaseAuth.instance.signInWithCredential(credential);
      }
      
      if (userCredential.user != null) {
        // Create or get user data
        _user = await _authService.getUserData(userCredential.user!.uid);
        
        // If user doesn't exist in Firestore, create them
        if (_user == null) {
          _user = await _authService.createUserFromGoogle(
            uid: userCredential.user!.uid,
            email: userCredential.user!.email ?? '',
            name: userCredential.user!.displayName ?? 'User',
          );
        }
      }
      
      _setLoading(false);
      return _user != null;
    } on FirebaseAuthException catch (e) {
      // Handle specific Firebase Auth errors
      if (e.code == 'popup-closed-by-user') {
        _setLoading(false);
        return false; // Silent fail - user just cancelled
      }
      _setError('Sign-in failed: ${e.message}');
      _setLoading(false);
      return false;
    } catch (e) {
      _setError(e.toString());
      _setLoading(false);
      return false;
    }
  }

  /// Sign out
  Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _authService.signOut();
    _user = null;
    notifyListeners();
  }

  /// Update FCM token
  Future<void> updateFcmToken(String token) async {
    await _authService.updateFcmToken(token);
  }

  /// Update preferences
  /// Update preferences
  Future<void> updatePreferences(UserPreferences preferences) async {
    await _authService.updatePreferences(preferences);
    if (_user != null) {
      _user = _user!.copyWith(preferences: preferences);
      notifyListeners();
    }
  }
  
  /// Update user name
  Future<void> updateName(String newName) async {
    if (_user == null) return;
    
    try {
      await _authService.updateUserName(_user!.uid, newName);
      // Update local state
      _user = _user!.copyWith(name: newName);
      notifyListeners();
    } catch (e) {
      _setError(e.toString());
    }
  }

  /// Send password reset email
  Future<bool> sendPasswordReset(String email) async {
    try {
      await _authService.sendPasswordResetEmail(email);
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(String error) {
    _error = error;
    notifyListeners();
  }

  void _clearError() {
    _error = null;
  }
}

