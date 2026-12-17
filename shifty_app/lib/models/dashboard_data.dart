/// Identifies the kind of app account used to choose its home-screen layout.
enum UserRole { administrator, worker }

/// Stores a person and role read from the local database.
class AppUser {
  const AppUser({
    required this.id,
    required this.companyId,
    required this.name,
    required this.role,
    required this.roleLabel,
  });

  final String id;
  final String companyId;
  final String name;
  final UserRole role;
  final String roleLabel;

  factory AppUser.fromMap(Map<String, Object?> row) {
    return AppUser(
      id: row['id']! as String,
      companyId: row['company_id']! as String,
      name: row['name']! as String,
      role: row['role'] == 'administrator'
          ? UserRole.administrator
          : UserRole.worker,
      roleLabel: row['role_label']! as String,
    );
  }
}

/// Stores one scheduled or unassigned shift from the local database.
class ShiftRecord {
  const ShiftRecord({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    required this.isStarted,
    required this.isConfirmed,
  });

  final int id;
  final String? employeeId;
  final String? employeeName;
  final String title;
  final DateTime startsAt;
  final DateTime endsAt;
  final bool isStarted;
  final bool isConfirmed;

  factory ShiftRecord.fromMap(
    Map<String, Object?> row, {
    required String? employeeName,
  }) {
    return ShiftRecord(
      id: row['id']! as int,
      employeeId: row['employee_id'] as String?,
      employeeName: employeeName,
      title: row['title']! as String,
      startsAt: DateTime.parse(row['starts_at']! as String),
      endsAt: DateTime.parse(row['ends_at']! as String),
      isStarted: row['is_started'] == 1,
      isConfirmed: row['is_confirmed'] == 1,
    );
  }
}

/// Contains the visible shifts and next approved shift for one worker's week.
class WorkerScheduleWeek {
  const WorkerScheduleWeek({
    required this.shifts,
    required this.hasSchedule,
    required this.nextConfirmedShift,
  });

  final List<ShiftRecord> shifts;
  final bool hasSchedule;
  final ShiftRecord? nextConfirmedShift;
}

/// Stores one pending action shown on role-specific home screens.
class DashboardRequest {
  const DashboardRequest({
    required this.id,
    required this.title,
    required this.description,
    required this.date,
    required this.status,
  });

  final String id;
  final String title;
  final String description;
  final DateTime date;
  final String status;

  factory DashboardRequest.fromMap(Map<String, Object?> row) {
    return DashboardRequest(
      id: row['id']! as String,
      title: row['title']! as String,
      description: row['description']! as String,
      date: DateTime.parse(row['date']! as String),
      status: row['status']! as String,
    );
  }
}

/// Groups the database records needed to render one account's dashboard.
class DashboardData {
  const DashboardData({
    required this.companyName,
    required this.currentUser,
    required this.employees,
    required this.shifts,
    required this.requests,
  });

  final String companyName;
  final AppUser currentUser;
  final List<AppUser> employees;
  final List<ShiftRecord> shifts;
  final List<DashboardRequest> requests;

  /// Returns shifts for a selected calendar day.
  List<ShiftRecord> shiftsOn(DateTime date) {
    return shifts
        .where(
          (shift) =>
              shift.startsAt.year == date.year &&
              shift.startsAt.month == date.month &&
              shift.startsAt.day == date.day,
        )
        .toList();
  }

  /// Totals this user's scheduled hours for the selected month.
  double monthlyHours(DateTime month) {
    return shifts
        .where(
          (shift) =>
              shift.employeeId == currentUser.id &&
              shift.isConfirmed &&
              shift.startsAt.year == month.year &&
              shift.startsAt.month == month.month,
        )
        .fold(
          0,
          (total, shift) =>
              total + shift.endsAt.difference(shift.startsAt).inMinutes / 60,
        );
  }
}
