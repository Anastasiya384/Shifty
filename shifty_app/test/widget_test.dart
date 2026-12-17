import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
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

    await tester.tap(find.text('Več'));
    await tester.pumpAndSettle();
    expect(find.text('Razpoložljivost'), findsOneWidget);

    await tester.tap(find.byTooltip('Obvestila'));
    await tester.pumpAndSettle();
    expect(find.text('TO-DO'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Obvestila'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Obvestila'), findsOneWidget);

    await tester.tap(find.text('Razpoložljivost'));
    await tester.pumpAndSettle();
    expect(find.text('TO-DO'), findsOneWidget);
    expect(find.text('Razpoložljivost'), findsOneWidget);
  });

  testWidgets('admin More menu actions open a TO-DO page', (tester) async {
    await tester.pumpWidget(_localizedApp(_FakeDashboardRepository()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Več'));
    await tester.pumpAndSettle();

    expect(find.text('Upravljanje'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Tedenska šablona'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Tedenska šablona'));
    await tester.pumpAndSettle();

    expect(find.text('TO-DO'), findsOneWidget);
    expect(find.text('Tedenska šablona'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Odjava'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Odjava'));
    await tester.pumpAndSettle();
    expect(find.text('TO-DO'), findsOneWidget);
  });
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
Widget _localizedApp(DashboardRepository repository) {
  return MaterialApp(
    locale: const Locale('sl'),
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('sl')],
    home: HomeScreen(repository: repository),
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
