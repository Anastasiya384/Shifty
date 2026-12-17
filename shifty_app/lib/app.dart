import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/screens/auth_gate.dart';
import 'features/auth/screens/firebase_setup_screen.dart';
import 'features/auth/services/firebase_authentication_service.dart';

class ShiftyApp extends StatelessWidget {
  const ShiftyApp({super.key});

  static final Future<FirebaseApp> _firebaseInitialization =
      Firebase.initializeApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Shifty',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: FutureBuilder<FirebaseApp>(
        future: _firebaseInitialization,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          if (snapshot.hasError) {
            return FirebaseSetupScreen(error: snapshot.error!);
          }

          return AuthGate(
            authenticationService: FirebaseAuthenticationService(
              FirebaseAuth.instance,
            ),
          );
        },
      ),
    );
  }
}
