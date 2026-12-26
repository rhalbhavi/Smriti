import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'dart:convert';

import '../../core/models/everyday_records.dart';
import '../../core/services/reminder_occurrences.dart';
import '../../core/theme/app_theme.dart';

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({
    super.key,
    this.reminders = const [],
    this.onRemindersChanged,
    this.medications = const [],
    this.onMedicationsChanged,
    this.onOpenCalendar,
    this.initialEditReminderId,
    this.onInitialEditHandled,
  });

  final List<ReminderRecord> reminders;
  final ValueChanged<List<ReminderRecord>>? onRemindersChanged;
  final List<MedicationRecord> medications;
  final ValueChanged<List<MedicationRecord>>? onMedicationsChanged;
  final VoidCallback? onOpenCalendar;
  final String? initialEditReminderId;
  final VoidCallback? onInitialEditHandled;

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

enum _InlineFormKind { reminder, medication }

class _RemindersScreenState extends State<RemindersScreen> {
  late List<ReminderRecord> _reminders = [...widget.reminders];
  late List<MedicationRecord> _medications = [...widget.medications];
  DateTime _selectedDate = DateTime.now();
  final _occurrences = ReminderOccurrenceService();
  static const _uuid = Uuid();

  _InlineFormKind? _expandedForm;
  String? _expandedKey;
  String? _draftBaseline;
  ReminderRecord? _editingReminder;
  MedicationRecord? _editingMedication;

  final _reminderTitle = TextEditingController();
  final _reminderNotes = TextEditingController();
  final _reminderLocation = TextEditingController();
  final _reminderPeople = TextEditingController();
  DateTime _reminderWhen = DateTime.now().add(const Duration(hours: 1));
  ReminderKind _reminderKind = ReminderKind.task;
  ReminderCategory _reminderCategory = ReminderCategory.personal;
  ReminderRecurrence _reminderRecurrence = ReminderRecurrence.none;
  List<int> _reminderDays = [];
  List<int> _advanceMinutes = [];
  bool _reminderPriority = false;
  bool _reminderNotify = true;
  String? _reminderTitleError;

  final _medicationName = TextEditingController();
  final _medicationDosage = TextEditingController();
  final _medicationTimes = TextEditingController();
  final _medicationInstructions = TextEditingController();
  final _medicationNotes = TextEditingController();
  final _medicationClinician = TextEditingController();
  final _medicationRefill = TextEditingController();
  DateTime? _medicationStart;
  DateTime? _medicationEnd;
  MedicationFrequency _medicationFrequency = MedicationFrequency.daily;
  String? _medicationNameError;
  String? _medicationTimesError;
  String? _medicationDateError;

  @override
  void initState() {
    super.initState();
    _scheduleInitialReminderEdit(widget.initialEditReminderId);
  }

  @override
  void didUpdateWidget(covariant RemindersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reminders != widget.reminders) {
      _reminders = [...widget.reminders];
    }
    if (oldWidget.medications != widget.medications) {
      _medications = [...widget.medications];
    }
    if (oldWidget.initialEditReminderId != widget.initialEditReminderId) {
      _scheduleInitialReminderEdit(widget.initialEditReminderId);
    }
  }

  void _scheduleInitialReminderEdit(String? reminderId) {
    if (reminderId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final reminder = _reminders
          .where((item) => item.id == reminderId)
          .firstOrNull;
      if (reminder != null) {
        _openEditor(_InlineFormKind.reminder, reminder: reminder);
      }
      widget.onInitialEditHandled?.call();
    });
  }

  @override
  void dispose() {
    for (final controller in [
      _reminderTitle,
      _reminderNotes,
      _reminderLocation,
      _reminderPeople,
      _medicationName,
      _medicationDosage,
      _medicationTimes,
      _medicationInstructions,
      _medicationNotes,
      _medicationClinician,
      _medicationRefill,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _publishReminders(List<ReminderRecord> next) {
    setState(() => _reminders = next);
    widget.onRemindersChanged?.call(next);
  }

  void _publishMedications(List<MedicationRecord> next) {
    setState(() => _medications = next);
    widget.onMedicationsChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final upcomingById = <String, UpcomingReminderItem>{
      for (final item in _occurrences.upcoming(
        reminders: _reminders,
        medications: _medications,
        from: DateTime.now(),
        days: 30,
      ))
        item.id: item,
    };
    for (final item in _occurrences.upcoming(
      reminders: _reminders
          .where((reminder) => reminder.kind != ReminderKind.task)
          .toList(),
      medications: const [],
      from: DateTime.now(),
      days: 400,
    )) {
      upcomingById[item.id] = item;
    }
    final upcoming = upcomingById.values.toList()
      ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    final daily = _reminders
        .where((r) => r.active && _isScheduledOn(r, _selectedDate))
        .toList()
      ..sort((a, b) {
        final ad = a.scheduledAt ?? DateTime(9999);
        final bd = b.scheduledAt ?? DateTime(9999);
        return ad.compareTo(bd);
      });

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Reminders',
                    style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 5),
                const Text('Things to remember.',
                    style: TextStyle(fontSize: 16, color: AppTheme.ink)),
              ],
            )),
            FilledButton.icon(
              onPressed: () => _openEditor(_InlineFormKind.reminder),
              icon: const Icon(Icons.add),
              label: const Text('Add Reminder'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
          ]),
          const SizedBox(height: 22),
          _buildWeekStrip(),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final portrait =
                  MediaQuery.orientationOf(context) == Orientation.portrait;
              if (portrait || constraints.maxWidth < 700) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _dailyCard(daily),
                    const SizedBox(height: 12),
                    _medicationCard(),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _dailyCard(daily)),
                  const SizedBox(width: 12),
                  Expanded(child: _medicationCard()),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          _upcomingCard(upcoming),
      ]),
    );
  }

  Widget _buildWeekStrip() {
    final today = DateTime.now();
    final monday = DateTime(today.year, today.month, today.day)
        .subtract(Duration(days: today.weekday - DateTime.monday));
    return LayoutBuilder(
      builder: (context, constraints) {
        final portrait =
            MediaQuery.orientationOf(context) == Orientation.portrait;
        final medicationCardWidth = portrait || constraints.maxWidth < 700
            ? constraints.maxWidth
            : (constraints.maxWidth - 12) / 2;
        final headingFontSize = medicationCardWidth < 155
            ? 13.0
            : medicationCardWidth < 230
            ? 15.0
            : 19.0;
        return Column(
          children: [
            Card(
              color: Colors.white,
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(children: [
                  for (var offset = 0; offset < 7; offset++)
                    Expanded(
                      child: _weekDayButton(monday.add(Duration(days: offset))),
                    ),
                ]),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: widget.onOpenCalendar,
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: Text(
                  'See Full Calendar',
                  style: TextStyle(
                    fontSize: headingFontSize,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _weekDayButton(DateTime date) {
    final selected = _sameDate(date, _selectedDate);
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Semantics(
      button: true,
      selected: selected,
      label: '${labels[date.weekday - 1]}, ${_date(date)}',
      child: InkWell(
        key: ValueKey('week-day-${date.year}-${date.month}-${date.day}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _selectedDate = date),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(labels[date.weekday - 1],
                style: const TextStyle(fontSize: 14)),
            const SizedBox(height: 4),
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppTheme.bottomBarGold : Colors.transparent,
                shape: BoxShape.circle,
              ),
              child: Text('${date.day}',
                  style: TextStyle(
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500)),
            ),
          ]),
        ),
      ),
    );
  }

  bool _isScheduledOn(ReminderRecord reminder, DateTime date) {
    final base = reminder.scheduledAt;
    if (base == null) return true;
    if (DateTime(date.year, date.month, date.day)
        .isBefore(DateTime(base.year, base.month, base.day))) {
      return false;
    }
    return switch (reminder.recurrence) {
      ReminderRecurrence.none => _sameDate(date, base),
      ReminderRecurrence.daily => true,
      ReminderRecurrence.weekdays => date.weekday <= DateTime.friday,
      ReminderRecurrence.weekends => date.weekday >= DateTime.saturday,
      ReminderRecurrence.specificDays =>
        reminder.recurrenceDays.contains(date.weekday),
      ReminderRecurrence.weekly => date.weekday == base.weekday,
      ReminderRecurrence.monthly => date.day ==
          (base.day <= DateTime(date.year, date.month + 1, 0).day
              ? base.day
              : DateTime(date.year, date.month + 1, 0).day),
      ReminderRecurrence.annually => date.month == base.month &&
          date.day ==
              (base.day <= DateTime(date.year, base.month + 1, 0).day
                  ? base.day
                  : DateTime(date.year, base.month + 1, 0).day),
    };
  }

  bool _sameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _card(
      {required String title,
      required IconData icon,
      required Widget child,
      Widget? trailing}) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 230;
          final veryCompact = constraints.maxWidth < 155;
          return Card(
            color: Colors.white,
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: EdgeInsets.all(veryCompact ? 8 : compact ? 12 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        icon,
                        color: AppTheme.ink,
                        size: veryCompact ? 18 : compact ? 20 : 24,
                      ),
                      SizedBox(width: compact ? 4 : 9),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: compact ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: veryCompact ? 13 : compact ? 15 : 19,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.ink,
                          ),
                        ),
                      ),
                      if (trailing != null) trailing,
                    ],
                  ),
                  SizedBox(height: compact ? 10 : 14),
                  child,
                ],
              ),
            ),
          );
        },
      );

  Widget _dailyCard(List<ReminderRecord> daily) => _card(
        title: "Today's Reminders",
        icon: Icons.checklist_rounded,
        trailing: IconButton(
            tooltip: 'Add reminder',
            onPressed: () => _openEditor(_InlineFormKind.reminder),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            icon: const Icon(Icons.add_circle_outline, size: 22)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _inlineTransition(_expandedForm == _InlineFormKind.reminder
              ? _reminderForm()
              : const SizedBox.shrink()),
          if (daily.isEmpty)
            _empty('No reminders for this day.')
          else
            ...daily.map(_reminderTile),
        ]),
      );

  Widget _reminderTile(ReminderRecord reminder) {
    final recurrence = _recurrenceLabel(reminder);
    final occurrenceDate = _selectedDate;
    final completed = reminder.isCompletedFor(occurrenceDate);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Checkbox(
          value: completed,
          onChanged: (_) => _complete(reminder, occurrenceDate),
          semanticLabel: 'Complete ${reminder.text}',
        ),
        const SizedBox(width: 4),
        Padding(
          padding: const EdgeInsets.only(top: 10, right: 5),
          child: Icon(_reminderIcon(reminder), size: 20),
        ),
        Expanded(
            child: Padding(
          padding: const EdgeInsets.only(top: 9),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(reminder.text,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    decoration: completed ? TextDecoration.lineThrough : null)),
            if (reminder.description.isNotEmpty)
              Text(reminder.description,
                  style: const TextStyle(color: Colors.black54)),
            if (reminder.location.isNotEmpty)
              Text('Location: ${reminder.location}',
                  style: const TextStyle(color: Colors.black54)),
            if (reminder.peopleInvolved.isNotEmpty)
              Text('With: ${reminder.peopleInvolved.join(', ')}',
                  style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 3),
            Text(
                '${_time(reminder.scheduledAt)} · ${_kindLabel(reminder.kind)} · ${_categoryLabel(reminder.category)} · $recurrence${_advanceLabel(reminder)}',
                style: const TextStyle(fontSize: 16, color: Colors.black54)),
          ]),
        )),
        if (completed)
          const Padding(
            padding: EdgeInsets.only(top: 10, left: 4),
            child: Text('Completed', style: TextStyle(fontSize: 12)),
          ),
        IconButton(
          tooltip: 'Edit ${reminder.text}',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          onPressed: () => _openEditor(
            _InlineFormKind.reminder,
            reminder: reminder,
          ),
          icon: const Icon(Icons.edit_outlined, size: 20),
        ),
        PopupMenuButton<String>(
          tooltip: 'Reminder actions',
          onSelected: (value) {
            if (value == 'edit') {
              _openEditor(_InlineFormKind.reminder, reminder: reminder);
            }
            if (value == 'delete') _deleteReminder(reminder);
            if (value == 'snooze') _snoozeReminder(reminder);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'snooze', child: Text('Snooze 10 minutes')),
            PopupMenuItem(value: 'edit', child: Text('Edit')),
            PopupMenuItem(value: 'delete', child: Text('Delete'))
          ],
        ),
      ]),
    );
  }

  Widget _medicationCard() => _card(
        title: 'My Medications',
        icon: Icons.medication_outlined,
        trailing: IconButton(
            tooltip: 'Add medication',
            onPressed: () => _openEditor(_InlineFormKind.medication),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            icon: const Icon(Icons.add_circle_outline, size: 22)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _inlineTransition(_expandedForm == _InlineFormKind.medication
              ? _medicationForm()
              : const SizedBox.shrink()),
          if (_medications.isEmpty &&
              _expandedForm != _InlineFormKind.medication)
            _empty('No medications added.'),
          for (final medication in _medications) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(medication.name,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text([
                medication.dosage,
                medication.instructions,
                if (medication.refillReminderDate != null)
                  'Refill reminder ${_date(medication.refillReminderDate!)}'
              ].where((s) => s.isNotEmpty).join(' · ')),
              trailing: PopupMenuButton<String>(
                tooltip: 'Medication actions',
                onSelected: (value) {
                  if (value == 'edit') {
                    _openEditor(_InlineFormKind.medication,
                        medication: medication);
                  }
                  if (value == 'delete') _deleteMedication(medication);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete'))
                ],
              ),
            ),
            for (final minute in medication.scheduledTimes)
              _medicationScheduleRow(medication, minute),
          ],
        ]),
      );

  Widget _medicationScheduleRow(MedicationRecord medication, int minute) {
    final now = DateTime.now();
    final at =
        DateTime(now.year, now.month, now.day, minute ~/ 60, minute % 60);
    final log = medication.logs
        .where((entry) =>
            entry.scheduledAt.year == at.year &&
            entry.scheduledAt.month == at.month &&
            entry.scheduledAt.day == at.day &&
            entry.scheduledAt.hour == at.hour &&
            entry.scheduledAt.minute == at.minute)
        .fold<MedicationLog?>(
            null,
            (latest, entry) =>
                latest == null || entry.confirmedAt.isAfter(latest.confirmedAt)
                    ? entry
                    : latest);
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 7),
      child: Row(children: [
        Expanded(
            child: Text('${_time(at)}  ${log?.status.name ?? 'Not recorded'}',
                style: const TextStyle(fontSize: 13))),
        for (final status in MedicationLogStatus.values)
          TextButton(
              onPressed: () => _recordMedication(medication, at, status),
              child: Text(switch (status) {
                MedicationLogStatus.taken => 'Taken',
                MedicationLogStatus.skipped => 'Skip',
                MedicationLogStatus.snoozed => 'Snooze'
              })),
      ]),
    );
  }

  Widget _upcomingCard(List<UpcomingReminderItem> upcoming) {
    final shown = upcoming.take(12).toList();
    return _card(
      title: 'Upcoming',
      icon: Icons.schedule_rounded,
      trailing: Text('${upcoming.length}'),
      child: shown.isEmpty
          ? _empty('Nothing is coming up. Enjoy a little breathing room.')
          : Column(children: [
              for (final item in shown) _upcomingTile(item),
              if (upcoming.length > shown.length)
                Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                        onPressed: () => _showAll(upcoming),
                        child: const Text('See All'))),
            ]),
    );
  }

  Widget _upcomingTile(UpcomingReminderItem item) => ListTile(
        contentPadding: EdgeInsets.zero,
        minLeadingWidth: 19,
        horizontalTitleGap: 7,
        leading: Icon(
          item.isMedication || item.isRefill
              ? Icons.medication_outlined
              : Icons.notifications_none,
          color: AppTheme.ink,
          size: 20,
        ),
        title: Text(item.title,
            style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
                '${_upcomingDate(item.dueAt)} · ${_time(item.dueAt)} · ${item.isMedication ? 'Medication' : _kindLabel(item.kind)}${item.dosage.isEmpty ? '' : ' · ${item.dosage}'}${item.instructions.isEmpty ? '' : ' · ${item.instructions}'}${item.location.isEmpty ? '' : ' · ${item.location}'}${item.peopleInvolved.isEmpty ? '' : ' · With ${item.peopleInvolved.join(', ')}'}'),
        trailing: item.isRefill
            ? const Icon(Icons.medication_outlined,
                semanticLabel: 'Refill reminder')
            : item.isMedication
                ? PopupMenuButton<String>(
                    tooltip: 'Medication status',
                    onSelected: (value) => _recordMedication(
                        _medications
                            .firstWhere((m) => m.id == item.medicationId),
                        item.scheduledAt,
                        switch (value) {
                          'taken' => MedicationLogStatus.taken,
                          'skipped' => MedicationLogStatus.skipped,
                          _ => MedicationLogStatus.snoozed
                        }),
                    itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: 'taken', child: Text('Confirm taken')),
                          PopupMenuItem(
                              value: 'skipped', child: Text('Mark skipped')),
                          PopupMenuItem(
                              value: 'snooze', child: Text('Snooze 10 minutes'))
                        ])
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit ${item.title}',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        onPressed: () => _editUpcomingReminder(item),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                      ),
                      IconButton(
                        tooltip: 'Complete reminder',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        icon: const Icon(Icons.check_circle_outline),
                        onPressed: () {
                          final reminder = _reminders.firstWhere(
                            (reminder) => reminder.id == item.reminderId,
                          );
                          _complete(reminder, item.scheduledAt);
                        },
                      ),
                    ],
                  ),
      );

  void _editUpcomingReminder(UpcomingReminderItem item) {
    final reminderId = item.reminderId;
    if (reminderId == null) return;
    final reminder = _reminders
        .where((candidate) => candidate.id == reminderId)
        .firstOrNull;
    if (reminder != null) {
      _openEditor(_InlineFormKind.reminder, reminder: reminder);
    }
  }

  Widget _empty(String message, {String? action, VoidCallback? onAction}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          Expanded(
              child:
                  Text(message, style: const TextStyle(color: Colors.black54))),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action))
        ]),
      );

  Widget _inlineTransition(Widget child) => AnimatedSize(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        alignment: Alignment.topCenter,
        child: child,
      );

  String _editorKey(_InlineFormKind kind,
          {ReminderRecord? reminder, MedicationRecord? medication}) =>
      switch (kind) {
        _InlineFormKind.reminder => 'reminder:${reminder?.id ?? 'new'}',
        _InlineFormKind.medication => 'medication:${medication?.id ?? 'new'}',
      };

  String _draftFingerprint() => jsonEncode([
        _expandedForm?.name,
        _reminderTitle.text,
        _reminderNotes.text,
        _reminderLocation.text,
        _reminderPeople.text,
        _reminderWhen.toIso8601String(),
        _reminderKind.name,
        _reminderCategory.name,
        _reminderRecurrence.name,
        _reminderDays,
        _advanceMinutes,
        _reminderPriority,
        _reminderNotify,
        _medicationName.text,
        _medicationDosage.text,
        _medicationTimes.text,
        _medicationInstructions.text,
        _medicationNotes.text,
        _medicationClinician.text,
        _medicationRefill.text,
        _medicationStart?.toIso8601String(),
        _medicationEnd?.toIso8601String(),
        _medicationFrequency.name,
      ]);

  Future<void> _openEditor(_InlineFormKind kind,
      {ReminderRecord? reminder, MedicationRecord? medication}) async {
    final key = _editorKey(kind, reminder: reminder, medication: medication);
    if (_expandedKey == key) return;
    if (_expandedForm != null && _draftBaseline != _draftFingerprint()) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Discard unsaved changes?'),
          content: const Text(
              'Your current form has changes that have not been saved.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep editing')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Discard')),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    setState(() {
      _expandedForm = kind;
      _expandedKey = key;
      _editingReminder = reminder;
      _editingMedication = medication;
      _reminderTitleError = null;
      _medicationNameError = null;
      _medicationTimesError = null;
      _medicationDateError = null;
      if (kind == _InlineFormKind.reminder) {
        _reminderTitle.text = reminder?.text ?? '';
        _reminderNotes.text = reminder?.description ?? '';
        _reminderLocation.text = reminder?.location ?? '';
        _reminderPeople.text = reminder?.peopleInvolved.join(', ') ?? '';
        _reminderWhen = reminder?.scheduledAt ??
            DateTime.now().add(const Duration(hours: 1));
        _reminderKind = reminder?.kind ?? ReminderKind.task;
        _reminderCategory = reminder?.category ?? ReminderCategory.personal;
        _reminderRecurrence = reminder?.recurrence ?? ReminderRecurrence.none;
        if (_reminderKind == ReminderKind.birthday) {
          _reminderRecurrence = ReminderRecurrence.annually;
        }
        _reminderDays = [...?reminder?.recurrenceDays];
        _advanceMinutes = [...?reminder?.advanceNotificationMinutes];
        _reminderPriority = reminder?.priority ?? false;
        _reminderNotify = reminder?.notificationEnabled ?? true;
      } else {
        _medicationName.text = medication?.name ?? '';
        _medicationDosage.text = medication?.dosage ?? '';
        _medicationTimes.text = (medication?.scheduledTimes ?? const <int>[])
            .map((m) =>
                '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}')
            .join(', ');
        _medicationInstructions.text = medication?.instructions ?? '';
        _medicationNotes.text = medication?.notes ?? '';
        _medicationClinician.text = medication?.prescribingClinician ?? '';
        _medicationRefill.text = medication?.refillReminderDate == null
            ? ''
            : _isoDate(medication!.refillReminderDate!);
        _medicationStart = medication?.startDate;
        _medicationEnd = medication?.endDate;
        _medicationFrequency =
            medication?.frequency ?? MedicationFrequency.daily;
      }
    });
    _draftBaseline = _draftFingerprint();
  }

  void _closeEditor() => setState(() {
        _expandedForm = null;
        _expandedKey = null;
        _draftBaseline = null;
        _editingReminder = null;
        _editingMedication = null;
        _reminderTitleError = null;
        _medicationNameError = null;
        _medicationTimesError = null;
        _medicationDateError = null;
      });

  Widget _formPanel({required Widget child}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.goldSoft.withValues(alpha: .32),
          borderRadius: BorderRadius.circular(16),
          border:
              Border.all(color: AppTheme.bottomBarGold.withValues(alpha: .55)),
        ),
        child: child,
      );

  Widget _reminderForm() => _formPanel(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_editingReminder == null ? 'Add Reminder' : 'Edit Reminder',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          TextField(
              controller: _reminderTitle,
              decoration: _fieldDecoration('What should I remember? *',
                  error: _reminderTitleError)),
          const SizedBox(height: 10),
          TextField(
              controller: _reminderNotes,
              maxLines: 2,
              decoration: _fieldDecoration(
                'Optional notes (location/address, things to bring, other requirements)',
              )),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _pickReminderDate,
                  child: InputDecorator(
                    decoration: _fieldDecoration('Date'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 20),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _date(_reminderWhen),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _pickReminderTime,
                  child: InputDecorator(
                    decoration: _fieldDecoration('Time'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.schedule_outlined, size: 20),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _time(_reminderWhen),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<ReminderRecurrence>(
            initialValue: _reminderRecurrence,
            decoration: _fieldDecoration('Repeat frequency'),
            items: const [
              DropdownMenuItem(
                  value: ReminderRecurrence.none,
                  child: Text('Does not repeat')),
              DropdownMenuItem(
                  value: ReminderRecurrence.daily, child: Text('Daily')),
              DropdownMenuItem(
                  value: ReminderRecurrence.weekly, child: Text('Weekly')),
              DropdownMenuItem(
                  value: ReminderRecurrence.monthly, child: Text('Monthly')),
              DropdownMenuItem(
                  value: ReminderRecurrence.annually, child: Text('Annually')),
              DropdownMenuItem(
                  value: ReminderRecurrence.specificDays,
                  child: Text('Custom days')),
            ],
            onChanged: (value) => setState(
                () => _reminderRecurrence = value ?? ReminderRecurrence.none),
          ),
          if (_reminderRecurrence == ReminderRecurrence.specificDays)
            Wrap(spacing: 4, children: [
              for (var day = 1; day <= 7; day++)
                FilterChip(
                  label:
                      Text(const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][day - 1]),
                  selected: _reminderDays.contains(day),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      if (!_reminderDays.contains(day)) _reminderDays.add(day);
                    } else {
                      _reminderDays.remove(day);
                    }
                  }),
                )
            ]),
          const SizedBox(height: 12),
          DropdownButtonFormField<ReminderKind>(
            initialValue: _reminderKind,
            decoration: _fieldDecoration('Type'),
            items: const [
              DropdownMenuItem(
                  value: ReminderKind.task, child: Text('Reminder')),
              DropdownMenuItem(
                  value: ReminderKind.appointment, child: Text('Appointment')),
              DropdownMenuItem(
                  value: ReminderKind.birthday, child: Text('Birthday')),
            ],
            onChanged: (value) => setState(() {
              _reminderKind = value ?? ReminderKind.task;
              if (_reminderKind == ReminderKind.birthday) {
                _reminderRecurrence = ReminderRecurrence.annually;
                _reminderCategory = ReminderCategory.family;
              } else if (_reminderRecurrence == ReminderRecurrence.annually) {
                _reminderRecurrence = ReminderRecurrence.none;
              }
              if (_reminderKind == ReminderKind.appointment) {
                _reminderCategory = ReminderCategory.appointment;
              }
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<ReminderCategory>(
            initialValue: _reminderCategory,
            decoration: _fieldDecoration('Category'),
            items: [
              for (final category in ReminderCategory.values)
                DropdownMenuItem(
                    value: category, child: Text(_categoryLabel(category))),
            ],
            onChanged: (value) =>
                setState(() => _reminderCategory = value ?? _reminderCategory),
          ),
          const SizedBox(height: 2),
          if (_reminderKind != ReminderKind.task) ...[
            const SizedBox(height: 10),
            TextField(
                controller: _reminderLocation,
                decoration: _fieldDecoration('Location (optional)')),
            const SizedBox(height: 10),
            TextField(
                controller: _reminderPeople,
                decoration: _fieldDecoration('People involved (optional)')),
            const SizedBox(height: 8),
            const Align(
                alignment: Alignment.centerLeft,
                child: Text('Advance notifications')),
            Wrap(spacing: 8, children: [
              for (final option in const [
                (60, '1 hour before'),
                (1440, '1 day before'),
                (10080, '1 week before')
              ])
                FilterChip(
                  label: Text(option.$2),
                  selected: _advanceMinutes.contains(option.$1),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      if (!_advanceMinutes.contains(option.$1)) {
                        _advanceMinutes.add(option.$1);
                      }
                    } else {
                      _advanceMinutes.remove(option.$1);
                    }
                  }),
                )
            ]),
          ],
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Important'),
              value: _reminderPriority,
              onChanged: (value) => setState(() => _reminderPriority = value)),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Notify me'),
              value: _reminderNotify,
              onChanged: (value) => setState(() => _reminderNotify = value)),
          _formActions('Save Reminder', _saveReminder),
        ],
      ));

  Widget _medicationForm() => _formPanel(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
              _editingMedication == null ? 'Add Medication' : 'Edit Medication',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          TextField(
              controller: _medicationName,
              decoration: _fieldDecoration('Medication name *',
                  error: _medicationNameError)),
          const SizedBox(height: 10),
          TextField(
              controller: _medicationDosage,
              decoration: _fieldDecoration('Prescribed dosage')),
          const SizedBox(height: 10),
          DropdownButtonFormField<MedicationFrequency>(
            initialValue: _medicationFrequency,
            decoration: _fieldDecoration('Frequency'),
            items: const [
              DropdownMenuItem(
                  value: MedicationFrequency.daily, child: Text('Daily')),
              DropdownMenuItem(
                  value: MedicationFrequency.weekdays, child: Text('Weekdays')),
              DropdownMenuItem(
                  value: MedicationFrequency.weekends, child: Text('Weekends')),
              DropdownMenuItem(
                  value: MedicationFrequency.weekly, child: Text('Weekly')),
              DropdownMenuItem(
                  value: MedicationFrequency.monthly, child: Text('Monthly')),
            ],
            onChanged: (value) => setState(() =>
                _medicationFrequency = value ?? MedicationFrequency.daily),
          ),
          const SizedBox(height: 10),
          TextField(
              controller: _medicationTimes,
              decoration: _fieldDecoration(
                  'Reminder time(s) (HH:mm, comma separated)',
                  error: _medicationTimesError)),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final start = _medicationDateField(
                'Start Date',
                _medicationStart,
                (date) => setState(() {
                      _medicationStart = date;
                      _medicationDateError = null;
                    }));
            final end = _medicationDateField(
                'End Date (optional)',
                _medicationEnd,
                (date) => setState(() {
                      _medicationEnd = date;
                      _medicationDateError = null;
                    }),
                canClear: true);
            return constraints.maxWidth < 430
                ? Column(children: [start, const SizedBox(height: 8), end])
                : Row(children: [
                    Expanded(child: start),
                    const SizedBox(width: 10),
                    Expanded(child: end)
                  ]);
          }),
          if (_medicationDateError != null)
            Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_medicationDateError!,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12))),
          const SizedBox(height: 10),
          TextField(
              controller: _medicationInstructions,
              maxLines: 2,
              decoration: _fieldDecoration('Instructions (optional)')),
          const SizedBox(height: 10),
          TextField(
              controller: _medicationNotes,
              maxLines: 2,
              decoration: _fieldDecoration('Notes (optional)')),
          const SizedBox(height: 10),
          TextField(
              controller: _medicationClinician,
              decoration: _fieldDecoration('Prescribing clinician (optional)')),
          const SizedBox(height: 10),
          TextField(
              controller: _medicationRefill,
              decoration:
                  _fieldDecoration('Refill reminder (YYYY-MM-DD, optional)')),
          const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                  'Only enter information confirmed by the user or an authorised caregiver.',
                  style: TextStyle(fontSize: 12))),
          _formActions('Save Medication', _saveMedication),
        ],
      ));

  InputDecoration _fieldDecoration(String label, {String? error}) =>
      InputDecoration(
        labelText: label,
        errorText: error,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: BorderSide(color: AppTheme.ink.withValues(alpha: .16))),
      );

  Widget _medicationDateField(
          String label, DateTime? value, ValueChanged<DateTime?> onChanged,
          {bool canClear = false}) =>
      OutlinedButton(
        style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            alignment: Alignment.centerLeft,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13))),
        onPressed: () async {
          final picked = await showDatePicker(
              context: context,
              initialDate: value ?? _medicationStart ?? DateTime.now(),
              firstDate: DateTime(1900),
              lastDate: DateTime(2200));
          if (picked != null) onChanged(picked);
        },
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                Text(label, style: const TextStyle(fontSize: 12)),
                Text(value == null ? 'Select date' : _date(value),
                    overflow: TextOverflow.ellipsis)
              ])),
          if (canClear && value != null)
            IconButton(
                tooltip: 'Clear end date',
                onPressed: () => onChanged(null),
                icon: const Icon(Icons.clear, size: 18)),
          const Icon(Icons.calendar_today_outlined, size: 18),
        ]),
      );

  Widget _formActions(String saveLabel, VoidCallback save) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: _closeEditor,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.cancelButton,
                foregroundColor: AppTheme.ink,
                minimumSize: const Size(0, 48),
              ),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: save,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
              ),
              child: Text(_editingReminder != null || _editingMedication != null
                  ? 'Save Changes'
                  : saveLabel),
            ),
          ],
        ),
      );

  Future<void> _pickReminderDate() async {
    final picked = await showDatePicker(
        context: context,
        initialDate: _reminderWhen,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200));
    if (picked != null) {
      setState(() => _reminderWhen = DateTime(picked.year, picked.month,
          picked.day, _reminderWhen.hour, _reminderWhen.minute));
    }
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_reminderWhen));
    if (picked != null) {
      setState(() => _reminderWhen = DateTime(_reminderWhen.year,
          _reminderWhen.month, _reminderWhen.day, picked.hour, picked.minute));
    }
  }

  void _saveReminder() {
    if (_reminderTitle.text.trim().isEmpty) {
      setState(() => _reminderTitleError = 'Enter a reminder title.');
      return;
    }
    if (_reminderRecurrence == ReminderRecurrence.specificDays &&
        _reminderDays.isEmpty) {
      setState(() => _reminderTitleError = 'Choose at least one repeat day.');
      return;
    }
    final existing = _editingReminder;
    final now = DateTime.now();
    final saved = ReminderRecord(
      id: existing?.id ?? _uuid.v4(),
      text: _reminderTitle.text.trim(),
      description: _reminderNotes.text.trim(),
      kind: _reminderKind,
      category: _reminderCategory,
      scheduledAt: _reminderWhen,
      location: _reminderLocation.text.trim(),
      peopleInvolved: _reminderPeople.text
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toList(),
      advanceNotificationMinutes: _advanceMinutes,
      recurrence: _reminderKind == ReminderKind.birthday
          ? ReminderRecurrence.annually
          : _reminderRecurrence,
      recurrenceDays: _reminderDays,
      priority: _reminderPriority,
      done: existing?.done ?? false,
      active: true,
      notificationEnabled: _reminderNotify,
      snoozedUntil: existing?.snoozedUntil,
      snoozedOccurrenceKey: existing?.snoozedOccurrenceKey,
      completedOccurrenceKeys: existing?.completedOccurrenceKeys ?? const {},
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    final next = [..._reminders];
    final index = next.indexWhere((item) => item.id == saved.id);
    if (index < 0) {
      next.add(saved);
    } else {
      next[index] = saved;
    }
    _publishReminders(next);
    _closeEditor();
  }

  void _saveMedication() {
    if (_medicationName.text.trim().isEmpty) {
      setState(() => _medicationNameError = 'Enter a medication name.');
      return;
    }
    final parsedTimes = <int>[];
    for (final item in _medicationTimes.text.split(',')) {
      final value = item.trim();
      if (value.isEmpty) continue;
      final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value);
      if (match == null) {
        setState(
            () => _medicationTimesError = 'Use times such as 08:00, 20:30.');
        return;
      }
      final hour = int.parse(match.group(1)!);
      final minute = int.parse(match.group(2)!);
      if (hour > 23 || minute > 59) {
        setState(() => _medicationTimesError = 'Enter a valid time.');
        return;
      }
      parsedTimes.add(hour * 60 + minute);
    }
    if (_medicationStart != null &&
        _medicationEnd != null &&
        DateTime(_medicationEnd!.year, _medicationEnd!.month,
                _medicationEnd!.day)
            .isBefore(DateTime(_medicationStart!.year, _medicationStart!.month,
                _medicationStart!.day))) {
      setState(() => _medicationDateError =
          'End date must be on or after the start date.');
      return;
    }
    final existing = _editingMedication;
    final saved = MedicationRecord(
      id: existing?.id ?? _uuid.v4(),
      name: _medicationName.text.trim(),
      dosage: _medicationDosage.text.trim(),
      instructions: _medicationInstructions.text.trim(),
      frequency: _medicationFrequency,
      scheduledTimes: parsedTimes.toSet().toList()..sort(),
      startDate: _medicationStart,
      endDate: _medicationEnd,
      prescribingClinician: _medicationClinician.text.trim(),
      refillReminderDate: DateTime.tryParse(_medicationRefill.text.trim()),
      notes: _medicationNotes.text.trim(),
      logs: existing?.logs ?? const [],
      updatedAt: DateTime.now(),
    );
    final next = [..._medications];
    final index = next.indexWhere((item) => item.id == saved.id);
    if (index < 0) {
      next.add(saved);
    } else {
      next[index] = saved;
    }
    _publishMedications(next);
    _closeEditor();
  }

  void _complete(ReminderRecord reminder, DateTime date) {
    final key =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final completed = {...reminder.completedOccurrenceKeys};
    if (reminder.recurrence == ReminderRecurrence.none) {
      _publishReminders(_reminders
          .map((item) => item.id == reminder.id
              ? item.copyWith(done: !item.done, updatedAt: DateTime.now())
              : item)
          .toList());
    } else {
      if (completed.contains(key)) {
        completed.remove(key);
      } else {
        completed.add(key);
      }
      _publishReminders(_reminders
          .map((item) => item.id == reminder.id
              ? item.copyWith(
                  completedOccurrenceKeys: completed, updatedAt: DateTime.now())
              : item)
          .toList());
    }
  }

  Future<void> _snoozeReminder(ReminderRecord reminder) async {
    final due = reminder.scheduledAt ?? DateTime.now();
    final now = DateTime.now();
    final date = due.isBefore(now) ? now : due;
    final key =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    _publishReminders(_reminders
        .map((item) => item.id == reminder.id
            ? item.copyWith(
                snoozedUntil: now.add(const Duration(minutes: 10)),
                snoozedOccurrenceKey: key,
                updatedAt: now)
            : item)
        .toList());
  }

  void _deleteReminder(ReminderRecord reminder) => _publishReminders(
      _reminders.where((item) => item.id != reminder.id).toList());
  void _deleteMedication(MedicationRecord medication) => _publishMedications(
      _medications.where((item) => item.id != medication.id).toList());

  void _recordMedication(MedicationRecord medication, DateTime scheduledAt,
      MedicationLogStatus status) {
    final log = MedicationLog(
        id: _uuid.v4(),
        scheduledAt: scheduledAt,
        status: status,
        confirmedAt: DateTime.now(),
        snoozedUntil: status == MedicationLogStatus.snoozed
            ? DateTime.now().add(const Duration(minutes: 10))
            : null);
    final updated = medication
        .copyWith(logs: [...medication.logs, log], updatedAt: DateTime.now());
    _publishMedications(_medications
        .map((item) => item.id == medication.id ? updated : item)
        .toList());
  }

  void _showAll(List<UpcomingReminderItem> items) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
              title: const Text('Upcoming'),
              content: SizedBox(
                  width: 520,
                  child: ListView(shrinkWrap: true, children: [
                    for (final item in items) _upcomingTile(item)
                  ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'))
              ]));

  String _recurrenceLabel(ReminderRecord r) => switch (r.recurrence) {
        ReminderRecurrence.none => 'Does not repeat',
        ReminderRecurrence.daily => 'Every day',
        ReminderRecurrence.weekdays => 'Weekdays',
        ReminderRecurrence.weekends => 'Weekends',
        ReminderRecurrence.specificDays => 'Selected days',
        ReminderRecurrence.weekly => 'Every week',
        ReminderRecurrence.monthly => 'Every month',
        ReminderRecurrence.annually => 'Every year'
      };
  String _kindLabel(ReminderKind kind) => switch (kind) {
        ReminderKind.task => 'Reminder',
        ReminderKind.appointment => 'Appointment',
        ReminderKind.birthday => 'Birthday'
      };

  String _advanceLabel(ReminderRecord reminder) {
    if (reminder.advanceNotificationMinutes.isEmpty) return '';
    final values = reminder.advanceNotificationMinutes.map((minutes) {
      if (minutes % 10080 == 0) return '${minutes ~/ 10080} week before';
      if (minutes % 1440 == 0) return '${minutes ~/ 1440} day before';
      return '${minutes ~/ 60} hour before';
    }).join(', ');
    return ' · Early alerts: $values';
  }

  String _categoryLabel(ReminderCategory c) => switch (c) {
        ReminderCategory.personal => 'Personal',
        ReminderCategory.family => 'Family',
        ReminderCategory.household => 'Household',
        ReminderCategory.health => 'Health',
        ReminderCategory.appointment => 'Appointments',
        ReminderCategory.other => 'Other'
      };
  IconData _categoryIcon(ReminderCategory c) => switch (c) {
        ReminderCategory.personal => Icons.person_outline,
        ReminderCategory.family => Icons.family_restroom,
        ReminderCategory.household => Icons.home_outlined,
        ReminderCategory.health => Icons.favorite_border,
        ReminderCategory.appointment => Icons.event_outlined,
        ReminderCategory.other => Icons.notifications_none
      };

  IconData _reminderIcon(ReminderRecord reminder) => switch (reminder.kind) {
        ReminderKind.appointment => Icons.event_outlined,
        ReminderKind.birthday => Icons.cake_outlined,
        ReminderKind.task => _categoryIcon(reminder.category),
      };

  IconData _upcomingIcon(UpcomingReminderItem item) {
    if (item.isMedication || item.isRefill) return Icons.medication_outlined;
    return switch (item.kind) {
      ReminderKind.appointment => Icons.event_outlined,
      ReminderKind.birthday => Icons.cake_outlined,
      ReminderKind.task => _categoryIcon(item.category),
    };
  }

  String _date(DateTime? date) {
    if (date == null) return 'No date';
    return '${date.day}/${date.month}/${date.year}';
  }

  String _upcomingDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final today = DateUtils.dateOnly(DateTime.now());
    final dateOnly = DateUtils.dateOnly(date);
    final daysAway = dateOnly.difference(today).inDays;
    final monthDay = '${date.day} ${months[date.month - 1]}';
    if (daysAway == 0) return 'Today, $monthDay';
    if (daysAway == 1) return 'Tomorrow, $monthDay';
    if (daysAway == 2) return 'Day After Tomorrow, $monthDay';
    return date.year == today.year ? monthDay : '$monthDay ${date.year}';
  }

  String _time(DateTime? date) {
    if (date == null) return 'No time';
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    return '$hour:${date.minute.toString().padLeft(2, '0')} ${date.hour < 12 ? 'AM' : 'PM'}';
  }

  String _isoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
