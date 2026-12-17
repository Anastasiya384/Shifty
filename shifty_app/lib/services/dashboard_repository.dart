import '../models/dashboard_data.dart';

/// Defines the database operations needed by the dashboard and calendar.
abstract interface class DashboardRepository {
  /// Returns available local user profiles for the prototype's role picker.
  Future<List<AppUser>> loadUsers();

  /// Loads a user's company, schedules, team and pending requests.
  Future<DashboardData> loadDashboard(AppUser user);

  /// Persists a shift's started state.
  Future<void> setShiftStarted(int shiftId, bool isStarted);
}
