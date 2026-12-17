import '../models/auth_user.dart';

abstract interface class AuthenticationService {
  Stream<AuthUser?> get authStateChanges;

  Future<void> createAccount({
    required String name,
    required String email,
    required String password,
  });

  Future<void> signIn({
    required String email,
    required String password,
  });

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();
}

class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}
