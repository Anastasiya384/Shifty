import 'package:flutter/material.dart';

import '../models/dashboard_data.dart';
import '../services/dashboard_repository.dart';
import '../services/local_dashboard_repository.dart';

/// Loads dashboard values from the local repository and routes app sections.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.repository});

  final DashboardRepository? repository;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final DashboardRepository _repository =
      widget.repository ?? LocalDashboardRepository();
  List<AppUser> _users = [];
  AppUser? _currentUser;
  DashboardData? _data;
  Object? _error;
  bool _isLoading = true;
  bool _isEmpty = false;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  /// Loads database profiles and the first profile's dashboard.
  Future<void> _loadUsers() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _isEmpty = false;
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

  /// Fetches this account's company, shifts, team and requests.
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

  /// Switches profile and resets navigation to its home page.
  Future<void> _selectUser(AppUser user) async {
    setState(() {
      _currentUser = user;
      _selectedIndex = 0;
    });
    await _loadDashboard(user);
  }

  /// Persists shift start or end before refreshing the visible values.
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

  /// Returns the role-specific menu destinations.
  List<_Destination> _destinations(UserRole role) {
    if (role == UserRole.administrator) {
      return const [
        _Destination('Nadzor', Icons.grid_view_rounded),
        _Destination('Urnik', Icons.calendar_month_outlined),
        _Destination('Zaposleni', Icons.groups_outlined),
        _Destination('Več', Icons.more_horiz),
      ];
    }
    return const [
      _Destination('Domov', Icons.home_outlined),
      _Destination('Moj urnik', Icons.calendar_month_outlined),
      _Destination('Menjave', Icons.swap_horiz),
      _Destination('Več', Icons.more_horiz),
    ];
  }

  /// Builds the page selected from the role-specific bottom menu.
  Widget _page(DashboardData data) {
    final user = data.currentUser;
    final destinations = _destinations(user.role);
    if (_selectedIndex == 0) {
      return user.role == UserRole.administrator
          ? _AdminHome(data: data, onOpenSchedule: () => _selectTab(1))
          : _WorkerHome(data: data, onToggleShift: _toggleShift);
    }
    final destination = destinations[_selectedIndex].label;
    if (destination == 'Več') {
      return _MorePage(
        users: _users,
        currentUser: user,
        companyName: data.companyName,
        onUserSelected: _selectUser,
      );
    }
    if (destination == 'Urnik' || destination == 'Moj urnik') {
      return _SchedulePage(data: data, onToggleShift: _toggleShift);
    }
    if (destination == 'Zaposleni') return _EmployeesPage(data: data);
    return _RequestsPage(data: data);
  }

  /// Changes the selected bottom-menu destination.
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
            ? const Center(child: Text('V lokalni bazi še ni profilov.'))
            : _page(data),
      ),
      bottomNavigationBar: data == null || _isLoading
          ? null
          : _BottomMenu(
              destinations: _destinations(user!.role),
              selectedIndex: _selectedIndex,
              onSelected: _selectTab,
            ),
    );
  }
}

/// Holds one translated navigation label and its icon.
class _Destination {
  const _Destination(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Displays admin statistics and pending requests from the database.
class _AdminHome extends StatelessWidget {
  const _AdminHome({required this.data, required this.onOpenSchedule});

  final DashboardData data;
  final VoidCallback onOpenSchedule;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final todayShifts = data.shiftsOn(today);
    final freeShifts = todayShifts
        .where((shift) => shift.employeeId == null)
        .length;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _Header(company: data.companyName, user: data.currentUser),
        const SizedBox(height: 28),
        const Text('Nadzorna plošča', style: _titleStyle),
        const SizedBox(height: 4),
        Text(_formatDate(today), style: _mutedStyle),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: _Metric(
                value: '${data.employees.length}',
                label: 'Zaposleni',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Metric(value: '$freeShifts', label: 'Proste izmene'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Ta teden', style: _sectionStyle),
              const SizedBox(height: 8),
              Text(_weekDescription(today), style: _mutedStyle),
              const SizedBox(height: 10),
              Text('Današnjih izmen: ${todayShifts.length}'),
              Text('Prostih mest: $freeShifts'),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: onOpenSchedule,
                icon: const Icon(Icons.arrow_forward, size: 16),
                label: const Text('Odpri urnik'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text('Čaka na tvojo odločitev', style: _sectionStyle),
        const SizedBox(height: 10),
        if (data.requests.isEmpty)
          const _Card(child: Text('Trenutno ni čakajočih zahtev.'))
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

/// Displays today's scheduled shifts and database-calculated monthly hours.
class _WorkerHome extends StatelessWidget {
  const _WorkerHome({required this.data, required this.onToggleShift});

  final DashboardData data;
  final ValueChanged<ShiftRecord> onToggleShift;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final shifts = data
        .shiftsOn(today)
        .where((shift) => shift.employeeId == data.currentUser.id)
        .toList();
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _Header(company: data.companyName, user: data.currentUser),
        const SizedBox(height: 28),
        Text('Zdravo, ${data.currentUser.name}.', style: _titleStyle),
        const SizedBox(height: 20),
        if (shifts.isEmpty)
          const _Card(child: Text('Za danes ni shranjene izmene.'))
        else
          ...shifts.map(
            (shift) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ShiftCard(
                shift: shift,
                onToggleShift: () => onToggleShift(shift),
              ),
            ),
          ),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Ta mesec', style: _mutedStyle),
              const SizedBox(height: 8),
              Text(
                '${data.monthlyHours(DateTime.now()).toStringAsFixed(0)} h',
                style: _sectionStyle,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text('Moje zahteve', style: _sectionStyle),
        const SizedBox(height: 10),
        if (data.requests.isEmpty)
          const _Card(child: Text('Trenutno ni zahtev.'))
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

/// Displays one database shift and persists its clock-in/out action.
class _ShiftCard extends StatelessWidget {
  const _ShiftCard({required this.shift, required this.onToggleShift});

  final ShiftRecord shift;
  final VoidCallback onToggleShift;

  @override
  Widget build(BuildContext context) {
    return _Card(
      color: const Color(0xFFE8EDDF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_formatDate(shift.startsAt).toUpperCase(), style: _mutedStyle),
          const SizedBox(height: 10),
          Text(
            '${_formatTime(shift.startsAt)}–${_formatTime(shift.endsAt)}',
            style: _shiftStyle,
          ),
          const SizedBox(height: 8),
          Text(shift.title),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onToggleShift,
              child: Text(
                shift.isStarted ? 'Zaključi delo' : 'Prijavi začetek dela',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lists database schedules without the interactive calendar added next.
class _SchedulePage extends StatelessWidget {
  const _SchedulePage({required this.data, required this.onToggleShift});

  final DashboardData data;
  final ValueChanged<ShiftRecord> onToggleShift;

  @override
  Widget build(BuildContext context) {
    final shifts = data.shifts
        .where(
          (shift) =>
              data.currentUser.role == UserRole.administrator ||
              shift.employeeId == data.currentUser.id,
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _Header(company: data.companyName, user: data.currentUser),
        const SizedBox(height: 28),
        Text(
          data.currentUser.role == UserRole.administrator
              ? 'Urnik'
              : 'Moj urnik',
          style: _titleStyle,
        ),
        const SizedBox(height: 12),
        if (shifts.isEmpty)
          const _Card(child: Text('V bazi še ni shranjenih izmen.'))
        else
          ...shifts.map(
            (shift) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _Card(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_formatDate(shift.startsAt)} · '
                            '${_formatTime(shift.startsAt)}–'
                            '${_formatTime(shift.endsAt)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              shift.title,
                              shift.employeeName ?? 'Prosto mesto',
                            ].join(' · '),
                            style: _mutedStyle,
                          ),
                        ],
                      ),
                    ),
                    if (shift.employeeId == data.currentUser.id)
                      IconButton(
                        onPressed: () => onToggleShift(shift),
                        icon: Icon(
                          shift.isStarted
                              ? Icons.stop_circle_outlined
                              : Icons.play_circle_outline,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Lists employee profiles loaded from SQLite.
class _EmployeesPage extends StatelessWidget {
  const _EmployeesPage({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _Header(company: data.companyName, user: data.currentUser),
        const SizedBox(height: 28),
        const Text('Zaposleni', style: _titleStyle),
        const SizedBox(height: 12),
        ...data.employees.map(
          (employee) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _Card(
              child: Row(
                children: [
                  const Icon(Icons.person_outline),
                  const SizedBox(width: 12),
                  Expanded(child: Text(employee.name)),
                  Text(employee.roleLabel, style: _mutedStyle),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Lists requests from SQLite that belong to or need action for this profile.
class _RequestsPage extends StatelessWidget {
  const _RequestsPage({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _Header(company: data.companyName, user: data.currentUser),
        const SizedBox(height: 28),
        const Text('Menjave', style: _titleStyle),
        const SizedBox(height: 12),
        if (data.requests.isEmpty)
          const _Card(child: Text('Trenutno ni zahtev.'))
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

/// Lets the user switch between profile records from SQLite.
class _MorePage extends StatelessWidget {
  const _MorePage({
    required this.users,
    required this.currentUser,
    required this.companyName,
    required this.onUserSelected,
  });

  final List<AppUser> users;
  final AppUser currentUser;
  final String companyName;
  final ValueChanged<AppUser> onUserSelected;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _Header(company: companyName, user: currentUser),
        const SizedBox(height: 28),
        const Text('Več', style: _titleStyle),
        const SizedBox(height: 12),
        _Card(
          child: Material(
            color: Colors.transparent,
            child: RadioGroup<AppUser>(
              groupValue: currentUser,
              onChanged: (user) {
                if (user != null) onUserSelected(user);
              },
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
        ),
      ],
    );
  }
}

/// Shows the cafe and profile labels stored in the database.
class _Header extends StatelessWidget {
  const _Header({required this.company, required this.user});

  final String company;
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Shifty', style: _brandStyle),
              Text('$company · ${user.roleLabel}', style: _mutedStyle),
            ],
          ),
        ),
        const Icon(Icons.notifications_none, color: Color(0xFF45634D)),
      ],
    );
  }
}

/// Displays one data-backed count tile on the admin dashboard.
class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return _Card(
      color: const Color(0xFFE8EDDF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: _shiftStyle),
          const SizedBox(height: 8),
          Text(label, style: _mutedStyle),
        ],
      ),
    );
  }
}

/// Displays one request record from the database.
class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request});

  final DashboardRequest request;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${request.title} · ${_formatDate(request.date)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(request.description, style: _mutedStyle),
          const SizedBox(height: 6),
          Text(request.status, style: _mutedStyle),
        ],
      ),
    );
  }
}

/// Shows a database error and allows the user to retry loading profiles.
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
            const Text('Podatkov ni bilo mogoče naložiti.'),
            const SizedBox(height: 8),
            Text('$error', textAlign: TextAlign.center, style: _mutedStyle),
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

/// Draws the role-specific bottom menu.
class _BottomMenu extends StatelessWidget {
  const _BottomMenu({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<_Destination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SizedBox(
        height: 72,
        child: Row(
          children: List.generate(destinations.length, (index) {
            final item = destinations[index];
            final selected = index == selectedIndex;
            return Expanded(
              child: InkWell(
                onTap: () => onSelected(index),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      item.icon,
                      color: selected
                          ? const Color(0xFF45634D)
                          : const Color(0xFF758077),
                    ),
                    Text(
                      item.label,
                      style: TextStyle(
                        color: selected
                            ? const Color(0xFF45634D)
                            : const Color(0xFF758077),
                        fontSize: 11,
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

/// Draws a shared dashboard card.
class _Card extends StatelessWidget {
  const _Card({required this.child, this.color = Colors.white});

  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE0E2D8)),
      ),
      child: child,
    );
  }
}

/// Formats dates in Slovenian for the static sections.
String _formatDate(DateTime date) =>
    '${date.day}. ${_monthName(date.month)} ${date.year}';

/// Formats times stored with database shift records.
String _formatTime(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:'
    '${date.minute.toString().padLeft(2, '0')}';

/// Describes the week containing the selected current day.
String _weekDescription(DateTime date) {
  final monday = date.subtract(Duration(days: date.weekday - DateTime.monday));
  final sunday = monday.add(const Duration(days: 6));
  return '${monday.day}.–${sunday.day}. ${_monthName(sunday.month)}';
}

/// Returns a Slovenian month label.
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

const _brandStyle = TextStyle(
  color: Color(0xFF45634D),
  fontSize: 28,
  fontWeight: FontWeight.w700,
);
const _titleStyle = TextStyle(
  color: Color(0xFF303B34),
  fontSize: 26,
  fontWeight: FontWeight.w700,
);
const _sectionStyle = TextStyle(
  color: Color(0xFF303B34),
  fontSize: 17,
  fontWeight: FontWeight.w600,
);
const _shiftStyle = TextStyle(
  color: Color(0xFF45634D),
  fontSize: 26,
  fontWeight: FontWeight.w600,
);
const _mutedStyle = TextStyle(color: Color(0xFF6D776F), fontSize: 13);
