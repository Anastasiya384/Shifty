import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shifty_app/core/theme/app_theme.dart';
import 'package:shifty_app/features/auth/models/auth_user.dart';
import 'package:shifty_app/features/auth/screens/auth_gate.dart';
import 'package:shifty_app/features/auth/services/authentication_service.dart';
import 'package:shifty_app/models/dashboard_data.dart';
import 'package:shifty_app/screens/home_screen.dart';
import 'package:shifty_app/services/dashboard_repository.dart';
import 'package:shifty_app/services/local_dashboard_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('local database seeds and updates records', () async {
    final repository = _createRepository();
    addTearDown(repository.close);

    final users = await repository.loadUsers();
    final adminData = await repository.loadDashboard(users.first);
    final worker = users.singleWhere(
      (user) => user.role == UserRole.worker && user.name == 'Delavec1',
    );
    final workerData = await repository.loadDashboard(worker);
    final todayShift = workerData
        .shiftsOn(DateTime(2026, 12, 17))
        .singleWhere((shift) => shift.employeeId == worker.id);

    expect(adminData.companyName, 'Kavarna1');
    expect(adminData.currentUser.name, 'Administrator1');
    expect(adminData.employees, hasLength(2));
    expect(adminData.shifts, isNotEmpty);
    expect(workerData.monthlyHours(DateTime(2026, 12)), greaterThan(0));

    await repository.setShiftStarted(todayShift.id, true);
    final refreshedData = await repository.loadDashboard(worker);
    expect(
      refreshedData.shifts
          .singleWhere((shift) => shift.id == todayShift.id)
          .isStarted,
      isTrue,
    );
  });

  testWidgets(
    'dashboard reads profile data and calendar changes selected day',
    (tester) async {
      final repository = _FakeDashboardRepository();

      await tester.pumpWidget(_localizedApp(repository));
      await tester.pumpAndSettle();

      expect(find.text('Kavarna1 · Vloga1'), findsOneWidget);
      expect(find.text('Nadzorna plošča'), findsOneWidget);

      await tester.tap(find.text('Urnik'));
      await tester.pump();
      expect(find.byType(CalendarDatePicker), findsOneWidget);

      final calendar = tester.widget<CalendarDatePicker>(
        find.byKey(const ValueKey('shift-calendar')),
      );
      calendar.onDateChanged(DateTime(2026, 12, 18));
      await tester.pump();

      expect(find.text('petek, 18. december 2026'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.textContaining('Prosto mesto'), findsOneWidget);
    },
  );

  testWidgets('More switches to a worker profile from the repository', (
    tester,
  ) async {
    final repository = _FakeDashboardRepository();

    await tester.pumpWidget(_localizedApp(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Več'));
    await tester.pump();
    await tester.tap(find.text('Delavec1'));
    await tester.pumpAndSettle();

    expect(find.text('Zdravo, Delavec1.'), findsOneWidget);
    expect(find.text('Kavarna1 · Vloga2'), findsOneWidget);
  });

  testWidgets('More page signs the user out', (tester) async {
    var signedOut = false;

    await tester.pumpWidget(
      _localizedApp(
        _FakeDashboardRepository(),
        onSignOut: () async => signedOut = true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Več'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('sign-out-button')));
    await tester.pump();

    expect(signedOut, isTrue);
  });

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

/// Creates an isolated in-memory database with repeatable relative demo dates.
LocalDashboardRepository _createRepository() {
  return LocalDashboardRepository(
    factory: databaseFactoryFfi,
    databasePath: inMemoryDatabasePath,
    clock: () => DateTime(2026, 12, 17),
  );
}

/// Wraps the screen in the Slovenian localization used by the app.
Widget _localizedApp(
  DashboardRepository repository, {
  Future<void> Function()? onSignOut,
}) {
  return MaterialApp(
    locale: const Locale('sl'),
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('sl')],
    home: HomeScreen(repository: repository, onSignOut: onSignOut),
  );
}

/// Supplies database-shaped values for deterministic widget rendering tests.
class _FakeDashboardRepository implements DashboardRepository {
  static const _users = [
    AppUser(
      id: 'administrator_1',
      companyId: 'company_1',
      name: 'Administrator1',
      role: UserRole.administrator,
      roleLabel: 'Vloga1',
    ),
    AppUser(
      id: 'worker_1',
      companyId: 'company_1',
      name: 'Delavec1',
      role: UserRole.worker,
      roleLabel: 'Vloga2',
    ),
  ];

  static final _shifts = [
    ShiftRecord(
      id: 1,
      employeeId: 'worker_1',
      employeeName: 'Delavec1',
      title: 'Vloga1',
      startsAt: DateTime(2026, 12, 17, 10),
      endsAt: DateTime(2026, 12, 17, 17),
      isStarted: false,
    ),
    ShiftRecord(
      id: 2,
      employeeId: null,
      employeeName: null,
      title: 'Vloga1',
      startsAt: DateTime(2026, 12, 18, 14),
      endsAt: DateTime(2026, 12, 18, 20),
      isStarted: false,
    ),
  ];

  @override
  Future<List<AppUser>> loadUsers() async => _users;

  @override
  Future<DashboardData> loadDashboard(AppUser user) async {
    return DashboardData(
      companyName: 'Kavarna1',
      currentUser: user,
      employees: _users.where((item) => item.role == UserRole.worker).toList(),
      shifts: _shifts,
      requests: const [],
    );
  }

  @override
  Future<void> setShiftStarted(int shiftId, bool isStarted) async {}
}
