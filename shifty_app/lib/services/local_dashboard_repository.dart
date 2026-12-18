import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../models/dashboard_data.dart';
import '../models/weekly_template.dart';
import 'dashboard_repository.dart';

/// Implements dashboard storage with a local SQLite database.
class LocalDashboardRepository implements DashboardRepository {
  LocalDashboardRepository({
    DatabaseFactory? factory,
    this.databasePath,
    DateTime Function()? clock,
  }) : _factory = factory ?? databaseFactory,
       _clock = clock ?? DateTime.now;

  final DatabaseFactory _factory;
  final String? databasePath;
  final DateTime Function() _clock;
  Future<Database>? _openingDatabase;

  /// Opens the database once and creates demo records only on first launch.
  Future<Database> get _database async {
    _openingDatabase ??= _openDatabase();
    return _openingDatabase!;
  }

  Future<Database> _openDatabase() async {
    final location =
        databasePath ?? path.join(await getDatabasesPath(), 'shifty_local.db');
    return _factory.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 4,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _createDatabase,
        onUpgrade: _upgradeDatabase,
      ),
    );
  }

  /// Creates the tables and seeds the first local prototype dataset.
  Future<void> _createDatabase(Database db, int version) async {
    await db.execute('''
      CREATE TABLE companies (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        company_id TEXT NOT NULL,
        name TEXT NOT NULL,
        role TEXT NOT NULL,
        role_label TEXT NOT NULL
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
        is_started INTEGER NOT NULL DEFAULT 0,
        is_confirmed INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE requests (
        id TEXT PRIMARY KEY,
        company_id TEXT NOT NULL,
        employee_id TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT NOT NULL,
        date TEXT NOT NULL,
        status TEXT NOT NULL
      )
    ''');
    await _seedDemoData(db);
    await _createWeeklyTemplateTables(db);
    await _seedWorkRoles(db);
  }

  /// Adds template tables when upgrading an existing version-one database.
  Future<void> _upgradeDatabase(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _createWeeklyTemplateTables(db);
      await _seedWorkRoles(db);
    } else if (oldVersion < 3) {
      await _migrateTemplateRoleCounts(db);
    }
    if (oldVersion < 4) {
      await db.execute('''
        ALTER TABLE shifts
        ADD COLUMN is_confirmed INTEGER NOT NULL DEFAULT 1
      ''');
    }
  }

  /// Creates the company-hours, work-role and reusable-template tables.
  Future<void> _createWeeklyTemplateTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE company_working_hours (
        company_id TEXT NOT NULL,
        weekday INTEGER NOT NULL CHECK (weekday BETWEEN 1 AND 7),
        start_minute INTEGER,
        end_minute INTEGER,
        is_closed INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (company_id, weekday),
        FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE work_roles (
        id TEXT PRIMARY KEY,
        company_id TEXT NOT NULL,
        name TEXT NOT NULL,
        UNIQUE (company_id, name COLLATE NOCASE),
        FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE weekly_templates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_id TEXT NOT NULL,
        name TEXT NOT NULL,
        FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX weekly_templates_unique_name
      ON weekly_templates(company_id, name COLLATE NOCASE)
    ''');
    await db.execute('''
      CREATE TABLE template_shifts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        template_id INTEGER NOT NULL,
        weekday INTEGER NOT NULL CHECK (weekday BETWEEN 1 AND 7),
        start_minute INTEGER NOT NULL CHECK (start_minute BETWEEN 0 AND 1439),
        end_minute INTEGER NOT NULL CHECK (end_minute BETWEEN 0 AND 1439),
        work_role_id TEXT NOT NULL,
        FOREIGN KEY (template_id) REFERENCES weekly_templates(id)
          ON DELETE CASCADE,
        FOREIGN KEY (work_role_id) REFERENCES work_roles(id)
          ON DELETE RESTRICT
      )
    ''');
  }

  /// Expands each saved role count into separate per-worker shift records.
  Future<void> _migrateTemplateRoleCounts(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE template_shifts_v3 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        template_id INTEGER NOT NULL,
        weekday INTEGER NOT NULL CHECK (weekday BETWEEN 1 AND 7),
        start_minute INTEGER NOT NULL CHECK (start_minute BETWEEN 0 AND 1439),
        end_minute INTEGER NOT NULL CHECK (end_minute BETWEEN 0 AND 1439),
        work_role_id TEXT NOT NULL,
        FOREIGN KEY (template_id) REFERENCES weekly_templates(id)
          ON DELETE CASCADE,
        FOREIGN KEY (work_role_id) REFERENCES work_roles(id)
          ON DELETE RESTRICT
      )
    ''');
    final oldRows = await db.rawQuery('''
      SELECT shifts.template_id, shifts.weekday, shifts.start_minute,
             shifts.end_minute, requirements.work_role_id,
             requirements.headcount
      FROM template_shifts AS shifts
      LEFT JOIN template_shift_roles AS requirements
        ON requirements.template_shift_id = shifts.id
      ORDER BY shifts.id, requirements.id
    ''');
    for (final row in oldRows) {
      final roleId = row['work_role_id'] as String?;
      final headcount = row['headcount'] as int?;
      if (roleId == null || headcount == null || headcount < 1) {
        throw StateError(
          'Obstoječa šablona vsebuje izmeno brez veljavne vloge ali števila delavcev.',
        );
      }
      for (var index = 0; index < headcount; index++) {
        await db.insert('template_shifts_v3', {
          'template_id': row['template_id'],
          'weekday': row['weekday'],
          'start_minute': row['start_minute'],
          'end_minute': row['end_minute'],
          'work_role_id': roleId,
        });
      }
    }
    await db.execute('DROP TABLE template_shift_roles');
    await db.execute('DROP TABLE template_shifts');
    await db.execute(
      'ALTER TABLE template_shifts_v3 RENAME TO template_shifts',
    );
  }

  /// Seeds selectable work categories without adding business-hour defaults.
  Future<void> _seedWorkRoles(DatabaseExecutor db) async {
    final companies = await db.query('companies', columns: ['id']);
    for (final company in companies) {
      final companyId = company['id']! as String;
      for (var index = 1; index <= 3; index++) {
        await db.insert('work_roles', {
          'id': 'work_role_$index',
          'company_id': companyId,
          'name': 'Vloga$index',
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }
  }

  /// Inserts the named demo profiles and a rolling set of sample shifts.
  Future<void> _seedDemoData(DatabaseExecutor db) async {
    const companyId = 'company_1';
    await db.insert('companies', {'id': companyId, 'name': 'Kavarna1'});
    await db.insert('users', {
      'id': 'administrator_1',
      'company_id': companyId,
      'name': 'Administrator1',
      'role': 'administrator',
      'role_label': 'Vloga1',
    });
    await db.insert('users', {
      'id': 'worker_1',
      'company_id': companyId,
      'name': 'Delavec1',
      'role': 'worker',
      'role_label': 'Vloga2',
    });
    await db.insert('users', {
      'id': 'worker_2',
      'company_id': companyId,
      'name': 'Delavec2',
      'role': 'worker',
      'role_label': 'Vloga2',
    });
    await _seedShifts(db, companyId);
    await _seedRequests(db, companyId);
  }

  /// Adds database-backed shifts around today so the calendar has real records.
  Future<void> _seedShifts(DatabaseExecutor db, String companyId) async {
    final today = _clock();
    for (var offset = -30; offset <= 30; offset++) {
      final date = DateTime(today.year, today.month, today.day + offset);
      if (date.weekday == DateTime.sunday) continue;

      if (offset == 0 || offset.isEven) {
        await _insertShift(
          db,
          companyId: companyId,
          employeeId: 'worker_1',
          title: 'Vloga1',
          startsAt: DateTime(date.year, date.month, date.day, 10),
          endsAt: DateTime(date.year, date.month, date.day, 17),
        );
      }
      if (date.weekday == DateTime.tuesday ||
          date.weekday == DateTime.thursday ||
          date.weekday == DateTime.saturday) {
        await _insertShift(
          db,
          companyId: companyId,
          employeeId: 'worker_2',
          title: 'Vloga2',
          startsAt: DateTime(date.year, date.month, date.day, 12),
          endsAt: DateTime(date.year, date.month, date.day, 18),
        );
      }
      if (offset % 7 == 1) {
        await _insertShift(
          db,
          companyId: companyId,
          employeeId: null,
          title: 'Vloga1',
          startsAt: DateTime(date.year, date.month, date.day, 14),
          endsAt: DateTime(date.year, date.month, date.day, 20),
        );
      }
    }
  }

  /// Saves one shift record in the local database.
  Future<void> _insertShift(
    DatabaseExecutor db, {
    required String companyId,
    required String? employeeId,
    required String title,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    await db.insert('shifts', {
      'company_id': companyId,
      'employee_id': employeeId,
      'title': title,
      'starts_at': startsAt.toIso8601String(),
      'ends_at': endsAt.toIso8601String(),
      'is_started': 0,
    });
  }

  /// Adds database-backed requests visible to the admin and their owners.
  Future<void> _seedRequests(DatabaseExecutor db, String companyId) async {
    final today = _clock();
    final requests = [
      (
        id: 'request_1',
        employeeId: 'worker_1',
        title: 'Menjava1',
        description:
            'Delavec1 · ${_formatDate(today.add(const Duration(days: 2)))}',
        date: today.add(const Duration(days: 2)),
      ),
      (
        id: 'request_2',
        employeeId: 'worker_1',
        title: 'Odsotnost1',
        description:
            'Delavec1 · ${_formatDate(today.add(const Duration(days: 6)))}',
        date: today.add(const Duration(days: 6)),
      ),
      (
        id: 'request_3',
        employeeId: 'worker_2',
        title: 'Zahteva1',
        description:
            'Delavec2 · ${_formatDate(today.add(const Duration(days: 4)))}',
        date: today.add(const Duration(days: 4)),
      ),
    ];
    for (final request in requests) {
      await db.insert('requests', {
        'id': request.id,
        'company_id': companyId,
        'employee_id': request.employeeId,
        'title': request.title,
        'description': request.description,
        'date': request.date.toIso8601String(),
        'status': 'Čaka na odobritev',
      });
    }
  }

  /// Formats demo request dates when the database is initially seeded.
  String _formatDate(DateTime date) {
    return '${date.day}.${date.month}.';
  }

  @override
  Future<List<AppUser>> loadUsers() async {
    final db = await _database;
    final rows = await db.query(
      'users',
      orderBy: "CASE role WHEN 'administrator' THEN 0 ELSE 1 END, name",
    );
    return rows.map(AppUser.fromMap).toList();
  }

  @override
  Future<DashboardData> loadDashboard(AppUser user) async {
    final db = await _database;
    final companyRows = await db.query(
      'companies',
      where: 'id = ?',
      whereArgs: [user.companyId],
      limit: 1,
    );
    if (companyRows.isEmpty) {
      throw StateError('Za izbrani profil ni najdeno podjetje.');
    }

    final users = await loadUsers();
    final userById = {for (final item in users) item.id: item};
    final shiftRows = await db.query(
      'shifts',
      where: 'company_id = ?',
      whereArgs: [user.companyId],
      orderBy: 'starts_at',
    );
    final shifts = shiftRows.map((row) {
      final employeeId = row['employee_id'] as String?;
      return ShiftRecord.fromMap(
        row,
        employeeName: employeeId == null ? null : userById[employeeId]?.name,
      );
    }).toList();
    final requestRows = await db.query(
      'requests',
      where: user.role == UserRole.administrator
          ? 'company_id = ?'
          : 'company_id = ? AND employee_id = ?',
      whereArgs: user.role == UserRole.administrator
          ? [user.companyId]
          : [user.companyId, user.id],
      orderBy: 'date',
    );

    return DashboardData(
      companyName: companyRows.single['name']! as String,
      currentUser: user,
      employees: users.where((item) => item.role == UserRole.worker).toList(),
      shifts: shifts,
      requests: requestRows.map(DashboardRequest.fromMap).toList(),
    );
  }

  @override
  Future<void> setShiftStarted(int shiftId, bool isStarted) async {
    final db = await _database;
    final updatedRows = await db.update(
      'shifts',
      {'is_started': isStarted ? 1 : 0},
      where: 'id = ?',
      whereArgs: [shiftId],
    );
    if (updatedRows == 0) {
      throw StateError('Izmena za posodobitev ni bila najdena.');
    }
  }

  @override
  Future<WorkerScheduleWeek> loadWorkerScheduleWeek(
    AppUser user,
    DateTime selectedDate,
  ) async {
    if (user.role != UserRole.worker) {
      throw ArgumentError('Tedenski urnik je namenjen delavskemu profilu.');
    }
    final db = await _database;
    final monday = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    ).subtract(Duration(days: selectedDate.weekday - DateTime.monday));
    final sundayExclusive = monday.add(const Duration(days: 7));
    final currentDate = _clock();
    final currentMonday = DateTime(
      currentDate.year,
      currentDate.month,
      currentDate.day,
    ).subtract(Duration(days: currentDate.weekday - DateTime.monday));
    final isPastWeek = monday.isBefore(currentMonday);
    final scheduleRows = await db.rawQuery(
      '''
      SELECT shifts.*, users.name AS employee_name
      FROM shifts
      LEFT JOIN users ON users.id = shifts.employee_id
      WHERE shifts.company_id = ?
        AND shifts.starts_at < ?
        AND shifts.ends_at > ?
      ORDER BY shifts.starts_at, shifts.ends_at, shifts.id
      ''',
      [
        user.companyId,
        sundayExclusive.toIso8601String(),
        monday.toIso8601String(),
      ],
    );
    final allWeekShifts = scheduleRows.map(
      (row) => ShiftRecord.fromMap(
        row,
        employeeName: row['employee_name'] as String?,
      ),
    );
    final visibleShifts = allWeekShifts.where((shift) {
      if (isPastWeek) return shift.employeeId == user.id;
      return shift.employeeId == user.id ||
          (shift.employeeId == null && !shift.isConfirmed);
    }).toList();

    final nextShiftRows = await db.query(
      'shifts',
      where: 'company_id = ? AND employee_id = ? AND is_confirmed = 1 AND ends_at > ?',
      whereArgs: [user.companyId, user.id, currentDate.toIso8601String()],
      orderBy: 'starts_at, ends_at',
      limit: 1,
    );
    final nextShift = nextShiftRows.isEmpty
        ? null
        : ShiftRecord.fromMap(
            nextShiftRows.single,
            employeeName: user.name,
          );
    return WorkerScheduleWeek(
      shifts: visibleShifts,
      hasSchedule: scheduleRows.isNotEmpty,
      nextConfirmedShift: nextShift,
    );
  }

  @override
  Future<void> signUpForShift(AppUser user, int shiftId) async {
    if (user.role != UserRole.worker) {
      throw ArgumentError('Samo delavec se lahko prijavi na izmeno.');
    }
    final db = await _database;
    await db.transaction((transaction) async {
      final users = await transaction.query(
        'users',
        columns: ['role_label'],
        where: 'id = ? AND company_id = ? AND role = ?',
        whereArgs: [user.id, user.companyId, 'worker'],
        limit: 1,
      );
      if (users.isEmpty) {
        throw StateError('Delavski profil ni bil najden.');
      }
      final shifts = await transaction.query(
        'shifts',
        where: 'id = ? AND company_id = ?',
        whereArgs: [shiftId, user.companyId],
        limit: 1,
      );
      if (shifts.isEmpty) {
        throw StateError('Izmena ni bila najdena.');
      }

      final shift = shifts.single;
      final startsAt = DateTime.parse(shift['starts_at']! as String);
      if (shift['employee_id'] != null ||
          shift['is_confirmed'] != 0 ||
          !startsAt.isAfter(_clock())) {
        throw StateError('Izmena ni več na voljo za prijavo.');
      }
      if (shift['title'] != users.single['role_label']) {
        throw StateError('Za izmeno nimate ustrezne delovne vloge.');
      }
      final updatedRows = await transaction.update(
        'shifts',
        {'employee_id': user.id},
        where: '''
          id = ? AND company_id = ? AND employee_id IS NULL
          AND is_confirmed = 0 AND starts_at > ?
        ''',
        whereArgs: [
          shiftId,
          user.companyId,
          _clock().toIso8601String(),
        ],
      );
      if (updatedRows == 0) {
        throw StateError('Izmena ni več na voljo za prijavo.');
      }
    });
  }

  @override
  Future<void> withdrawShiftSignup(AppUser user, int shiftId) async {
    final db = await _database;
    final updatedRows = await db.update(
      'shifts',
      {'employee_id': null},
      where: '''
        id = ? AND company_id = ? AND employee_id = ? AND is_confirmed = 0
      ''',
      whereArgs: [shiftId, user.companyId, user.id],
    );
    if (updatedRows == 0) {
      throw StateError('Prijave ni več mogoče umakniti.');
    }
  }

  @override
  Future<WeeklyTemplateOverview> loadWeeklyTemplateOverview(
    String companyId,
  ) async {
    final db = await _database;
    final hourRows = await db.query(
      'company_working_hours',
      where: 'company_id = ?',
      whereArgs: [companyId],
      orderBy: 'weekday',
    );
    final hoursByDay = {
      for (final row in hourRows)
        row['weekday']! as int: CompanyDayHours(
          weekday: row['weekday']! as int,
          startMinute: row['start_minute'] as int?,
          endMinute: row['end_minute'] as int?,
          isClosed: row['is_closed'] == 1,
        ),
    };
    final companyHours = List.generate(
      7,
      (index) =>
          hoursByDay[index + 1] ??
          CompanyDayHours(
            weekday: index + 1,
            startMinute: null,
            endMinute: null,
            isClosed: false,
          ),
    );
    final roleRows = await db.query(
      'work_roles',
      where: 'company_id = ?',
      whereArgs: [companyId],
      orderBy: 'name',
    );
    final templates = await db.query(
      'weekly_templates',
      where: 'company_id = ?',
      whereArgs: [companyId],
      orderBy: 'name COLLATE NOCASE',
    );
    final loadedTemplates = <WeeklyTemplate>[];
    for (final row in templates) {
      final template = await _loadTemplate(
        db,
        companyId: companyId,
        templateId: row['id']! as int,
      );
      if (template != null) loadedTemplates.add(template);
    }

    return WeeklyTemplateOverview(
      companyHours: companyHours,
      workRoles: roleRows
          .map(
            (row) => WorkRole(
              id: row['id']! as String,
              name: row['name']! as String,
            ),
          )
          .toList(),
      templates: loadedTemplates,
    );
  }

  /// Loads one template with each worker's role and individual shift hours.
  Future<WeeklyTemplate?> _loadTemplate(
    DatabaseExecutor db, {
    required String companyId,
    required int templateId,
  }) async {
    final templateRows = await db.query(
      'weekly_templates',
      where: 'id = ? AND company_id = ?',
      whereArgs: [templateId, companyId],
      limit: 1,
    );
    if (templateRows.isEmpty) return null;

    final shiftRows = await db.rawQuery(
      '''
      SELECT shifts.weekday, shifts.start_minute, shifts.end_minute,
             roles.id AS role_id, roles.name AS role_name
      FROM template_shifts AS shifts
      JOIN work_roles AS roles ON roles.id = shifts.work_role_id
      WHERE shifts.template_id = ?
      ORDER BY shifts.weekday, shifts.start_minute, shifts.end_minute, roles.name
      ''',
      [templateId],
    );
    final shifts = shiftRows
        .map(
          (row) => WeeklyTemplateShift(
            weekday: row['weekday']! as int,
            startMinute: row['start_minute']! as int,
            endMinute: row['end_minute']! as int,
            roleId: row['role_id']! as String,
            roleName: row['role_name']! as String,
          ),
        )
        .toList();
    final templateRow = templateRows.single;
    return WeeklyTemplate(
      id: templateRow['id']! as int,
      name: templateRow['name']! as String,
      shifts: shifts,
    );
  }

  @override
  Future<void> saveCompanyHours(
    String companyId,
    List<CompanyDayHours> openingHours,
  ) async {
    if (openingHours.length != 7 ||
        openingHours.map((day) => day.weekday).toSet().length != 7 ||
        openingHours.any((day) => day.weekday < 1 || day.weekday > 7)) {
      throw ArgumentError('Vnesi natanko en zapis za vsak dan v tednu.');
    }
    for (final day in openingHours) {
      if (day.isClosed) continue;
      final hasStart = day.startMinute != null;
      final hasEnd = day.endMinute != null;
      if (hasStart != hasEnd) {
        throw ArgumentError('Vnesi začetek in konec delovnega časa.');
      }
      if (hasStart &&
          (day.startMinute! < 0 ||
              day.startMinute! >= 24 * 60 ||
              day.endMinute! < 0 ||
              day.endMinute! >= 24 * 60 ||
              day.startMinute == day.endMinute)) {
        throw ArgumentError('Začetek in konec delovnega časa nista veljavna.');
      }
    }

    final db = await _database;
    await db.transaction((transaction) async {
      for (final day in openingHours) {
        await transaction.insert('company_working_hours', {
          'company_id': companyId,
          'weekday': day.weekday,
          'start_minute': day.isClosed ? null : day.startMinute,
          'end_minute': day.isClosed ? null : day.endMinute,
          'is_closed': day.isClosed ? 1 : 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  @override
  Future<int> saveWeeklyTemplate(
    String companyId,
    WeeklyTemplate template,
  ) async {
    final name = template.name.trim();
    if (name.isEmpty) {
      throw ArgumentError('Vnesi ime šablone.');
    }
    if (template.shifts.isEmpty) {
      throw ArgumentError('Šablona mora vsebovati vsaj eno izmeno.');
    }
    final roleIds = template.shifts.map((shift) => shift.roleId).toSet();
    final db = await _database;
    return db.transaction((transaction) async {
      final roleRows = await transaction.query(
        'work_roles',
        columns: ['id'],
        where: 'company_id = ?',
        whereArgs: [companyId],
      );
      final availableRoleIds = roleRows
          .map((row) => row['id']! as String)
          .toSet();
      if (!availableRoleIds.containsAll(roleIds)) {
        throw ArgumentError('Izbrana delovna vloga ne pripada temu podjetju.');
      }

      for (final shift in template.shifts) {
        _validateTemplateShift(shift);
      }

      final duplicateRows = await transaction.query(
        'weekly_templates',
        columns: ['id'],
        where: 'company_id = ? AND name = ? COLLATE NOCASE',
        whereArgs: [companyId, name],
      );
      if (duplicateRows.any((row) => row['id'] != template.id)) {
        throw StateError('Šablona s tem imenom že obstaja.');
      }

      final templateId = template.id == null
          ? await transaction.insert('weekly_templates', {
              'company_id': companyId,
              'name': name,
            })
          : await _updateTemplate(
              transaction,
              companyId: companyId,
              templateId: template.id!,
              name: name,
            );
      await transaction.delete(
        'template_shifts',
        where: 'template_id = ?',
        whereArgs: [templateId],
      );
      for (final shift in template.shifts) {
        await transaction.insert('template_shifts', {
          'template_id': templateId,
          'weekday': shift.weekday,
          'start_minute': shift.startMinute,
          'end_minute': shift.endMinute,
          'work_role_id': shift.roleId,
        });
      }
      return templateId;
    });
  }

  /// Verifies ownership and updates the unique template name.
  Future<int> _updateTemplate(
    DatabaseExecutor transaction, {
    required String companyId,
    required int templateId,
    required String name,
  }) async {
    final updatedRows = await transaction.update(
      'weekly_templates',
      {'name': name},
      where: 'id = ? AND company_id = ?',
      whereArgs: [templateId, companyId],
    );
    if (updatedRows == 0) {
      throw StateError('Šablona ni bila najdena.');
    }
    return templateId;
  }

  /// Rejects invalid times, days and missing roles for an individual shift.
  void _validateTemplateShift(WeeklyTemplateShift shift) {
    if (shift.weekday < 1 || shift.weekday > 7) {
      throw ArgumentError('Izmena mora pripadati dnevu v tednu.');
    }
    if (shift.startMinute < 0 ||
        shift.startMinute >= 24 * 60 ||
        shift.endMinute < 0 ||
        shift.endMinute >= 24 * 60 ||
        shift.startMinute == shift.endMinute) {
      throw ArgumentError('Začetek in konec izmene nista veljavna.');
    }
    if (shift.roleId.isEmpty) {
      throw ArgumentError('Za vsako izmeno izberi delovno vlogo.');
    }
  }

  @override
  Future<void> deleteWeeklyTemplate(String companyId, int templateId) async {
    final db = await _database;
    final deletedRows = await db.delete(
      'weekly_templates',
      where: 'id = ? AND company_id = ?',
      whereArgs: [templateId, companyId],
    );
    if (deletedRows == 0) {
      throw StateError('Šablona ni bila najdena.');
    }
  }

  @override
  Future<int> createScheduleFromTemplate({
    required String companyId,
    required int templateId,
    required DateTime selectedDate,
  }) async {
    final monday = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    ).subtract(Duration(days: selectedDate.weekday - DateTime.monday));
    final sundayExclusive = monday.add(const Duration(days: 7));
    final db = await _database;

    return db.transaction((transaction) async {
      final template = await _loadTemplate(
        transaction,
        companyId: companyId,
        templateId: templateId,
      );
      if (template == null) {
        throw StateError('Šablona ni bila najdena.');
      }
      if (template.shifts.isEmpty) {
        throw StateError('Šablona nima shranjenih izmen.');
      }

      final overlappingShifts = await transaction.rawQuery(
        '''
        SELECT id FROM shifts
        WHERE company_id = ? AND starts_at < ? AND ends_at > ?
        LIMIT 1
        ''',
        [
          companyId,
          sundayExclusive.toIso8601String(),
          monday.toIso8601String(),
        ],
      );
      if (overlappingShifts.isNotEmpty) {
        throw StateError('Izbrani teden že vsebuje izmene.');
      }
      var createdShifts = 0;
      for (final templateShift in template.shifts) {
        final shiftDate = monday.add(
          Duration(days: templateShift.weekday - DateTime.monday),
        );
        final startsAt = DateTime(
          shiftDate.year,
          shiftDate.month,
          shiftDate.day,
          templateShift.startMinute ~/ 60,
          templateShift.startMinute % 60,
        );
        var endsAt = DateTime(
          shiftDate.year,
          shiftDate.month,
          shiftDate.day,
          templateShift.endMinute ~/ 60,
          templateShift.endMinute % 60,
        );
        if (templateShift.endMinute < templateShift.startMinute) {
          endsAt = endsAt.add(const Duration(days: 1));
        }

        await transaction.insert('shifts', {
          'company_id': companyId,
          'employee_id': null,
          'title': templateShift.roleName,
          'starts_at': startsAt.toIso8601String(),
          'ends_at': endsAt.toIso8601String(),
          'is_started': 0,
          'is_confirmed': 0,
        });
        createdShifts++;
      }
      return createdShifts;
    });
  }

  /// Closes the local database when an owner explicitly disposes the repository.
  Future<void> close() async {
    final openingDatabase = _openingDatabase;
    if (openingDatabase != null) {
      await (await openingDatabase).close();
      _openingDatabase = null;
    }
  }
}
