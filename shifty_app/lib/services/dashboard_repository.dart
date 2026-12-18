import '../models/dashboard_data.dart';
import '../models/weekly_template.dart';

/// Defines the database operations needed by the dashboard and calendar.
abstract interface class DashboardRepository {
  /// Returns available local user profiles for the prototype's role picker.
  Future<List<AppUser>> loadUsers();

  /// Loads a user's company, schedules, team and pending requests.
  Future<DashboardData> loadDashboard(AppUser user);

  /// Persists a shift's started state.
  Future<void> setShiftStarted(int shiftId, bool isStarted);

  /// Loads a worker's selected week and their next confirmed shift.
  Future<WorkerScheduleWeek> loadWorkerScheduleWeek(
    AppUser user,
    DateTime selectedDate,
  );

  /// Registers a worker for an unassigned shift matching their work role.
  Future<void> signUpForShift(AppUser user, int shiftId);

  /// Withdraws a worker's signup while the shift is awaiting confirmation.
  Future<void> withdrawShiftSignup(AppUser user, int shiftId);

  /// Loads company hours, job roles and its saved weekly templates.
  Future<WeeklyTemplateOverview> loadWeeklyTemplateOverview(String companyId);

  /// Saves all seven company opening-hour settings.
  Future<void> saveCompanyHours(
    String companyId,
    List<CompanyDayHours> openingHours,
  );

  /// Saves a new named template or updates an existing one.
  Future<int> saveWeeklyTemplate(String companyId, WeeklyTemplate template);

  /// Deletes a template and its shift requirements.
  Future<void> deleteWeeklyTemplate(String companyId, int templateId);

  /// Creates unassigned shifts for the week containing [selectedDate].
  Future<int> createScheduleFromTemplate({
    required String companyId,
    required int templateId,
    required DateTime selectedDate,
  });
}
