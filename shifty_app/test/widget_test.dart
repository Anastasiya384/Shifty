import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shifty_app/core/theme/app_theme.dart';
import 'package:shifty_app/features/auth/models/auth_user.dart';
import 'package:shifty_app/features/auth/screens/auth_gate.dart';
import 'package:shifty_app/features/auth/services/authentication_service.dart';
import 'package:path/path.dart' as path;
import 'package:shifty_app/models/dashboard_data.dart';
import 'package:shifty_app/models/weekly_template.dart';
import 'package:shifty_app/screens/home_screen.dart';
import 'package:shifty_app/screens/weekly_template_screen.dart';
import 'package:shifty_app/screens/worker_schedule_screen.dart';
import 'package:shifty_app/services/dashboard_repository.dart';
import 'package:shifty_app/services/local_dashboard_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('version-one database upgrades without losing company data', () async {
    final directory = await Directory.systemTemp.createTemp(
      'shifty_weekly_template_migration_',
    );
    final databasePath = path.join(directory.path, 'legacy.db');
    final legacyDatabase = await databaseFactoryFfi.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE companies (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE shifts (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              company_id TEXT NOT NULL,
              employee_id TEXT,
              title TEXT NOT NULL,
              starts_at TEXT NOT NULL,
              ends_at TEXT NOT NULL,
              is_started INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.insert('companies', {'id': 'company_1', 'name': 'Kavarna1'});
        },
      ),
    );
    await legacyDatabase.close();

    final repository = LocalDashboardRepository(
      factory: databaseFactoryFfi,
      databasePath: databasePath,
      clock: () => DateTime(2026, 12, 17),
    );
    try {
      final overview = await repository.loadWeeklyTemplateOverview('company_1');
      expect(overview.workRoles.map((role) => role.name), [
        'Vloga1',
        'Vloga2',
        'Vloga3',
      ]);
      expect(overview.companyHours, hasLength(7));
    } finally {
      await repository.close();
      await databaseFactoryFfi.deleteDatabase(databasePath);
      await directory.delete();
    }
  });

  test('version-two role counts migrate to individual shifts', () async {
    final directory = await Directory.systemTemp.createTemp(
      'shifty_weekly_template_v2_migration_',
    );
    final databasePath = path.join(directory.path, 'legacy.db');
    final legacyDatabase = await databaseFactoryFfi.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE companies (id TEXT PRIMARY KEY, name TEXT NOT NULL)',
          );
          await db.execute('''
            CREATE TABLE shifts (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              company_id TEXT NOT NULL,
              employee_id TEXT,
              title TEXT NOT NULL,
              starts_at TEXT NOT NULL,
              ends_at TEXT NOT NULL,
              is_started INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE work_roles (
              id TEXT PRIMARY KEY,
              company_id TEXT NOT NULL,
              name TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE weekly_templates (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              company_id TEXT NOT NULL,
              name TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE template_shifts (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              template_id INTEGER NOT NULL,
              weekday INTEGER NOT NULL,
              start_minute INTEGER NOT NULL,
              end_minute INTEGER NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE template_shift_roles (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              template_shift_id INTEGER NOT NULL,
              work_role_id TEXT NOT NULL,
              headcount INTEGER NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE company_working_hours (
              company_id TEXT NOT NULL,
              weekday INTEGER NOT NULL,
              start_minute INTEGER,
              end_minute INTEGER,
              is_closed INTEGER NOT NULL DEFAULT 0,
              PRIMARY KEY (company_id, weekday)
            )
          ''');
          await db.insert('companies', {'id': 'company_1', 'name': 'Kavarna1'});
          await db.insert('work_roles', {
            'id': 'work_role_1',
            'company_id': 'company_1',
            'name': 'Vloga1',
          });
          await db.insert('weekly_templates', {
            'id': 1,
            'company_id': 'company_1',
            'name': 'Stara šablona',
          });
          await db.insert('template_shifts', {
            'id': 1,
            'template_id': 1,
            'weekday': DateTime.monday,
            'start_minute': 9 * 60,
            'end_minute': 14 * 60,
          });
          await db.insert('template_shift_roles', {
            'template_shift_id': 1,
            'work_role_id': 'work_role_1',
            'headcount': 2,
          });
        },
      ),
    );
    await legacyDatabase.close();

    final repository = LocalDashboardRepository(
      factory: databaseFactoryFfi,
      databasePath: databasePath,
    );
    try {
      final overview = await repository.loadWeeklyTemplateOverview('company_1');
      final migratedShifts = overview.templates.single.shifts;
      expect(migratedShifts, hasLength(2));
      expect(
        migratedShifts.map(
          (shift) => (shift.roleId, shift.startMinute, shift.endMinute),
        ),
        everyElement(('work_role_1', 9 * 60, 14 * 60)),
      );
    } finally {
      await repository.close();
      await databaseFactoryFfi.deleteDatabase(databasePath);
      await directory.delete();
    }
  });

  test('weekly templates persist and create unassigned shifts once', () async {
    final repository = _createRepository();
    addTearDown(repository.close);
    final overview = await repository.loadWeeklyTemplateOverview('company_1');
    final role = overview.workRoles.first;

    expect(overview.companyHours, hasLength(7));
    expect(
      overview.companyHours.every(
        (day) =>
            !day.isClosed && day.startMinute == null && day.endMinute == null,
      ),
      isTrue,
    );
    expect(overview.workRoles.map((item) => item.name), [
      'Vloga1',
      'Vloga2',
      'Vloga3',
    ]);

    await repository.saveCompanyHours('company_1', [
      CompanyDayHours(
        weekday: 1,
        startMinute: 22 * 60,
        endMinute: 3 * 60,
        isClosed: false,
      ),
      for (var weekday = 2; weekday <= 7; weekday++)
        CompanyDayHours(
          weekday: weekday,
          startMinute: null,
          endMinute: null,
          isClosed: false,
        ),
    ]);
    final templateId = await repository.saveWeeklyTemplate(
      'company_1',
      WeeklyTemplate(
        id: null,
        name: 'Nočni teden',
        shifts: [
          WeeklyTemplateShift(
            weekday: DateTime.monday,
            startMinute: 9 * 60,
            endMinute: 14 * 60,
            roleId: role.id,
            roleName: role.name,
          ),
          WeeklyTemplateShift(
            weekday: DateTime.monday,
            startMinute: 9 * 60,
            endMinute: 18 * 60,
            roleId: role.id,
            roleName: role.name,
          ),
          WeeklyTemplateShift(
            weekday: DateTime.monday,
            startMinute: 18 * 60,
            endMinute: 21 * 60,
            roleId: role.id,
            roleName: role.name,
          ),
          WeeklyTemplateShift(
            weekday: DateTime.tuesday,
            startMinute: 22 * 60,
            endMinute: 3 * 60,
            roleId: role.id,
            roleName: role.name,
          ),
        ],
      ),
    );

    final refreshedOverview = await repository.loadWeeklyTemplateOverview(
      'company_1',
    );
    expect(refreshedOverview.companyHours.first.startMinute, 22 * 60);
    expect(refreshedOverview.companyHours.first.endMinute, 3 * 60);
    expect(refreshedOverview.templates.single.name, 'Nočni teden');
    expect(
      refreshedOverview.templates.single.shifts
          .map((shift) => shift.durationMinutes)
          .toList(),
      [5 * 60, 9 * 60, 3 * 60, 5 * 60],
    );
    await expectLater(
      repository.saveWeeklyTemplate(
        'company_1',
        WeeklyTemplate(
          id: null,
          name: 'nočni teden',
          shifts: [
            WeeklyTemplateShift(
              weekday: DateTime.monday,
              startMinute: 8 * 60,
              endMinute: 16 * 60,
              roleId: role.id,
              roleName: role.name,
            ),
          ],
        ),
      ),
      throwsA(isA<StateError>()),
    );

    final monday = DateTime(2027, 3, 8);
    final count = await repository.createScheduleFromTemplate(
      companyId: 'company_1',
      templateId: templateId,
      selectedDate: monday,
    );
    expect(count, 4);

    final administrator = (await repository.loadUsers()).first;
    final generatedShifts = (await repository.loadDashboard(administrator))
        .shifts
        .where(
          (shift) =>
              !shift.startsAt.isBefore(monday) &&
              shift.startsAt.isBefore(monday.add(const Duration(days: 7))),
        )
        .toList();
    expect(generatedShifts, hasLength(4));
    expect(generatedShifts.every((shift) => shift.employeeId == null), isTrue);
    expect(
      generatedShifts.map((shift) => (shift.startsAt, shift.endsAt)).toSet(),
      {
        (DateTime(2027, 3, 8, 9), DateTime(2027, 3, 8, 14)),
        (DateTime(2027, 3, 8, 9), DateTime(2027, 3, 8, 18)),
        (DateTime(2027, 3, 8, 18), DateTime(2027, 3, 8, 21)),
        (DateTime(2027, 3, 9, 22), DateTime(2027, 3, 10, 3)),
      },
    );

    await expectLater(
      repository.createScheduleFromTemplate(
        companyId: 'company_1',
        templateId: templateId,
        selectedDate: monday,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test(
    'workers can sign up for matching shifts and withdraw before approval',
    () async {
      final repository = _createRepository();
      addTearDown(repository.close);
      final overview = await repository.loadWeeklyTemplateOverview('company_1');
      final worker = (await repository.loadUsers()).singleWhere(
        (user) => user.name == 'Delavec1',
      );
      final roleOne = overview.workRoles.singleWhere(
        (role) => role.name == 'Vloga1',
      );
      final roleTwo = overview.workRoles.singleWhere(
        (role) => role.name == 'Vloga2',
      );
      final templateId = await repository.saveWeeklyTemplate(
        'company_1',
        WeeklyTemplate(
          id: null,
          name: 'Prijave delavcev',
          shifts: [
            WeeklyTemplateShift(
              weekday: DateTime.monday,
              startMinute: 9 * 60,
              endMinute: 14 * 60,
              roleId: roleOne.id,
              roleName: roleOne.name,
            ),
            WeeklyTemplateShift(
              weekday: DateTime.monday,
              startMinute: 10 * 60,
              endMinute: 16 * 60,
              roleId: roleTwo.id,
              roleName: roleTwo.name,
            ),
          ],
        ),
      );
      final weekDate = DateTime(2027, 3, 8);
      await repository.createScheduleFromTemplate(
        companyId: 'company_1',
        templateId: templateId,
        selectedDate: weekDate,
      );

      final week = await repository.loadWorkerScheduleWeek(worker, weekDate);
      expect(week.hasSchedule, isTrue);
      expect(week.shifts, hasLength(2));
      expect(week.nextConfirmedShift, isNotNull);
      final wrongRoleShift = week.shifts.singleWhere(
        (shift) => shift.title == roleOne.name,
      );
      final matchingShift = week.shifts.singleWhere(
        (shift) => shift.title == roleTwo.name,
      );
      await expectLater(
        repository.signUpForShift(worker, wrongRoleShift.id),
        throwsA(isA<StateError>()),
      );

      await repository.signUpForShift(worker, matchingShift.id);
      var refreshedWeek = await repository.loadWorkerScheduleWeek(
        worker,
        weekDate,
      );
      final signup = refreshedWeek.shifts.singleWhere(
        (shift) => shift.id == matchingShift.id,
      );
      expect(signup.employeeId, worker.id);
      expect(signup.isConfirmed, isFalse);

      await repository.withdrawShiftSignup(worker, matchingShift.id);
      refreshedWeek = await repository.loadWorkerScheduleWeek(worker, weekDate);
      expect(
        refreshedWeek.shifts
            .singleWhere((shift) => shift.id == matchingShift.id)
            .employeeId,
        isNull,
      );
      expect(
        (await repository.loadWorkerScheduleWeek(
          worker,
          DateTime(2026, 12, 7),
        )).shifts.every((shift) => shift.employeeId == worker.id),
        isTrue,
      );
      expect(
        (await repository.loadWorkerScheduleWeek(
          worker,
          DateTime(2029, 1, 1),
        )).hasSchedule,
        isFalse,
      );
    },
  );

  testWidgets('worker schedule supports week browsing and pending signup', (
    tester,
  ) async {
    final repository = _FakeDashboardRepository()
      ..workerWeekHasSchedule = true
      ..workerWeekShifts = [
        ShiftRecord(
          id: 21,
          employeeId: null,
          employeeName: null,
          title: 'Vloga1',
          startsAt: DateTime(2026, 12, 15, 9),
          endsAt: DateTime(2026, 12, 15, 14),
          isStarted: false,
          isConfirmed: false,
        ),
        ShiftRecord(
          id: 22,
          employeeId: null,
          employeeName: null,
          title: 'Vloga2',
          startsAt: DateTime(2026, 12, 18, 9),
          endsAt: DateTime(2026, 12, 18, 14),
          isStarted: false,
          isConfirmed: false,
        ),
      ]
      ..workerNextConfirmedShift = ShiftRecord(
        id: 23,
        employeeId: 'worker_1',
        employeeName: 'Delavec1',
        title: 'Vloga2',
        startsAt: DateTime(2026, 12, 17, 12),
        endsAt: DateTime(2026, 12, 17, 20),
        isStarted: false,
        isConfirmed: true,
      );
    final worker = (await repository.loadUsers()).last;
    final now = DateTime(2026, 12, 17, 14, 22);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WorkerScheduleScreen(
            repository: repository,
            user: worker,
            companyName: 'Kavarna1',
            clock: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Moj urnik'), findsOneWidget);
    expect(find.text('TRENUTNI TEDEN'), findsOneWidget);
    expect(find.text('Trenutna potrjena izmena'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Vloga ne ustreza'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Vloga ne ustreza'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Prijavi se na izmeno'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Prijavi se na izmeno'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Vaša izbira je zabeležena. Končni urnik mora potrditi vodja urnikov.',
      ),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.text('Umakni prijavo'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Umakni prijavo'));
    await tester.pumpAndSettle();
    expect(find.text('Prijava je bila umaknjena.'), findsOneWidget);
  });

  testWidgets('worker sees no-plan notice and can return to today', (
    tester,
  ) async {
    final repository = _FakeDashboardRepository();
    final worker = (await repository.loadUsers()).last;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WorkerScheduleScreen(
            repository: repository,
            user: worker,
            companyName: 'Kavarna1',
            clock: () => DateTime(2026, 12, 17, 14),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Ni še načrta dela za izbrano časovno obdobje.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Naslednji teden'));
    await tester.pumpAndSettle();
    expect(
      find.text('Ni še načrta dela za izbrano časovno obdobje.'),
      findsOneWidget,
    );
    expect(find.text('Vrni se na danes'), findsOneWidget);
  });

  testWidgets('weekly template screens save hours and a named shift', (
    tester,
  ) async {
    final repository = _FakeDashboardRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: WeeklyTemplateScreen(
          repository: repository,
          companyId: 'company_1',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Uredi delovni čas podjetja'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.scrollUntilVisible(
      find.text('Shrani delovni čas'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Shrani delovni čas'));
    await tester.pumpAndSettle();
    expect(find.text('Zaprto'), findsOneWidget);

    await tester.tap(find.byTooltip('Dodaj šablono'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Shrani šablono'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Shrani šablono'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Šablone ni bilo mogoče ustvariti. Šablona mora biti poimenovana.',
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('weekly-template-name')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.byKey(const ValueKey('weekly-template-name')),
      'Običajen teden',
    );
    await tester.scrollUntilVisible(
      find.byTooltip('Dodaj izmeno').first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byTooltip('Dodaj izmeno').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byType(DropdownButtonFormField<String>).first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vloga1').last);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Shrani šablono'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Shrani šablono'));
    await tester.pumpAndSettle();
    expect(find.text('Običajen teden'), findsOneWidget);
    expect(find.textContaining('Vloga1 · 09:00–17:00'), findsOneWidget);

    repository.scheduleCreationError = StateError(
      'Izbrani teden že vsebuje izmene.',
    );
    await tester.scrollUntilVisible(
      find.text('Ustvari urnik za izbrani teden'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Ustvari urnik za izbrani teden'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ustvari urnik za izbrani teden'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Urnika ni bilo mogoče ustvariti. Izbrani teden že vsebuje izmene.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Bad state'), findsNothing);
  });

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

    await tester.tap(find.text('Moj urnik'));
    await tester.pumpAndSettle();
    expect(
      find.text('Ni še načrta dela za izbrano časovno obdobje.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Domov'));
    await tester.pumpAndSettle();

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

  testWidgets('admin More opens the weekly template manager', (tester) async {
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

    expect(find.text('Tedenska šablona'), findsOneWidget);
    expect(find.text('Uredi delovni čas podjetja'), findsOneWidget);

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
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('sign-out-button')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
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
  final List<CompanyDayHours> _companyHours = [
    for (var weekday = 1; weekday <= 7; weekday++)
      CompanyDayHours(
        weekday: weekday,
        startMinute: null,
        endMinute: null,
        isClosed: false,
      ),
  ];
  final List<WorkRole> _workRoles = const [
    WorkRole(id: 'work_role_1', name: 'Vloga1'),
    WorkRole(id: 'work_role_2', name: 'Vloga2'),
    WorkRole(id: 'work_role_3', name: 'Vloga3'),
  ];
  final List<WeeklyTemplate> _templates = [];
  int _nextTemplateId = 1;
  Object? scheduleCreationError;
  bool workerWeekHasSchedule = false;
  List<ShiftRecord> workerWeekShifts = [];
  ShiftRecord? workerNextConfirmedShift;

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
      isConfirmed: true,
    ),
    ShiftRecord(
      id: 2,
      employeeId: null,
      employeeName: null,
      title: 'Vloga1',
      startsAt: DateTime(2026, 12, 18, 14),
      endsAt: DateTime(2026, 12, 18, 20),
      isStarted: false,
      isConfirmed: true,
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

  @override
  Future<WorkerScheduleWeek> loadWorkerScheduleWeek(
    AppUser user,
    DateTime selectedDate,
  ) async {
    return WorkerScheduleWeek(
      shifts: List.of(workerWeekShifts),
      hasSchedule: workerWeekHasSchedule,
      nextConfirmedShift: workerNextConfirmedShift,
    );
  }

  @override
  Future<void> signUpForShift(AppUser user, int shiftId) async {
    _updateWorkerShift(shiftId, user.id);
  }

  @override
  Future<void> withdrawShiftSignup(AppUser user, int shiftId) async {
    _updateWorkerShift(shiftId, null);
  }

  void _updateWorkerShift(int shiftId, String? employeeId) {
    final index = workerWeekShifts.indexWhere((shift) => shift.id == shiftId);
    if (index == -1) throw StateError('Izmena ni bila najdena.');
    final shift = workerWeekShifts[index];
    workerWeekShifts[index] = ShiftRecord(
      id: shift.id,
      employeeId: employeeId,
      employeeName: employeeId == null ? null : 'Delavec1',
      title: shift.title,
      startsAt: shift.startsAt,
      endsAt: shift.endsAt,
      isStarted: shift.isStarted,
      isConfirmed: shift.isConfirmed,
    );
  }

  @override
  Future<WeeklyTemplateOverview> loadWeeklyTemplateOverview(
    String companyId,
  ) async {
    return WeeklyTemplateOverview(
      companyHours: List.of(_companyHours),
      workRoles: _workRoles,
      templates: List.of(_templates),
    );
  }

  @override
  Future<void> saveCompanyHours(
    String companyId,
    List<CompanyDayHours> openingHours,
  ) async {
    _companyHours
      ..clear()
      ..addAll(openingHours);
  }

  @override
  Future<int> saveWeeklyTemplate(
    String companyId,
    WeeklyTemplate template,
  ) async {
    final id = template.id ?? _nextTemplateId++;
    final index = _templates.indexWhere((item) => item.id == id);
    final savedTemplate = WeeklyTemplate(
      id: id,
      name: template.name.trim(),
      shifts: template.shifts,
    );
    if (index == -1) {
      _templates.add(savedTemplate);
    } else {
      _templates[index] = savedTemplate;
    }
    return id;
  }

  @override
  Future<void> deleteWeeklyTemplate(String companyId, int templateId) async {
    _templates.removeWhere((template) => template.id == templateId);
  }

  @override
  Future<int> createScheduleFromTemplate({
    required String companyId,
    required int templateId,
    required DateTime selectedDate,
  }) async {
    final error = scheduleCreationError;
    if (error != null) throw error;
    return 0;
  }
}
