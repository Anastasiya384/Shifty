/// Stores a company's opening hours for one weekday.
class CompanyDayHours {
  const CompanyDayHours({
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    required this.isClosed,
  });

  final int weekday;
  final int? startMinute;
  final int? endMinute;
  final bool isClosed;
}

/// Stores one selectable work category for shift staffing requirements.
class WorkRole {
  const WorkRole({required this.id, required this.name});

  final String id;
  final String name;
}

/// Stores one worker's role and working hours for one weekday.
class WeeklyTemplateShift {
  const WeeklyTemplateShift({
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    required this.roleId,
    required this.roleName,
  });

  final int weekday;
  final int startMinute;
  final int endMinute;
  final String roleId;
  final String roleName;

  /// Calculates elapsed minutes, treating an earlier end as next-day time.
  int get durationMinutes {
    final minutes = endMinute - startMinute;
    return minutes < 0 ? minutes + 24 * 60 : minutes;
  }
}

/// Stores a named reusable weekly schedule template.
class WeeklyTemplate {
  const WeeklyTemplate({
    required this.id,
    required this.name,
    required this.shifts,
  });

  final int? id;
  final String name;
  final List<WeeklyTemplateShift> shifts;
}

/// Groups company hours, selectable roles and saved templates for the editor.
class WeeklyTemplateOverview {
  const WeeklyTemplateOverview({
    required this.companyHours,
    required this.workRoles,
    required this.templates,
  });

  final List<CompanyDayHours> companyHours;
  final List<WorkRole> workRoles;
  final List<WeeklyTemplate> templates;
}
