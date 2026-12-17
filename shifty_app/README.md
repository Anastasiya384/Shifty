# Shifty app

## Firebase Authentication setup

The app uses Firebase Authentication for email-and-password registration,
sign-in, password reset, and sign-out. No Firebase project configuration is
included in this repository.

1. Create a Firebase project and register the Android app with application ID
   `com.shiftyapp.shifty_app`.
2. From this directory, run `flutterfire configure` and select the Firebase
   project and mobile platforms used for development. Follow its instructions
   to install the platform configuration and required Google Services plugin.
   The app initializes Firebase from the native platform configuration.
3. In the Firebase Console, open **Authentication > Sign-in method** and enable
   **Email/Password**.
4. Run `flutter pub get` and start the app.

The login, registration, and password reset screens are not usable until a
Firebase project is configured. The app shows a setup message if Firebase
cannot initialize. Firestore profiles and role/company onboarding are not part
of this phase.
