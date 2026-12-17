import 'package:flutter/material.dart';

/// Selects which prototype dashboard and menu to display.
enum _Role { administrator, worker }

/// Displays the initial admin/worker home screens and bottom navigation.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  _Role _role = _Role.administrator;
  int _selectedIndex = 0;

  /// Provides the destinations visible to the active prototype role.
  List<_Destination> get _destinations => _role == _Role.administrator
      ? const [
          _Destination('Nadzor', Icons.grid_view_rounded),
          _Destination('Urnik', Icons.calendar_month_outlined),
          _Destination('Zaposleni', Icons.groups_outlined),
          _Destination('Več', Icons.more_horiz),
        ]
      : const [
          _Destination('Domov', Icons.home_outlined),
          _Destination('Moj urnik', Icons.calendar_month_outlined),
          _Destination('Menjave', Icons.swap_horiz),
          _Destination('Več', Icons.more_horiz),
        ];

  /// Switches dashboard role and returns to its home destination.
  void _selectRole(_Role role) {
    setState(() {
      _role = role;
      _selectedIndex = 0;
    });
  }

  /// Builds the selected role-specific destination.
  Widget _page() {
    if (_selectedIndex == 0) {
      return _role == _Role.administrator
          ? const _AdminDashboard()
          : const _WorkerDashboard();
    }
    if (_destinations[_selectedIndex].label == 'Več') {
      return _MorePage(role: _role, onRoleSelected: _selectRole);
    }
    return _SectionPage(title: _destinations[_selectedIndex].label);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: _page()),
      bottomNavigationBar: _BottomMenu(
        destinations: _destinations,
        selectedIndex: _selectedIndex,
        onSelected: (index) => setState(() => _selectedIndex = index),
      ),
    );
  }
}

/// Stores the label and icon of a bottom-menu destination.
class _Destination {
  const _Destination(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Shows the static admin dashboard prototype.
class _AdminDashboard extends StatelessWidget {
  const _AdminDashboard();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const _Header(role: 'Kavarna1 · Vloga1'),
        const SizedBox(height: 28),
        const Text('Nadzorna plošča', style: _titleStyle),
        const SizedBox(height: 4),
        const Text('Danes', style: _mutedStyle),
        const SizedBox(height: 22),
        const Row(
          children: [
            Expanded(
              child: _Metric(value: '3', label: 'Zaposleni'),
            ),
            SizedBox(width: 12),
            Expanded(
              child: _Metric(value: '1', label: 'Prosta izmena'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ta teden', style: _sectionStyle),
              SizedBox(height: 8),
              Text('16.–22. november', style: _mutedStyle),
              SizedBox(height: 10),
              Text('P 16    T 17    S 18    Č 19    P 20    S 21    N 22'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text('Čaka na tvojo odločitev', style: _sectionStyle),
        const SizedBox(height: 10),
        const _Card(child: Text('Menjava1 · Delavec1')),
        const SizedBox(height: 10),
        const _Card(child: Text('Odsotnost1 · Delavec1')),
        const SizedBox(height: 18),
        const _ActionButton(label: 'Ustvari izmeno'),
      ],
    );
  }
}

/// Shows the static worker dashboard prototype.
class _WorkerDashboard extends StatelessWidget {
  const _WorkerDashboard();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const _Header(role: 'Kavarna1 · Vloga2'),
        const SizedBox(height: 28),
        const Text('Zdravo, Delavec1.', style: _titleStyle),
        const SizedBox(height: 20),
        const _Card(
          color: Color(0xFFE8EDDF),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('DANAŠNJA IZMENA', style: _mutedStyle),
              SizedBox(height: 10),
              Text('10:00–17:00', style: _shiftStyle),
              SizedBox(height: 8),
              Text('Vloga1'),
              SizedBox(height: 12),
              _ActionButton(label: 'Prijavi začetek dela'),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ta mesec', style: _mutedStyle),
              SizedBox(height: 8),
              Text('80 h', style: _sectionStyle),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text('Moje zahteve', style: _sectionStyle),
        const SizedBox(height: 10),
        const _Card(child: Text('Menjava1 · Čaka na odobritev')),
        const SizedBox(height: 10),
        const _Card(child: Text('Prost dan1 · Čaka na odobritev')),
      ],
    );
  }
}

/// Displays the app brand and the role selected in this prototype.
class _Header extends StatelessWidget {
  const _Header({required this.role});

  final String role;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Shifty', style: _brandStyle),
              Text(role, style: _mutedStyle),
            ],
          ),
        ),
        const Icon(Icons.notifications_none, color: Color(0xFF45634D)),
      ],
    );
  }
}

/// Provides role selection from the More destination.
class _MorePage extends StatelessWidget {
  const _MorePage({required this.role, required this.onRoleSelected});

  final _Role role;
  final ValueChanged<_Role> onRoleSelected;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _Header(
          role: role == _Role.administrator
              ? 'Kavarna1 · Vloga1'
              : 'Kavarna1 · Vloga2',
        ),
        const SizedBox(height: 28),
        const Text('Več', style: _titleStyle),
        const SizedBox(height: 12),
        _Card(
          child: Material(
            color: Colors.transparent,
            child: Column(
              children: [
                RadioGroup<_Role>(
                  groupValue: role,
                  onChanged: (value) {
                    if (value != null) onRoleSelected(value);
                  },
                  child: const Column(
                    children: [
                      RadioListTile<_Role>(
                        value: _Role.administrator,
                        title: Text('Administrator1'),
                      ),
                      RadioListTile<_Role>(
                        value: _Role.worker,
                        title: Text('Delavec1'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Shows a simple destination title until that section is implemented.
class _SectionPage extends StatelessWidget {
  const _SectionPage({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const _Header(role: 'Kavarna1 · Vloga1'),
        const SizedBox(height: 28),
        Text(title, style: _titleStyle),
        const SizedBox(height: 12),
        const _Card(child: Text('Ta razdelek sledi v naslednjem koraku.')),
      ],
    );
  }
}

/// Renders the role-specific bottom navigation menu.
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

/// Draws a reusable rounded dashboard surface.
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

/// Shows a compact count on the admin dashboard.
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

/// Provides a visible prototype action button.
class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(onPressed: () {}, child: Text(label)),
    );
  }
}

const _brandStyle = TextStyle(
  color: Color(0xFF45634D),
  fontSize: 28,
  fontWeight: FontWeight.w700,
);
const _titleStyle = TextStyle(fontSize: 26, fontWeight: FontWeight.w700);
const _sectionStyle = TextStyle(fontSize: 17, fontWeight: FontWeight.w600);
const _shiftStyle = TextStyle(
  color: Color(0xFF45634D),
  fontSize: 28,
  fontWeight: FontWeight.w600,
);
const _mutedStyle = TextStyle(color: Color(0xFF6D776F), fontSize: 13);
