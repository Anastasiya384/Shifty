import 'package:flutter/material.dart';

import '../models/auth_user.dart';
import '../services/authentication_service.dart';
import 'login_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({
    required this.authenticationService,
    this.homeBuilder,
    super.key,
  });

  final AuthenticationService authenticationService;

  /// Builds the screen shown after sign-in. It receives a sign-out callback.
  /// When omitted, a simple welcome screen with a log out button is shown.
  final Widget Function(BuildContext context, Future<void> Function() signOut)?
  homeBuilder;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthUser?>(
      stream: authenticationService.authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Unable to check your sign-in status.\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = snapshot.data;
        if (user == null) {
          return LoginScreen(authenticationService: authenticationService);
        }

        final builder = homeBuilder;
        if (builder != null) {
          return builder(context, authenticationService.signOut);
        }

        return _AuthenticatedContent(
          user: user,
          authenticationService: authenticationService,
        );
      },
    );
  }
}

class _AuthenticatedContent extends StatefulWidget {
  const _AuthenticatedContent({
    required this.user,
    required this.authenticationService,
  });

  final AuthUser user;
  final AuthenticationService authenticationService;

  @override
  State<_AuthenticatedContent> createState() => _AuthenticatedContentState();
}

class _AuthenticatedContentState extends State<_AuthenticatedContent> {
  bool _isSigningOut = false;

  Future<void> _signOut() async {
    setState(() => _isSigningOut = true);
    try {
      await widget.authenticationService.signOut();
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _isSigningOut = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user.displayName?.trim();
    final greetingName = name == null || name.isEmpty
        ? widget.user.email ?? 'there'
        : name;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Welcome, $greetingName',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    key: const ValueKey('logout-button'),
                    onPressed: _isSigningOut ? null : _signOut,
                    child: _isSigningOut
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Log out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
