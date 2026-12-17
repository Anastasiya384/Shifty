# Shifty app

## Firebase Authentication setup

The app uses Firebase Authentication for email-and-password registration,
sign-in, password reset, and sign-out. The app is connected to the Firebase
project `shifty-54dd2` (`lib/firebase_options.dart` and
`android/app/google-services.json`).

1. In the Firebase Console, open **Authentication** and make sure the
   **Email/Password** sign-in method is enabled.
2. Run `flutter pub get` and start the app with `flutter run`.

After signing in, the app opens the home screen. Users can log out from the
**Več** page. If Firebase cannot initialize, the app shows a setup message
instead.
