import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shifty_app/core/theme/app_theme.dart';
import 'package:shifty_app/features/auth/models/auth_user.dart';
import 'package:shifty_app/features/auth/screens/auth_gate.dart';
import 'package:shifty_app/features/auth/services/authentication_service.dart';

void main() {
  testWidgets('auth state shows the user home and logs out', (tester) async {
    final service = _FakeAuthenticationService();

    await tester.pumpWidget(_app(service));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('login-email')),
      'alex@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'password123',
    );
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Welcome, Alex'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('logout-button')));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    await service.dispose();
  });

  testWidgets('registration validates required fields', (tester) async {
    final service = _FakeAuthenticationService();

    await tester.pumpWidget(_app(service));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('register-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(find.text('Confirm your password.'), findsOneWidget);
    await service.dispose();
  });

  testWidgets('registration rejects weak and mismatched passwords', (
    tester,
  ) async {
    final service = _FakeAuthenticationService();

    await tester.pumpWidget(_app(service));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('register-name')), 'Alex');
    await tester.enterText(
      find.byKey(const ValueKey('register-email')),
      'alex@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('register-password')),
      'short',
    );
    await tester.enterText(
      find.byKey(const ValueKey('register-confirm-password')),
      'different',
    );
    await tester.tap(find.byKey(const ValueKey('register-submit')));
    await tester.pumpAndSettle();

    expect(
      find.text('Use at least 8 characters, including a letter and a number.'),
      findsOneWidget,
    );
    expect(find.text('The passwords do not match.'), findsOneWidget);
    expect(service.accountCreated, isFalse);
    await service.dispose();
  });

  testWidgets('successful registration returns to authenticated home', (
    tester,
  ) async {
    final service = _FakeAuthenticationService();

    await tester.pumpWidget(_app(service));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('register-name')), 'Alex');
    await tester.enterText(
      find.byKey(const ValueKey('register-email')),
      'alex@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('register-password')),
      'password123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('register-confirm-password')),
      'password123',
    );
    await tester.tap(find.byKey(const ValueKey('register-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Welcome, Alex'), findsOneWidget);
    await service.dispose();
  });

  testWidgets('password reset sends the entered email', (tester) async {
    final service = _FakeAuthenticationService();

    await tester.pumpWidget(_app(service));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('reset-email')),
      'alex@example.com',
    );
    await tester.tap(find.byKey(const ValueKey('reset-submit')));
    await tester.pumpAndSettle();

    expect(service.resetEmail, 'alex@example.com');
    expect(
      find.text(
        'If an account exists for this email, a reset link is on its way.',
      ),
      findsOneWidget,
    );
    await service.dispose();
  });

  testWidgets('login displays an authentication error', (tester) async {
    final service = _FakeAuthenticationService()
      ..signInError = const AuthException(
        'The email address or password is incorrect.',
      );

    await tester.pumpWidget(_app(service));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('login-email')),
      'alex@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'password123',
    );
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();

    expect(
      find.text('The email address or password is incorrect.'),
      findsOneWidget,
    );
    await service.dispose();
  });
}

Widget _app(AuthenticationService service) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: AuthGate(authenticationService: service),
  );
}

class _FakeAuthenticationService implements AuthenticationService {
  final StreamController<AuthUser?> _controller =
      StreamController<AuthUser?>.broadcast();
  AuthUser? _currentUser;
  AuthException? signInError;
  String? resetEmail;
  bool accountCreated = false;

  @override
  Stream<AuthUser?> get authStateChanges async* {
    yield _currentUser;
    yield* _controller.stream;
  }

  @override
  Future<void> createAccount({
    required String name,
    required String email,
    required String password,
  }) async {
    accountCreated = true;
    _currentUser = AuthUser(displayName: name, email: email);
    _controller.add(_currentUser);
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    resetEmail = email;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    if (signInError case final error?) {
      throw error;
    }
    _currentUser = const AuthUser(
      displayName: 'Alex',
      email: 'alex@example.com',
    );
    _controller.add(_currentUser);
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }

  Future<void> dispose() => _controller.close();
}
