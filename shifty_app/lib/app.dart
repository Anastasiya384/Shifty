import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/home_screen.dart';

class ShiftyApp extends StatelessWidget {
  const ShiftyApp({super.key});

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
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF9F8F3),
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF45634D),
          onPrimary: Colors.white,
          secondary: Color(0xFFE7EDDF),
          surface: Color(0xFFF9F8F3),
          onSurface: Color(0xFF303B34),
          outline: Color(0xFFE0E2D8),
        ),
        fontFamily: 'Roboto',
      ),
      home: const HomeScreen(),
    );
  }
}
