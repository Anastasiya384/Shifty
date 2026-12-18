import 'package:firebase_auth/firebase_auth.dart';

import '../models/auth_user.dart';
import 'authentication_service.dart';

class FirebaseAuthenticationService implements AuthenticationService {
  FirebaseAuthenticationService(this._firebaseAuth);

  final FirebaseAuth _firebaseAuth;

  @override
  Stream<AuthUser?> get authStateChanges {
    return _firebaseAuth.userChanges().map((user) {
      if (user == null) {
        return null;
      }

      return AuthUser(
        displayName: user.displayName,
        email: user.email,
      );
    });
  }

  @override
  Future<void> createAccount({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = credential.user;

      if (user == null) {
        throw const AuthException(
          'Your account was created, but your profile could not be loaded. '
          'Please sign in again.',
        );
      }

      await user.updateDisplayName(name);
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error));
    }
  }

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    try {
      await _firebaseAuth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error));
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error));
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _firebaseAuth.signOut();
    } on FirebaseAuthException catch (error) {
      throw AuthException(_messageFor(error));
    }
  }

  String _messageFor(FirebaseAuthException error) {
    final details = error.message ?? '';
    if (details.contains('CONFIGURATION_NOT_FOUND')) {
      return 'Firebase Authentication is not set up for this project. '
          'Enable the Email/Password sign-in method in the Firebase console.';
    }
    return _messageForCode(error.code);
  }

  String _messageForCode(String code) {
    switch (code) {
      case 'email-already-in-use':
        return 'An account already exists for this email address.';
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'operation-not-allowed':
        return 'Email and password sign-in is not enabled for this app.';
      case 'weak-password':
        return 'Choose a stronger password and try again.';
      case 'user-disabled':
        return 'This account has been disabled. Contact your administrator.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'The email address or password is incorrect.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'Check your internet connection and try again.';
      default:
        return 'Authentication failed ($code). Please try again.';
    }
  }
}
