import 'package:flutter/material.dart';

import '../models/dashboard_data.dart';
import '../services/dashboard_repository.dart';
import '../services/local_dashboard_repository.dart';
import 'weekly_template_screen.dart';
import 'worker_schedule_screen.dart';

/// Loads dashboard data from the repository and routes between app sections.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.repository, this.onSignOut});

  /// Allows tests or a future cloud repository to provide another data source.
  final DashboardRepository? repository;

  /// Signs the user out; shows a log out button on the More page when set.
  final Future<void> Function()? onSignOut;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final DashboardRepository _repository =
      widget.repository ?? LocalDashboardRepository();

  List<AppUser> _users = [];
  AppUser? _currentUser;
  DashboardData? _data;
  DateTime _selectedDate = DateTime.now();
  Object? _error;
  bool _isLoading = true;
  bool _isEmpty = false;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  /// Loads available local profiles and then opens the first dashboard.
  Future<void> _loadUsers() async {
    setState(() {
      _isLoading = true;
      _isEmpty = false;
      _error = null;
    });
    try {
      final users = await _repository.loadUsers();
      if (!mounted) return;
      if (users.isEmpty) {
        setState(() {
          _users = users;
          _currentUser = null;
          _data = null;
          _isLoading = false;
          _isEmpty = true;
        });
        return;
      }

      setState(() {
        _users = users;
        _currentUser = users.first;
      });
      await _loadDashboard(users.first);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _isLoading = false;
      });
    }
  }

  /// Loads the selected profile's company, shifts and requests.
  Future<void> _loadDashboard(AppUser user) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await _repository.loadDashboard(user);
      if (!mounted) return;
      setState(() {
        _currentUser = user;
        _data = data;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _isLoading = false;
      });
    }
  }

  /// Changes the active account and returns navigation to its home tab.
  Future<void> _selectUser(AppUser user) async {
    setState(() {
      _currentUser = user;
      _selectedIndex = 0;
    });
    await _loadDashboard(user);
  }

  /// Persists clock-in state before refreshing the database-backed view.
  Future<void> _toggleShift(ShiftRecord shift) async {
    try {
      await _repository.setShiftStarted(shift.id, !shift.isStarted);
      final user = _currentUser;
      if (user != null) await _loadDashboard(user);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  /// Returns the navigation destinations for the account stored in the database.
  List<_NavigationItem> _navigationItems(UserRole role) {
    if (role == UserRole.administrator) {
      return const [
        _NavigationItem('Nadzor', Icons.grid_view_rounded),
        _NavigationItem('Urnik', Icons.calendar_month_outlined),
        _NavigationItem('Zaposleni', Icons.groups_outlined),
        _NavigationItem('Več', Icons.more_horiz),
      ];
    }
    return const [
      _NavigationItem('Domov', Icons.home_outlined),
      _NavigationItem('Moj urnik', Icons.calendar_month_outlined),
      _NavigationItem('Menjave', Icons.swap_horiz),
      _NavigationItem('Več', Icons.more_horiz),
    ];
  }

  /// Builds the active tab from the current database snapshot.
  Widget _buildSelectedPage(DashboardData data) {
    final user = data.currentUser;
    final items = _navigationItems(user.role);
    if (_selectedIndex == 0) {
      return user.role == UserRole.administrator
          ? _AdminHome(
              data: data,
              selectedDate: _selectedDate,
              onDateSelected: _selectDate,
              onOpenCalendar: () => _selectTab(1),
            )
          : _WorkerHome(
              data: data,
              selectedDate: _selectedDate,
              onDateSelected: _selectDate,
              onToggleShift: _toggleShift,
            );
    }

    final destination = items[_selectedIndex].label;
    if (destination == 'Več') {
      return _MorePage(
        users: _users,
        currentUser: user,
        companyName: data.companyName,
        onUserSelected: _selectUser,
        onSignOut: widget.onSignOut,
        onOpenWeeklyTemplate: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => WeeklyTemplateScreen(
                repository: _repository,
                companyId: user.companyId,
              ),
            ),
          );
        },
      );
    }
    if (destination == 'Moj urnik') {
      return WorkerScheduleScreen(
        repository: _repository,
        user: user,
        companyName: data.companyName,
      );
    }
    if (destination == 'Urnik') {
      return _CalendarPage(
        data: data,
        selectedDate: _selectedDate,
        onDateSelected: _selectDate,
        onToggleShift: _toggleShift,
      );
    }
    if (destination == 'Zaposleni') {
      return _EmployeesPage(data: data);
    }
    return _RequestsPage(data: data);
  }

  /// Stores a calendar selection so all dashboard schedule views stay in sync.
  void _selectDate(DateTime date) {
    setState(() => _selectedDate = date);
  }

  /// Changes the visible bottom-navigation destination.
  void _selectTab(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final user = _currentUser;
    return Scaffold(
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? _ErrorState(error: _error!, onRetry: _loadUsers)
            : _isEmpty || data == null || user == null
            ? const _EmptyState()
            : _buildSelectedPage(data),
      ),
      bottomNavigationBar: data == null || _isLoading
          ? null
          : _BottomNavigation(
              items: _navigationItems(user!.role),
              selectedIndex: _selectedIndex,
              onSelected: _selectTab,
            ),
    );
  }
}

/// Holds one translated navigation label and its icon.
class _NavigationItem {
  const _NavigationItem(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Recreates the admin overview using the selected local database records.
class _AdminHome extends StatelessWidget {
  const _AdminHome({
    required this.data,
    required this.selectedDate,
    required this.onDateSelected,
    required this.onOpenCalendar,
  });

  final DashboardData data;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final selectedShifts = data.shiftsOn(selectedDate);
    final unassignedCount = selectedShifts
        .where((shift) => shift.employeeId == null)
        .length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: [
        _BrandHeader(companyName: data.companyName, user: data.currentUser),
        const SizedBox(height: 28),
        Text('Nadzorna plošča', style: _titleStyle),
        const SizedBox(height: 4),
        Text(_formatLongDate(selectedDate), style: _mutedStyle),
        const SizedBox(height: 26),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                value: '${data.employees.length}',
                label: 'Zaposleni',
                background: const Color(0xFFE8EDDF),
                foreground: const Color(0xFF45634D),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MetricCard(
                value: '$unassignedCount',
                label: 'Proste izmene',
                background: const Color(0xFFF7E9DC),
                foreground: const Color(0xFF94613D),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _WeekCard(
          data: data,
          selectedDate: selectedDate,
          onDateSelected: onDateSelected,
          onOpenCalendar: onOpenCalendar,
        ),
        const SizedBox(height: 26),
        Text('Čaka na tvojo odločitev', style: _sectionTitleStyle),
        const SizedBox(height: 12),
        if (data.requests.isEmpty)
          const _EmptyCard(message: 'Trenutno ni čakajočih zahtev.')
        else
          ...data.requests.map(
            (request) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PendingItem(request: request),
            ),
          ),
        const SizedBox(height: 10),
        _PrimaryButton(
          label: 'Odpri urnik',
          icon: Icons.calendar_month_outlined,
          onPressed: onOpenCalendar,
        ),
      ],
    );
  }
}

/// Shows the selected week's dates and lets the user open its full calendar.
class _WeekCard extends StatelessWidget {
  const _WeekCard({
    required this.data,
    required this.selectedDate,
    required this.onDateSelected,
    required this.onOpenCalendar,
  });

  final DashboardData data;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final firstDay = selectedDate.subtract(
      Duration(days: selectedDate.weekday - DateTime.monday),
    );
    final lastDay = firstDay.add(const Duration(days: 6));
    return _OutlinedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Ta teden', style: _sectionTitleStyle),
              TextButton.icon(
                onPressed: onOpenCalendar,
                iconAlignment: IconAlignment.end,
                label: const Text('Odpri koledar'),
                icon: const Icon(Icons.arrow_forward, size: 15),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF45634D),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Text(_formatDateRange(firstDay, lastDay), style: _smallMutedStyle),
          const SizedBox(height: 16),
          Row(
            children: List.generate(7, (index) {
              final date = firstDay.add(Duration(days: index));
              final isSelected = _sameDay(date, selectedDate);
              final hasShifts = data.shiftsOn(date).isNotEmpty;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: index == 6 ? 0 : 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onDateSelected(date),
                    child: Container(
                      height: 58,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF45634D)
                            : const Color(0xFFE8EDDF),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _weekdayInitial(date.weekday),
                            style: TextStyle(
                              fontSize: 10,
                              color: isSelected
                                  ? Colors.white70
                                  : const Color(0xFF667268),
                            ),
                          ),
                          Text(
                            '${date.day}',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: isSelected
                                  ? Colors.white
                                  : const Color(0xFF303B34),
                            ),
                          ),
                          if (hasShifts)
                            Container(
                              width: 4,
                              height: 4,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.white
                                    : const Color(0xFF45634D),
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 14),
          Text(
            'Izmena: ${data.shiftsOn(selectedDate).length} · '
            'prosto mesto: ${data.shiftsOn(selectedDate).where((shift) => shift.employeeId == null).length}',
            style: _smallMutedStyle,
          ),
        ],
      ),
    );
  }
}

/// Recreates the worker overview from the selected profile's database records.
class _WorkerHome extends StatelessWidget {
  const _WorkerHome({
    required this.data,
    required this.selectedDate,
    required this.onDateSelected,
    required this.onToggleShift,
  });

  final DashboardData data;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<ShiftRecord> onToggleShift;

  @override
  Widget build(BuildContext context) {
    final userShifts = data
        .shiftsOn(selectedDate)
        .where(
          (shift) =>
              shift.employeeId == data.currentUser.id && shift.isConfirmed,
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: [
        _BrandHeader(companyName: data.companyName, user: data.currentUser),
        const SizedBox(height: 28),
        Text('Zdravo, ${data.currentUser.name}.', style: _titleStyle),
        const SizedBox(height: 20),
        if (userShifts.isEmpty)
          _EmptyCard(message: 'Za ${_formatLongDate(selectedDate)} ni izmene.')
        else
          ...userShifts.map(
            (shift) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ShiftCard(
                shift: shift,
                coworkers: data.shiftsOn(selectedDate),
                onToggleShift: () => onToggleShift(shift),
              ),
            ),
          ),
        const SizedBox(height: 8),
        _MonthlyHoursCard(
          hours: data.monthlyHours(DateTime.now()),
          month: DateTime.now(),
        ),
        const SizedBox(height: 28),
        Text('Moje zahteve', style: _sectionTitleStyle),
        const SizedBox(height: 12),
        if (data.requests.isEmpty)
          const _EmptyCard(message: 'Trenutno nimaš zahtev.')
        else
          ...data.requests.map(
            (request) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _RequestCard(request: request),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => onDateSelected(DateTime.now()),
          icon: const Icon(Icons.calendar_month_outlined),
          label: const Text('Prikaži današnjo izmeno'),
        ),
      ],
    );
  }
}

/// Shows one shift and saves its clock-in or clock-out state through the repository.
class _ShiftCard extends StatelessWidget {
  const _ShiftCard({
    required this.shift,
    required this.coworkers,
    required this.onToggleShift,
  });

  final ShiftRecord shift;
  final List<ShiftRecord> coworkers;
  final VoidCallback onToggleShift;

  @override
  Widget build(BuildContext context) {
    final otherWorkers = coworkers
        .where(
          (other) =>
              other.employeeId != null &&
              other.employeeId != shift.employeeId &&
              other.employeeName != null,
        )
        .map((other) => other.employeeName)
        .toSet()
        .join(', ');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFE8EDDF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE0E2D8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _formatShortDate(shift.startsAt).toUpperCase(),
            style: const TextStyle(
              color: Color(0xFF45634D),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${_formatTime(shift.startsAt)}–${_formatTime(shift.endsAt)}',
            style: const TextStyle(
              color: Color(0xFF45634D),
              fontSize: 32,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            shift.title,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          if (otherWorkers.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('S tabo delajo $otherWorkers.', style: _mutedStyle),
          ],
          const SizedBox(height: 8),
          _PrimaryButton(
            label: shift.isStarted ? 'Zaključi delo' : 'Prijavi začetek dela',
            onPressed: onToggleShift,
          ),
        ],
      ),
    );
  }
}

/// Shows a database-backed month view and shifts for the selected date.
class _CalendarPage extends StatelessWidget {
  const _CalendarPage({
    required this.data,
    required this.selectedDate,
    required this.onDateSelected,
    required this.onToggleShift,
  });

  final DashboardData data;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<ShiftRecord> onToggleShift;

  @override
  Widget build(BuildContext context) {
    final shifts = data.shiftsOn(selectedDate);
    final visibleShifts = data.currentUser.role == UserRole.worker
        ? shifts
              .where((shift) => shift.employeeId == data.currentUser.id)
              .toList()
        : shifts;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: [
        _BrandHeader(companyName: data.companyName, user: data.currentUser),
        const SizedBox(height: 28),
        Text(
          data.currentUser.role == UserRole.administrator
              ? 'Urnik'
              : 'Moj urnik',
          style: _titleStyle,
        ),
        const SizedBox(height: 12),
        _OutlinedCard(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: CalendarDatePicker(
            key: const ValueKey('shift-calendar'),
            initialDate: selectedDate,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
            onDateChanged: onDateSelected,
          ),
        ),
        const SizedBox(height: 20),
        Text(_formatLongDate(selectedDate), style: _sectionTitleStyle),
        const SizedBox(height: 12),
        if (visibleShifts.isEmpty)
          const _EmptyCard(message: 'Za izbrani dan ni shranjenih izmen.')
        else
          ...visibleShifts.map(
            (shift) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ScheduleItem(
                shift: shift,
                onToggleShift: () => onToggleShift(shift),
                showEmployee: data.currentUser.role == UserRole.administrator,
              ),
            ),
          ),
      ],
    );
  }
}

/// Shows one selected-day schedule item from the local database.
class _ScheduleItem extends StatelessWidget {
  const _ScheduleItem({
    required this.shift,
    required this.onToggleShift,
    required this.showEmployee,
  });

  final ShiftRecord shift;
  final VoidCallback onToggleShift;
  final bool showEmployee;

  @override
  Widget build(BuildContext context) {
    return _OutlinedCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_formatTime(shift.startsAt)}–${_formatTime(shift.endsAt)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    shift.title,
                    if (showEmployee) shift.employeeName ?? 'Prosto mesto',
                  ].join(' · '),
                  style: _mutedStyle,
                ),
                if (showEmployee &&
                    shift.employeeId != null &&
                    !shift.isConfirmed) ...[
                  const SizedBox(height: 4),
                  const Text(
                    'Prijava čaka na potrditev vodje',
                    style: _smallMutedStyle,
                  ),
                ],
              ],
            ),
          ),
          if (shift.employeeId == null)
            const Icon(Icons.person_add_alt_1, color: Color(0xFF94613D))
          else if (!showEmployee)
            IconButton(
              tooltip: shift.isStarted
                  ? 'Zaključi delo'
                  : 'Prijavi začetek dela',
              onPressed: onToggleShift,
              icon: Icon(
                shift.isStarted
                    ? Icons.stop_circle_outlined
                    : Icons.play_circle_outline,
                color: const Color(0xFF45634D),
              ),
            ),
        ],
      ),
    );
  }
}

/// Lists worker profiles from the database for the current company.
class _EmployeesPage extends StatelessWidget {
  const _EmployeesPage({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _BrandHeader(companyName: data.companyName, user: data.currentUser),
        const SizedBox(height: 28),
        Text('Zaposleni', style: _titleStyle),
        const SizedBox(height: 12),
        ...data.employees.map(
          (employee) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _OutlinedCard(
              child: Row(
                children: [
                  const Icon(Icons.person_outline, color: Color(0xFF45634D)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(employee.name)),
                  Text(employee.roleLabel, style: _smallMutedStyle),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Lists requests selected for the active account from the database.
class _RequestsPage extends StatelessWidget {
  const _RequestsPage({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _BrandHeader(companyName: data.companyName, user: data.currentUser),
        const SizedBox(height: 28),
        Text('Menjave', style: _titleStyle),
        const SizedBox(height: 12),
        if (data.requests.isEmpty)
          const _EmptyCard(message: 'Trenutno ni zahtev.')
        else
          ...data.requests.map(
            (request) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _RequestCard(request: request),
            ),
          ),
      ],
    );
  }
}

/// Lets the user switch between the sample accounts stored in SQLite.
class _MorePage extends StatelessWidget {
  const _MorePage({
    required this.users,
    required this.currentUser,
    required this.companyName,
    required this.onUserSelected,
    required this.onOpenWeeklyTemplate,
    this.onSignOut,
  });

  final List<AppUser> users;
  final AppUser currentUser;
  final String companyName;
  final ValueChanged<AppUser> onUserSelected;
  final Future<void> Function()? onSignOut;
  final VoidCallback onOpenWeeklyTemplate;

  @override
  Widget build(BuildContext context) {
    final signOut = onSignOut;
    final isAdministrator = currentUser.role == UserRole.administrator;
    final menuItems = isAdministrator
        ? [
            const _MoreOption(
              'Tedenska šablona',
              'Delovni časi, izmene in zasedenost',
            ),
            const _MoreOption('Menjave izmen', 'Potrjevanje in nadomestila'),
            const _MoreOption('Odsotnosti', 'Prosti dnevi in bolniške'),
            const _MoreOption('Ure', 'Evidence, popravki in PDF poročila'),
            _MoreOption('Podatki podjetja', companyName),
          ]
        : const [
            _MoreOption('Razpoložljivost', 'Označi dneve in časovne intervale'),
            _MoreOption('Odsotnosti', 'Prost dan ali bolniška odsotnost'),
            _MoreOption('Moje ure', 'Začetek in konec dela ter seštevki'),
            _MoreOption('Obvestila', 'Objave urnika in statusi zahtev'),
            _MoreOption('Profil', 'Osebni podatki in nastavitve'),
          ];
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _BrandHeader(
          companyName: companyName,
          user: currentUser,
          showNotifications: !isAdministrator,
          onNotificationsPressed: () => _openTodo(context, 'Obvestila'),
        ),
        const SizedBox(height: 16),
        _OutlinedCard(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 8, 8, 4),
                child: Text('Izberi profil', style: _sectionTitleStyle),
              ),
              RadioGroup<AppUser>(
                groupValue: currentUser,
                onChanged: (user) {
                  if (user != null) onUserSelected(user);
                },
                child: Material(
                  color: Colors.transparent,
                  child: Column(
                    children: users
                        .map(
                          (user) => RadioListTile<AppUser>(
                            value: user,
                            title: Text(user.name),
                            subtitle: Text(user.roleLabel),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (isAdministrator) ...[
          Text('Upravljanje', style: _titleStyle),
          const SizedBox(height: 4),
        ],
        Text(
          isAdministrator
              ? 'Vse za usklajeno in zadovoljno ekipo.'
              : 'Tvoj delovni dan, na enem mestu.',
          style: _mutedStyle,
        ),
        const SizedBox(height: 20),
        ...menuItems.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _MoreMenuItem(
              option: item,
              onPressed: item.title == 'Tedenska šablona'
                  ? onOpenWeeklyTemplate
                  : () => _openTodo(context, item.title),
            ),
          ),
        ),
        const SizedBox(height: 28),
        Text(
          '${currentUser.name} · ${currentUser.roleLabel}',
          style: _mutedStyle,
        ),
        const SizedBox(height: 24),
        _SecondaryButton(
          key: const ValueKey('sign-out-button'),
          label: 'Odjava',
          onPressed: signOut ?? () => _openTodo(context, 'Odjava'),
        ),
      ],
    );
  }
}

/// Holds one visible action and its short mockup description.
class _MoreOption {
  const _MoreOption(this.title, this.description);

  final String title;
  final String description;
}

/// Shows a More-menu action and opens its placeholder destination.
class _MoreMenuItem extends StatelessWidget {
  const _MoreMenuItem({required this.option, required this.onPressed});

  final _MoreOption option;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE0E2D8)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.title,
                      style: const TextStyle(
                        color: Color(0xFF303B34),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(option.description, style: _smallMutedStyle),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Color(0xFF758077)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Presents the requested placeholder page for an unfinished destination.
class _TodoPage extends StatelessWidget {
  const _TodoPage({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: const Center(
        child: Text(
          'TO-DO',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Opens the placeholder destination while preserving a back route.
void _openTodo(BuildContext context, String title) {
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => _TodoPage(title: title)));
}

/// Shows the company name, account name and role from the database.
class _BrandHeader extends StatelessWidget {
  const _BrandHeader({
    required this.companyName,
    required this.user,
    this.showNotifications = true,
    this.onNotificationsPressed,
  });

  final String companyName;
  final AppUser user;
  final bool showNotifications;
  final VoidCallback? onNotificationsPressed;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Shifty',
                style: TextStyle(
                  color: Color(0xFF45634D),
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
              Text('$companyName · ${user.roleLabel}', style: _mutedStyle),
            ],
          ),
        ),
        if (showNotifications)
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: Color(0xFFE8EDDF),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              tooltip: 'Obvestila',
              onPressed: onNotificationsPressed,
              icon: const Icon(
                Icons.notifications_none,
                color: Color(0xFF45634D),
              ),
            ),
          ),
      ],
    );
  }
}

/// Shows an employee or unassigned-shift count from database records.
class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.value,
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String value;
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 88,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(color: foreground, fontSize: 26, height: 1),
          ),
          const SizedBox(height: 8),
          Text(label, style: TextStyle(color: foreground, fontSize: 12)),
        ],
      ),
    );
  }
}

/// Shows one request title, details and status loaded from SQLite.
class _PendingItem extends StatelessWidget {
  const _PendingItem({required this.request});

  final DashboardRequest request;

  @override
  Widget build(BuildContext context) {
    return _OutlinedCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(request.description, style: _smallMutedStyle),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Color(0xFF758077)),
        ],
      ),
    );
  }
}

/// Shows one worker request directly from its database record.
class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request});

  final DashboardRequest request;

  @override
  Widget build(BuildContext context) {
    return _OutlinedCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${request.title} · ${_formatShortDate(request.date)}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 10),
          Text(
            request.status,
            style: const TextStyle(
              color: Color(0xFF9A5A31),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows monthly hours calculated from stored shifts.
class _MonthlyHoursCard extends StatelessWidget {
  const _MonthlyHoursCard({required this.hours, required this.month});

  final double hours;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    return _OutlinedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Ta mesec', style: _mutedStyle),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${hours.toStringAsFixed(hours.truncateToDouble() == hours ? 0 : 1)} h',
                style: const TextStyle(
                  color: Color(0xFF45634D),
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
              Text(_monthName(month.month), style: _smallMutedStyle),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shows an empty or loading-independent message in a bordered card.
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return _OutlinedCard(child: Text(message, style: _mutedStyle));
  }
}

/// Displays a clear database failure message and retry action.
class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Color(0xFF9A5A31), size: 36),
            const SizedBox(height: 12),
            const Text('Podatkov ni bilo mogoče naložiti.'),
            const SizedBox(height: 8),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: _smallMutedStyle,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              child: const Text('Poskusi znova'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Explains that the selected local database currently has no profiles.
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'V lokalni bazi še ni profilov.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

/// Draws the role-specific bottom navigation bar.
class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<_NavigationItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SizedBox(
        height: 72,
        child: Row(
          children: List.generate(items.length, (index) {
            final item = items[index];
            final selected = index == selectedIndex;
            return Expanded(
              child: InkWell(
                onTap: () => onSelected(index),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 64,
                      height: 30,
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFFE2E9D7)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        item.icon,
                        color: selected
                            ? const Color(0xFF45634D)
                            : const Color(0xFF758077),
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.label,
                      style: TextStyle(
                        color: selected
                            ? const Color(0xFF45634D)
                            : const Color(0xFF68736B),
                        fontSize: 11,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// Draws the white surface used for dashboard and calendar cards.
class _OutlinedCard extends StatelessWidget {
  const _OutlinedCard({
    required this.child,
    this.padding = const EdgeInsets.all(15),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE0E2D8)),
      ),
      child: child,
    );
  }
}

/// Draws filled actions and keeps their behavior in the parent state.
class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF45634D),
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
        ),
        child: icon == null
            ? Text(label, style: const TextStyle(fontWeight: FontWeight.w600))
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Draws the pale-green logout action used by the More page.
class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFE8EDDF),
          foregroundColor: const Color(0xFF45634D),
          shape: const StadiumBorder(),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}

/// Formats a day in Slovenian for the selected dashboard date.
String _formatLongDate(DateTime date) {
  return '${_weekdayName(date.weekday)}, ${date.day}. ${_monthName(date.month)} '
      '${date.year}';
}

/// Formats a short day and month for shift and request rows.
String _formatShortDate(DateTime date) =>
    '${date.day}. ${_monthName(date.month)}';

/// Formats a compact Slovenian date range for the week preview.
String _formatDateRange(DateTime start, DateTime end) {
  if (start.month == end.month) {
    return '${start.day}.–${end.day}. ${_monthName(end.month)}';
  }
  return '${start.day}. ${_monthName(start.month)}–'
      '${end.day}. ${_monthName(end.month)}';
}

/// Formats a shift time with two digits per component.
String _formatTime(DateTime time) {
  return '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';
}

/// Returns the localized month label used by dashboard headings.
String _monthName(int month) => const [
  'januar',
  'februar',
  'marec',
  'april',
  'maj',
  'junij',
  'julij',
  'avgust',
  'september',
  'oktober',
  'november',
  'december',
][month - 1];

/// Returns a Slovenian weekday name for dashboard dates.
String _weekdayName(int weekday) => const [
  'ponedeljek',
  'torek',
  'sreda',
  'četrtek',
  'petek',
  'sobota',
  'nedelja',
][weekday - 1];

/// Returns the short weekday label used in the week preview.
String _weekdayInitial(int weekday) =>
    const ['P', 'T', 'S', 'Č', 'P', 'S', 'N'][weekday - 1];

/// Compares dates without considering their time component.
bool _sameDay(DateTime first, DateTime second) {
  return first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}

const _titleStyle = TextStyle(
  color: Color(0xFF303B34),
  fontSize: 26,
  fontWeight: FontWeight.w700,
  height: 1.15,
);

const _sectionTitleStyle = TextStyle(
  color: Color(0xFF303B34),
  fontSize: 17,
  fontWeight: FontWeight.w600,
);

const _mutedStyle = TextStyle(color: Color(0xFF6D776F), fontSize: 13);
const _smallMutedStyle = TextStyle(color: Color(0xFF6D776F), fontSize: 11);
