import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/screens/auth_gate.dart';
import 'features/auth/screens/firebase_setup_screen.dart';
import 'features/auth/services/firebase_authentication_service.dart';
import 'screens/home_screen.dart';

class ShiftyApp extends StatelessWidget {
  const ShiftyApp({super.key, this.firebaseError});

  /// Set when Firebase could not be initialized at startup.
  final Object? firebaseError;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Shifty',
      debugShowCheckedModeBanner: false,
      locale: const Locale('sl'),
      supportedLocales: const [Locale('sl')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightTheme,
      home: firebaseError != null
          ? FirebaseSetupScreen(error: firebaseError!)
          : AuthGate(
              authenticationService: FirebaseAuthenticationService(
                FirebaseAuth.instance,
              ),
              homeBuilder: (context, signOut) => HomeScreen(onSignOut: signOut),
            ),
    );
  }
}
