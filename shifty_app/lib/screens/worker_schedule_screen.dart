import 'dart:async';

import 'package:flutter/material.dart';

import '../models/dashboard_data.dart';
import '../services/dashboard_repository.dart';

const _workerScheduleGreen = Color(0xFF45634D);
const _workerScheduleInk = Color(0xFF303B34);
const _workerScheduleMuted = Color(0xFF758077);
const _workerScheduleBorder = Color(0xFFE0E2D8);
const _workerWeekdays = [
  'Ponedeljek',
  'Torek',
  'Sreda',
  'Četrtek',
  'Petek',
  'Sobota',
  'Nedelja',
];

/// Shows a worker's week, available role-matched shifts and pending signups.
class WorkerScheduleScreen extends StatefulWidget {
  const WorkerScheduleScreen({
    super.key,
    required this.repository,
    required this.user,
    required this.companyName,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final DashboardRepository repository;
  final AppUser user;
  final String companyName;
  final DateTime Function() clock;

  @override
  State<WorkerScheduleScreen> createState() => _WorkerScheduleScreenState();
}

class _WorkerScheduleScreenState extends State<WorkerScheduleScreen> {
  late DateTime _selectedDate;
  WorkerScheduleWeek? _week;
  Object? _error;
  bool _isLoading = true;
  int? _submittingShiftId;
  Timer? _nextShiftTimer;

  DateTime get _selectedMonday => _mondayOf(_selectedDate);
  DateTime get _currentMonday => _mondayOf(widget.clock());

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.clock();
    _loadWeek();
  }

  @override
  void dispose() {
    _nextShiftTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadWeek({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final week = await widget.repository.loadWorkerScheduleWeek(
        widget.user,
        _selectedDate,
      );
      if (!mounted) return;
      setState(() {
        _week = week;
        _isLoading = false;
        _error = null;
      });
      _scheduleNextRefresh(week.nextConfirmedShift);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _isLoading = false;
      });
    }
  }

  void _scheduleNextRefresh(ShiftRecord? nextShift) {
    _nextShiftTimer?.cancel();
    if (nextShift == null) return;
    final remaining = nextShift.endsAt.difference(widget.clock());
    if (remaining.isNegative) return;
    _nextShiftTimer = Timer(remaining + const Duration(seconds: 1), () {
      _loadWeek(showLoading: false);
    });
  }

  void _changeWeek(int offset) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: offset * 7));
      _week = null;
    });
    _loadWeek();
  }

  void _returnToToday() {
    setState(() {
      _selectedDate = widget.clock();
      _week = null;
    });
    _loadWeek();
  }

  Future<void> _signUp(ShiftRecord shift) async {
    if (_submittingShiftId != null) return;
    setState(() => _submittingShiftId = shift.id);
    try {
      await widget.repository.signUpForShift(widget.user, shift.id);
      await _loadWeek(showLoading: false);
      if (!mounted) return;
      _showMessage(
        'Vaša izbira je zabeležena. Končni urnik mora potrditi vodja urnikov.',
      );
    } on StateError catch (error) {
      if (!mounted) return;
      _showMessage(error.message.toString());
    } catch (error) {
      if (!mounted) return;
      _showMessage('Na izmeno se ni bilo mogoče prijaviti: $error');
    } finally {
      if (mounted) setState(() => _submittingShiftId = null);
    }
  }

  Future<void> _withdraw(ShiftRecord shift) async {
    if (_submittingShiftId != null) return;
    setState(() => _submittingShiftId = shift.id);
    try {
      await widget.repository.withdrawShiftSignup(widget.user, shift.id);
      await _loadWeek(showLoading: false);
      if (!mounted) return;
      _showMessage('Prijava je bila umaknjena.');
    } on StateError catch (error) {
      if (!mounted) return;
      _showMessage(error.message.toString());
    } catch (error) {
      if (!mounted) return;
      _showMessage('Prijave ni bilo mogoče umakniti: $error');
    } finally {
      if (mounted) setState(() => _submittingShiftId = null);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final week = _week;
    return _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? _WorkerScheduleError(error: _error!, onRetry: _loadWeek)
        : week == null
        ? const Center(child: Text('Tedenskega urnika ni mogoče prikazati.'))
        : ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            children: [
              Text(
                widget.companyName,
                style: const TextStyle(
                  color: _workerScheduleMuted,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              const Text('Moj urnik', style: _workerTitle),
              const SizedBox(height: 16),
              _NextShiftCard(
                shift: week.nextConfirmedShift,
                user: widget.user,
                now: widget.clock(),
              ),
              const SizedBox(height: 22),
              _WeekNavigator(
                monday: _selectedMonday,
                isCurrentWeek: _selectedMonday == _currentMonday,
                onPrevious: () => _changeWeek(-1),
                onNext: () => _changeWeek(1),
                onToday: _returnToToday,
              ),
              const SizedBox(height: 16),
              if (!week.hasSchedule)
                const _WeekNotice(
                  message: 'Ni še načrta dela za izbrano časovno obdobje.',
                  icon: Icons.event_busy_outlined,
                )
              else ...[
                if (week.shifts.any(
                  (shift) =>
                      shift.employeeId == widget.user.id && !shift.isConfirmed,
                )) ...[
                  const _WeekNotice(
                    message: 'Vaša izbira je zabeležena. Končni urnik mora potrditi vodja urnikov.',
                    icon: Icons.hourglass_top_rounded,
                  ),
                  const SizedBox(height: 12),
                ],
                for (var weekday = 1; weekday <= 7; weekday++)
                  _buildDaySection(weekday, week.shifts),
              ],
            ],
          );
  }

  Widget _buildDaySection(int weekday, List<ShiftRecord> shifts) {
    final date = _selectedMonday.add(Duration(days: weekday - 1));
    final dayShifts =
        shifts
            .where(
              (shift) =>
                  shift.startsAt.year == date.year &&
                  shift.startsAt.month == date.month &&
                  shift.startsAt.day == date.day,
            )
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _workerWeekdays[weekday - 1],
                  style: _workerDayTitle,
                ),
              ),
              Text(_formatDate(date), style: _workerScheduleMutedText),
            ],
          ),
          const SizedBox(height: 8),
          if (dayShifts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Ni razpoložljivih izmen.',
                style: _workerScheduleMutedText,
              ),
            )
          else
            for (final shift in dayShifts)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _WorkerShiftCard(
                  shift: shift,
                  user: widget.user,
                  now: widget.clock(),
                  isSubmitting: _submittingShiftId == shift.id,
                  onSignUp: () => _signUp(shift),
                  onWithdraw: () => _withdraw(shift),
                ),
              ),
        ],
      ),
    );
  }
}

class _WorkerScheduleError extends StatelessWidget {
  const _WorkerScheduleError({required this.error, required this.onRetry});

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
            Text('Urnika ni bilo mogoče naložiti: $error'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onRetry,
              child: const Text('Poskusi znova'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NextShiftCard extends StatelessWidget {
  const _NextShiftCard({
    required this.shift,
    required this.user,
    required this.now,
  });

  final ShiftRecord? shift;
  final AppUser user;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final isCurrent = shift != null && shift!.startsAt.isBefore(now);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFE8EDDF),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isCurrent
                ? 'Trenutna potrjena izmena'
                : 'Naslednja potrjena izmena',
            style: const TextStyle(
              color: _workerScheduleGreen,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (shift == null)
            const Text(
              'Trenutno nimate prihodnjih potrjenih izmen.',
              style: TextStyle(color: _workerScheduleInk),
            )
          else ...[
            Text(
              '${_formatDate(shift!.startsAt)} · '
              '${_formatTime(shift!.startsAt)}–${_formatTime(shift!.endsAt)}',
              style: const TextStyle(
                color: _workerScheduleInk,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${shift!.title} · ${user.name}',
              style: const TextStyle(color: _workerScheduleMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeekNavigator extends StatelessWidget {
  const _WeekNavigator({
    required this.monday,
    required this.isCurrentWeek,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final DateTime monday;
  final bool isCurrentWeek;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final sunday = monday.add(const Duration(days: 6));
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              onPressed: onPrevious,
              tooltip: 'Prejšnji teden',
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    '${_formatDate(monday)} – ${_formatDate(sunday)}',
                    style: const TextStyle(
                      color: _workerScheduleInk,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (isCurrentWeek)
                    const Text(
                      'TRENUTNI TEDEN',
                      style: TextStyle(
                        color: _workerScheduleGreen,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              onPressed: onNext,
              tooltip: 'Naslednji teden',
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        if (!isCurrentWeek)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onToday,
              icon: const Icon(Icons.today_outlined, size: 18),
              label: const Text('Vrni se na danes'),
            ),
          ),
      ],
    );
  }
}

class _WorkerShiftCard extends StatelessWidget {
  const _WorkerShiftCard({
    required this.shift,
    required this.user,
    required this.now,
    required this.isSubmitting,
    required this.onSignUp,
    required this.onWithdraw,
  });

  final ShiftRecord shift;
  final AppUser user;
  final DateTime now;
  final bool isSubmitting;
  final VoidCallback onSignUp;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    final isMine = shift.employeeId == user.id;
    final isAvailable = shift.employeeId == null && !shift.isConfirmed;
    final hasMatchingRole = shift.title == user.roleLabel;
    final canSignUp =
        isAvailable && hasMatchingRole && shift.startsAt.isAfter(now);
    final canWithdraw = isMine && !shift.isConfirmed;
    final status = isMine
        ? shift.isConfirmed
              ? 'Potrjena izmena'
              : 'Prijava čaka na potrditev vodje'
        : !hasMatchingRole
        ? 'Vloga ne ustreza'
        : shift.startsAt.isAfter(now)
        ? 'Prosta izmena'
        : 'Prijava ni več mogoča';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _workerScheduleBorder),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_formatTime(shift.startsAt)}–${_formatTime(shift.endsAt)}',
                  style: const TextStyle(
                    color: _workerScheduleInk,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                shift.title,
                style: const TextStyle(
                  color: _workerScheduleGreen,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(status, style: _workerScheduleMutedText),
          if (canSignUp || canWithdraw) ...[
            const SizedBox(height: 10),
            if (canSignUp)
              OutlinedButton(
                onPressed: isSubmitting ? null : onSignUp,
                child: isSubmitting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Prijavi se na izmeno'),
              )
            else
              TextButton(
                onPressed: isSubmitting ? null : onWithdraw,
                child: isSubmitting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Umakni prijavo'),
              ),
          ],
        ],
      ),
    );
  }
}

class _WeekNotice extends StatelessWidget {
  const _WeekNotice({required this.message, required this.icon});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF7E9DC),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF94613D)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: _workerScheduleInk, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

DateTime _mondayOf(DateTime date) {
  return DateTime(
    date.year,
    date.month,
    date.day,
  ).subtract(Duration(days: date.weekday - DateTime.monday));
}

String _formatDate(DateTime date) {
  return '${date.day}. ${date.month}.';
}

String _formatTime(DateTime date) {
  return '${date.hour.toString().padLeft(2, '0')}:'
      '${date.minute.toString().padLeft(2, '0')}';
}

const _workerTitle = TextStyle(
  color: _workerScheduleInk,
  fontSize: 26,
  fontWeight: FontWeight.w600,
);

const _workerDayTitle = TextStyle(
  color: _workerScheduleInk,
  fontSize: 16,
  fontWeight: FontWeight.w600,
);

const _workerScheduleMutedText = TextStyle(
  color: _workerScheduleMuted,
  fontSize: 13,
);
