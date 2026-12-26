import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/calendar_event.dart';
import '../../core/services/calendar_repository.dart';
import '../../core/services/family_circle_service.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, this.syncRevision = 0});
  final int syncRevision;
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static const _uuid = Uuid();
  final _repository = CalendarRepository();
  final _familyCircleService = FamilyCircleService();
  List<CalendarEvent> _events = [];
  List<CalendarEventConflict> _conflicts = [];
  bool _loading = true;
  DateTime _selectedDate = DateTime.now();

  @override
  void didUpdateWidget(covariant CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.syncRevision != oldWidget.syncRevision) {
      _load();
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final events = await _repository.load();
    if (!mounted) return;
    setState(() {
      _events = events;
      _conflicts = [..._repository.conflicts];
      _loading = false;
    });
  }

  Future<void> _save() async {
    await _repository.save(_events);
    if (mounted) setState(() {});
  }

  Future<void> _edit([CalendarEvent? event]) async {
    final title = TextEditingController(text: event?.title ?? '');
    final note = TextEditingController(text: event?.note ?? '');
    var startsAt =
        event?.startsAt ??
        DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day, 9);
    var endsAt = event?.endsAt;
    final result = await showDialog<CalendarEvent>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, dialogSetState) {
        Future<void> chooseDate() async {
          final value = await showDatePicker(
            context: context,
            initialDate: startsAt,
            firstDate: DateTime(1900),
            lastDate: DateTime(2200),
          );
          if (value != null) {
            dialogSetState(() => startsAt = DateTime(value.year, value.month,
                value.day, startsAt.hour, startsAt.minute));
          }
        }

        Future<void> chooseTime() async {
          final value = await showTimePicker(
            context: context,
            initialTime: TimeOfDay.fromDateTime(startsAt),
          );
          if (value != null) {
            dialogSetState(() => startsAt = DateTime(startsAt.year,
                startsAt.month, startsAt.day, value.hour, value.minute));
          }
        }

        return AlertDialog(
          title: Text(event == null ? 'Add calendar event' : 'Edit event'),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: title,
                autofocus: true,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Event name')),
            TextField(
                controller: note,
                maxLength: 4000,
                maxLines: 2,
                decoration:
                    const InputDecoration(labelText: 'Note (optional)')),
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_month),
                title: Text(MaterialLocalizations.of(context)
                    .formatMediumDate(startsAt)),
                onTap: chooseDate),
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule),
                title: Text(TimeOfDay.fromDateTime(startsAt).format(context)),
                onTap: chooseTime),
            if (endsAt != null)
              TextButton.icon(
                  onPressed: () => dialogSetState(() => endsAt = null),
                  icon: const Icon(Icons.clear),
                  label: const Text('Remove end time')),
            if (endsAt == null)
              TextButton.icon(
                  onPressed: () => dialogSetState(
                      () => endsAt = startsAt.add(const Duration(hours: 1))),
                  icon: const Icon(Icons.add),
                  label: const Text('Add end time')),
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () {
                  final value = title.text.trim();
                  if (value.isEmpty) return;
                  Navigator.pop(
                      context,
                      CalendarEvent(
                          id: event?.id ?? _uuid.v4(),
                          title: value,
                          startsAt: startsAt,
                          endsAt: endsAt,
                          note: note.text.trim(),
                          updatedAt: DateTime.now()));
                },
                child: const Text('Save')),
          ],
        );
      }),
    );
    title.dispose();
    note.dispose();
    if (result == null || !mounted) return;
    setState(() {
      final index = _events.indexWhere((item) => item.id == result.id);
      if (index == -1) {
        _events.add(result);
      } else {
        _events[index] = result;
      }
      _events.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    });
    await _save();
  }

  Future<void> _delete(CalendarEvent event) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete event?'),
        content: Text('Delete “${event.title}”?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _events.removeWhere((item) => item.id == event.id));
    await _save();
  }

  Future<void> _reviewConflict(CalendarEventConflict conflict) async {
    final chosen = await showDialog<CalendarEvent>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose an event version'),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'This event changed on more than one device. Choose the version to keep.'),
            const SizedBox(height: 12),
            for (final option in [
              conflict.localVersion,
              conflict.remoteVersion
            ])
              Card(
                  child: ListTile(
                title: Text(option.title),
                subtitle: Text(
                    '${MaterialLocalizations.of(context).formatMediumDate(option.startsAt)} · ${TimeOfDay.fromDateTime(option.startsAt).format(context)}${option.note.isEmpty ? '' : '\n${option.note}'}'),
                onTap: () => Navigator.pop(context, option),
              )),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Decide later'))
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      final index = _events.indexWhere((item) => item.id == chosen.id);
      if (index >= 0) _events[index] = chosen;
      _conflicts.removeWhere((item) => item.id == conflict.id);
    });
    await _save();
    await _repository.clearConflict(conflict.id);
  }

  Future<void> _shareEvent(CalendarEvent event) async {
    try {
      final circles = await _familyCircleService.load();
      if (!mounted) return;
      if (circles.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Create or join a Family Circle before sharing.')));
        return;
      }
      final circle = await showDialog<FamilyCircleMembership>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Share a copy of this event'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'Only the event details you choose here are copied to the circle.'),
            for (final item in circles)
              ListTile(
                  title: Text(item.name),
                  onTap: () => Navigator.pop(context, item)),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'))
          ],
        ),
      );
      if (!mounted || circle == null) return;
      final details =
          '${MaterialLocalizations.of(context).formatMediumDate(event.startsAt)} · ${TimeOfDay.fromDateTime(event.startsAt).format(context)}${event.note.isEmpty ? '' : '\n${event.note}'}';
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirm event sharing'),
          content: Text(
              'Share “${event.title}” and these details with ${circle.name}?\n\n$details'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Share copy')),
          ],
        ),
      );
      if (!mounted || confirm != true) return;
      await _familyCircleService.shareCalendarEvent(
        circleId: circle.circleId,
        eventId: event.id,
        title: event.title,
        details: details,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Event shared with ${circle.name}.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Could not share this event. Check your connection and try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dayEvents = _events
        .where((event) => DateUtils.isSameDay(event.startsAt, _selectedDate))
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Calendar',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              IconButton(
                tooltip: 'Add event',
                onPressed: () => _edit(),
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                  children: [
                    CalendarDatePicker(
                      initialDate: _selectedDate,
                      firstDate: DateTime(1900, 1, 1),
                      lastDate: DateTime(2200, 12, 31),
                      currentDate: DateTime.now(),
                      onDateChanged: (date) =>
                          setState(() => _selectedDate = date),
                      onDisplayedMonthChanged: (date) {
                        final maxDay = DateUtils.getDaysInMonth(
                          date.year,
                          date.month,
                        );
                        setState(() {
                          _selectedDate = DateTime(
                            date.year,
                            date.month,
                            _selectedDate.day.clamp(1, maxDay).toInt(),
                          );
                        });
                      },
                    ),
                    for (final conflict in _conflicts)
                      Card(
                        color: Theme.of(context).colorScheme.tertiaryContainer,
                        child: ListTile(
                          leading: const Icon(Icons.sync_problem_outlined),
                          title: const Text('Event changed on multiple devices'),
                          subtitle: Text(conflict.localVersion.title),
                          trailing: TextButton(
                            onPressed: () => _reviewConflict(conflict),
                            child: const Text('Review'),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                      child: Text(
                        'Events on ${MaterialLocalizations.of(context).formatMediumDate(_selectedDate)}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (dayEvents.isEmpty)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.event_available_outlined),
                          title: const Text('No events on this day.'),
                          trailing: TextButton.icon(
                            onPressed: () => _edit(),
                            icon: const Icon(Icons.add),
                            label: const Text('Add event'),
                          ),
                        ),
                      )
                    else
                      for (final event in dayEvents)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.event_outlined),
                            title: Text(event.title),
                            subtitle: Text(
                              '${MaterialLocalizations.of(context).formatMediumDate(event.startsAt)} · ${TimeOfDay.fromDateTime(event.startsAt).format(context)}${event.note.isEmpty ? '' : '\n${event.note}'}',
                            ),
                            isThreeLine: event.note.isNotEmpty,
                            onTap: () => _edit(event),
                            trailing: PopupMenuButton<String>(
                              onSelected: (action) {
                                if (action == 'share') _shareEvent(event);
                                if (action == 'delete') _delete(event);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'share',
                                  child: Text('Share with Family Circle'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete event'),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
        ),
      ],
    );
  }
}
