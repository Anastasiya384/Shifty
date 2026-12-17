import 'package:flutter/material.dart';

import '../models/weekly_template.dart';
import '../services/dashboard_repository.dart';

const _templateInk = Color(0xFF303B34);
const _templateMuted = Color(0xFF758077);
const _templateBorder = Color(0xFFE0E2D8);
const _weekdayNames = [
  'Ponedeljek',
  'Torek',
  'Sreda',
  'Četrtek',
  'Petek',
  'Sobota',
  'Nedelja',
];

/// Shows editable company hours and reusable weekly shift templates.
class WeeklyTemplateScreen extends StatefulWidget {
  const WeeklyTemplateScreen({
    super.key,
    required this.repository,
    required this.companyId,
  });

  final DashboardRepository repository;
  final String companyId;

  @override
  State<WeeklyTemplateScreen> createState() => _WeeklyTemplateScreenState();
}

class _WeeklyTemplateScreenState extends State<WeeklyTemplateScreen> {
  WeeklyTemplateOverview? _overview;
  Object? _error;
  bool _isLoading = true;
  bool _isSavingSchedule = false;
  DateTime _selectedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  Future<void> _loadOverview() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final overview = await widget.repository.loadWeeklyTemplateOverview(
        widget.companyId,
      );
      if (!mounted) return;
      setState(() {
        _overview = overview;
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

  Future<void> _editCompanyHours() async {
    final overview = _overview;
    if (overview == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CompanyHoursScreen(
          repository: widget.repository,
          companyId: widget.companyId,
          initialHours: overview.companyHours,
        ),
      ),
    );
    if (saved == true) await _loadOverview();
  }

  Future<void> _editTemplate([WeeklyTemplate? template]) async {
    final overview = _overview;
    if (overview == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => WeeklyTemplateEditorScreen(
          repository: widget.repository,
          companyId: widget.companyId,
          roles: overview.workRoles,
          template: template,
        ),
      ),
    );
    if (saved == true) await _loadOverview();
  }

  Future<void> _deleteTemplate(WeeklyTemplate template) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Izbrišem šablono?'),
        content: Text('Šablona »${template.name}« bo trajno izbrisana.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Prekliči'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Izbriši'),
          ),
        ],
      ),
    );
    if (confirmed != true || template.id == null) return;
    try {
      await widget.repository.deleteWeeklyTemplate(
        widget.companyId,
        template.id!,
      );
      await _loadOverview();
    } catch (error) {
      _showMessage('Šablone ni bilo mogoče izbrisati: $error');
    }
  }

  Future<void> _chooseScheduleWeek() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Izberi datum v želenem tednu',
    );
    if (selected != null && mounted) {
      setState(() => _selectedDate = selected);
    }
  }

  Future<void> _createSchedule(WeeklyTemplate template) async {
    final id = template.id;
    if (id == null || _isSavingSchedule) return;
    setState(() => _isSavingSchedule = true);
    try {
      final count = await widget.repository.createScheduleFromTemplate(
        companyId: widget.companyId,
        templateId: id,
        selectedDate: _selectedDate,
      );
      if (!mounted) return;
      _showMessage('Ustvarjenih je bilo $count nezasedenih izmen.');
    } on StateError catch (error) {
      if (!mounted) return;
      _showMessage('Urnika ni bilo mogoče ustvariti. ${error.message}');
    } catch (error) {
      if (!mounted) return;
      _showMessage('Urnika ni bilo mogoče ustvariti: $error');
    } finally {
      if (mounted) setState(() => _isSavingSchedule = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final overview = _overview;
    return Scaffold(
      appBar: AppBar(title: const Text('Tedenska šablona')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _TemplateError(error: _error!, onRetry: _loadOverview)
          : overview == null
          ? const Center(child: Text('Podatkov ni mogoče prikazati.'))
          : RefreshIndicator(
              onRefresh: _loadOverview,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: [
                  const Text(
                    'Delovni čas podjetja',
                    style: _templateSectionTitle,
                  ),
                  const SizedBox(height: 10),
                  _HoursSummaryCard(
                    hours: overview.companyHours,
                    onEdit: _editCompanyHours,
                  ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Shranjene šablone',
                          style: _templateSectionTitle,
                        ),
                      ),
                      IconButton.filledTonal(
                        onPressed: () => _editTemplate(),
                        tooltip: 'Dodaj šablono',
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  if (overview.templates.isEmpty)
                    const _TemplateEmptyCard(
                      message: 'Še ni shranjenih šablon. Ustvari šablono in jo uporabi za načrtovanje tedna.',
                    )
                  else ...[
                    const SizedBox(height: 8),
                    _WeekPicker(
                      selectedDate: _selectedDate,
                      onTap: _chooseScheduleWeek,
                    ),
                    const SizedBox(height: 12),
                    for (final template in overview.templates)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _TemplateCard(
                          template: template,
                          isCreating: _isSavingSchedule,
                          onEdit: () => _editTemplate(template),
                          onDelete: () => _deleteTemplate(template),
                          onCreate: () => _createSchedule(template),
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _TemplateError extends StatelessWidget {
  const _TemplateError({required this.error, required this.onRetry});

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
            Text('Podatkov ni bilo mogoče naložiti: $error'),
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

class _HoursSummaryCard extends StatelessWidget {
  const _HoursSummaryCard({required this.hours, required this.onEdit});

  final List<CompanyDayHours> hours;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return _TemplateCardSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final day in hours)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(child: Text(_weekdayNames[day.weekday - 1])),
                  Text(
                    day.isClosed
                        ? 'Zaprto'
                        : day.startMinute == null || day.endMinute == null
                        ? 'Ni določeno'
                        : '${_formatMinute(day.startMinute!)}–${_formatMinute(day.endMinute!)}',
                    style: const TextStyle(
                      color: _templateMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Uredi delovni čas podjetja'),
          ),
        ],
      ),
    );
  }
}

class CompanyHoursScreen extends StatefulWidget {
  const CompanyHoursScreen({
    super.key,
    required this.repository,
    required this.companyId,
    required this.initialHours,
  });

  final DashboardRepository repository;
  final String companyId;
  final List<CompanyDayHours> initialHours;

  @override
  State<CompanyHoursScreen> createState() => _CompanyHoursScreenState();
}

class _CompanyHoursScreenState extends State<CompanyHoursScreen> {
  late List<CompanyDayHours> _hours;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _hours = List.of(widget.initialHours);
  }

  void _updateDay(int index, CompanyDayHours day) {
    setState(() => _hours[index] = day);
  }

  Future<void> _pickTime(int index, {required bool isStart}) async {
    final day = _hours[index];
    final minute = isStart ? day.startMinute : day.endMinute;
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: minute == null ? (isStart ? 9 : 17) : minute ~/ 60,
        minute: minute == null ? 0 : minute % 60,
      ),
    );
    if (selected == null) return;
    final value = selected.hour * 60 + selected.minute;
    _updateDay(
      index,
      CompanyDayHours(
        weekday: day.weekday,
        startMinute: isStart ? value : day.startMinute,
        endMinute: isStart ? day.endMinute : value,
        isClosed: day.isClosed,
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      await widget.repository.saveCompanyHours(widget.companyId, _hours);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Delovnega časa ni bilo mogoče shraniti: $error'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Delovni čas podjetja')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          for (var index = 0; index < _hours.length; index++)
            _CompanyDayEditor(
              day: _hours[index],
              onChanged: (day) => _updateDay(index, day),
              onPickStart: () => _pickTime(index, isStart: true),
              onPickEnd: () => _pickTime(index, isStart: false),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _isSaving ? null : _save,
            child: _isSaving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Shrani delovni čas'),
          ),
        ],
      ),
    );
  }
}

class _CompanyDayEditor extends StatelessWidget {
  const _CompanyDayEditor({
    required this.day,
    required this.onChanged,
    required this.onPickStart,
    required this.onPickEnd,
  });

  final CompanyDayHours day;
  final ValueChanged<CompanyDayHours> onChanged;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;

  @override
  Widget build(BuildContext context) {
    final enabled = !day.isClosed;
    return _TemplateCardSurface(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _weekdayNames[day.weekday - 1],
            style: const TextStyle(
              color: _templateInk,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: enabled ? onPickStart : null,
                  child: Text(
                    day.startMinute == null
                        ? 'Začetek'
                        : _formatMinute(day.startMinute!),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('do'),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: enabled ? onPickEnd : null,
                  child: Text(
                    day.endMinute == null
                        ? 'Konec'
                        : _formatMinute(day.endMinute!),
                  ),
                ),
              ),
            ],
          ),
          Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Zaprto'),
              value: day.isClosed,
              onChanged: (closed) {
                onChanged(
                  CompanyDayHours(
                    weekday: day.weekday,
                    startMinute: closed == true ? null : day.startMinute,
                    endMinute: closed == true ? null : day.endMinute,
                    isClosed: closed == true,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class WeeklyTemplateEditorScreen extends StatefulWidget {
  const WeeklyTemplateEditorScreen({
    super.key,
    required this.repository,
    required this.companyId,
    required this.roles,
    this.template,
  });

  final DashboardRepository repository;
  final String companyId;
  final List<WorkRole> roles;
  final WeeklyTemplate? template;

  @override
  State<WeeklyTemplateEditorScreen> createState() =>
      _WeeklyTemplateEditorScreenState();
}

class _WeeklyTemplateEditorScreenState
    extends State<WeeklyTemplateEditorScreen> {
  late final TextEditingController _nameController;
  late List<_ShiftDraft> _shifts;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.template?.name ?? '');
    _shifts =
        widget.template?.shifts.map(_ShiftDraft.fromTemplate).toList() ?? [];
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _addShift(int weekday) {
    setState(
      () => _shifts.add(
        _ShiftDraft(
          weekday: weekday,
          start: const TimeOfDay(hour: 9, minute: 0),
          end: const TimeOfDay(hour: 17, minute: 0),
        ),
      ),
    );
  }

  void _removeShift(_ShiftDraft shift) {
    setState(() => _shifts.remove(shift));
  }

  Future<void> _pickShiftTime(
    _ShiftDraft shift, {
    required bool isStart,
  }) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: isStart ? shift.start : shift.end,
    );
    if (selected == null) return;
    setState(() {
      if (isStart) {
        shift.start = selected;
      } else {
        shift.end = selected;
      }
    });
  }

  void _selectRole(_ShiftDraft shift, String? roleId) {
    setState(() {
      shift.roleId = roleId;
      final dayShifts = _shifts
          .where((item) => item.weekday == shift.weekday)
          .toList();
      if (roleId != null && identical(dayShifts.last, shift)) {
        _shifts.add(
          _ShiftDraft(
            weekday: shift.weekday,
            start: const TimeOfDay(hour: 9, minute: 0),
            end: const TimeOfDay(hour: 17, minute: 0),
          ),
        );
      }
    });
  }

  Future<void> _save() async {
    if (_nameController.text.trim().isEmpty) {
      _showMessage(
        'Šablone ni bilo mogoče ustvariti. Šablona mora biti poimenovana.',
      );
      return;
    }
    final templateShifts = <WeeklyTemplateShift>[];
    for (final draft in _shifts) {
      final roleId = draft.roleId;
      if (roleId == null) continue;
      final roles = widget.roles.where((item) => item.id == roleId);
      if (roles.isEmpty) {
        _showMessage('Izbrana delovna vloga ni več na voljo.');
        return;
      }
      final startMinute = draft.start.hour * 60 + draft.start.minute;
      final endMinute = draft.end.hour * 60 + draft.end.minute;
      if (startMinute == endMinute) {
        _showMessage('Začetek in konec izmene ne smeta biti enaka.');
        return;
      }
      templateShifts.add(
        WeeklyTemplateShift(
          weekday: draft.weekday,
          startMinute: startMinute,
          endMinute: endMinute,
          roleId: roleId,
          roleName: roles.first.name,
        ),
      );
    }
    if (templateShifts.isEmpty) {
      _showMessage('Dodaj vsaj eno izmeno v šablono.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.repository.saveWeeklyTemplate(
        widget.companyId,
        WeeklyTemplate(
          id: widget.template?.id,
          name: _nameController.text,
          shifts: templateShifts,
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      _showMessage('Šablone ni bilo mogoče shraniti: $error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.template == null ? 'Nova šablona' : 'Uredi šablono'),
      ),
      body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            TextFormField(
              key: const ValueKey('weekly-template-name'),
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Ime šablone',
                hintText: 'npr. Običajen teden',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            for (var weekday = 1; weekday <= 7; weekday++) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _weekdayNames[weekday - 1],
                      style: _templateSectionTitle,
                    ),
                  ),
                  IconButton(
                    onPressed: () => _addShift(weekday),
                    tooltip: 'Dodaj izmeno',
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              ..._shifts
                  .where((shift) => shift.weekday == weekday)
                  .map(_buildShiftCard),
              if (!_shifts.any((shift) => shift.weekday == weekday))
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Ni dodanih izmen.',
                    style: TextStyle(color: _templateMuted, fontSize: 13),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Shrani šablono'),
            ),
          ],
      ),
    );
  }

  Widget _buildShiftCard(_ShiftDraft shift) {
    return _TemplateCardSurface(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_roleName(shift.roleId) ?? 'Izmena'} · '
                  '${_formatDuration(_draftDuration(shift))}',
                  style: const TextStyle(
                    color: _templateInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _removeShift(shift),
                tooltip: 'Odstrani izmeno',
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _pickShiftTime(shift, isStart: true),
                  child: Text('Začetek ${_formatTimeOfDay(shift.start)}'),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('do'),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _pickShiftTime(shift, isStart: false),
                  child: Text('Konec ${_formatTimeOfDay(shift.end)}'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: shift.roleId,
            decoration: const InputDecoration(
              labelText: 'Delovna vloga',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: [
              for (final role in widget.roles)
                DropdownMenuItem(value: role.id, child: Text(role.name)),
            ],
            onChanged: (id) => _selectRole(shift, id),
          ),
          Text(
            'Trajanje: ${_formatDuration(_draftDuration(shift))}',
            style: const TextStyle(color: _templateMuted, fontSize: 13),
          ),
        ],
      ),
    );
  }

  int _draftDuration(_ShiftDraft shift) {
    final start = shift.start.hour * 60 + shift.start.minute;
    final end = shift.end.hour * 60 + shift.end.minute;
    final duration = end - start;
    return duration < 0 ? duration + 24 * 60 : duration;
  }

  String? _roleName(String? roleId) {
    if (roleId == null) return null;
    for (final role in widget.roles) {
      if (role.id == roleId) return role.name;
    }
    return null;
  }
}

class _ShiftDraft {
  _ShiftDraft({
    required this.weekday,
    required this.start,
    required this.end,
    this.roleId,
  });

  factory _ShiftDraft.fromTemplate(WeeklyTemplateShift shift) {
    return _ShiftDraft(
      weekday: shift.weekday,
      start: TimeOfDay(
        hour: shift.startMinute ~/ 60,
        minute: shift.startMinute % 60,
      ),
      end: TimeOfDay(hour: shift.endMinute ~/ 60, minute: shift.endMinute % 60),
      roleId: shift.roleId,
    );
  }

  final int weekday;
  TimeOfDay start;
  TimeOfDay end;
  String? roleId;
}

class _WeekPicker extends StatelessWidget {
  const _WeekPicker({required this.selectedDate, required this.onTap});

  final DateTime selectedDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final monday = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    ).subtract(Duration(days: selectedDate.weekday - DateTime.monday));
    final sunday = monday.add(const Duration(days: 6));
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.calendar_today_outlined),
      label: Text(
        'Teden ${_formatShortDate(monday)}–${_formatShortDate(sunday)}',
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.template,
    required this.isCreating,
    required this.onEdit,
    required this.onDelete,
    required this.onCreate,
  });

  final WeeklyTemplate template;
  final bool isCreating;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final shifts = [...template.shifts]
      ..sort((a, b) {
        final daySort = a.weekday.compareTo(b.weekday);
        return daySort != 0 ? daySort : a.startMinute.compareTo(b.startMinute);
      });
    return _TemplateCardSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  template.name,
                  style: const TextStyle(
                    color: _templateInk,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                onPressed: onEdit,
                tooltip: 'Uredi šablono',
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                onPressed: onDelete,
                tooltip: 'Izbriši šablono',
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          if (shifts.isEmpty)
            const Text('Ni dodanih izmen.')
          else
            for (final shift in shifts)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${_weekdayNames[shift.weekday - 1]} · '
                  '${shift.roleName} · '
                  '${_formatMinute(shift.startMinute)}–${_formatMinute(shift.endMinute)} '
                  '(${_formatDuration(shift.durationMinutes)})',
                  style: const TextStyle(color: _templateMuted, height: 1.35),
                ),
              ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: isCreating ? null : onCreate,
            icon: const Icon(Icons.event_available_outlined),
            label: const Text('Ustvari urnik za izbrani teden'),
          ),
        ],
      ),
    );
  }
}

class _TemplateEmptyCard extends StatelessWidget {
  const _TemplateEmptyCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return _TemplateCardSurface(
      child: Text(message, style: const TextStyle(color: _templateMuted)),
    );
  }
}

class _TemplateCardSurface extends StatelessWidget {
  const _TemplateCardSurface({
    required this.child,
    this.margin = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _templateBorder),
        borderRadius: BorderRadius.circular(18),
      ),
      child: child,
    );
  }
}

String _formatMinute(int minute) {
  final hourText = (minute ~/ 60).toString().padLeft(2, '0');
  final minuteText = (minute % 60).toString().padLeft(2, '0');
  return '$hourText:$minuteText';
}

String _formatTimeOfDay(TimeOfDay time) {
  return '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';
}

String _formatDuration(int minutes) {
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  return remainder == 0 ? '$hours ur' : '$hours h $remainder min';
}

String _formatShortDate(DateTime date) {
  return '${date.day}.${date.month}.';
}

const _templateSectionTitle = TextStyle(
  color: _templateInk,
  fontSize: 18,
  fontWeight: FontWeight.w600,
);
