import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../models/dashboard_data.dart';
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
      options: OpenDatabaseOptions(version: 1, onCreate: _createDatabase),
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
        is_started INTEGER NOT NULL DEFAULT 0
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

  /// Closes the local database when an owner explicitly disposes the repository.
  Future<void> close() async {
    final openingDatabase = _openingDatabase;
    if (openingDatabase != null) {
      await (await openingDatabase).close();
      _openingDatabase = null;
    }
  }
}
