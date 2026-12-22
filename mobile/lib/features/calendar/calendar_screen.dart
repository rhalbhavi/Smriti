import 'package:flutter/material.dart';

class _Event {
  const _Event(
      {required this.title,
      required this.date,
      required this.time,
      this.note = ''});
  final String title;
  final DateTime date;
  final TimeOfDay time;
  final String note;
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final List<_Event> _events = [];

  @override
  Widget build(BuildContext context) {
    final events = [..._events]..sort((a, b) => DateTime(
            a.date.year, a.date.month, a.date.day, a.time.hour, a.time.minute)
        .compareTo(DateTime(b.date.year, b.date.month, b.date.day, b.time.hour,
            b.time.minute)));
    return ListView(padding: const EdgeInsets.all(20), children: [
      Row(children: [
        Expanded(
            child: Text('Calendar',
                style: Theme.of(context).textTheme.headlineMedium)),
        FilledButton.icon(
            onPressed: _addEvent,
            icon: const Icon(Icons.add),
            label: const Text('Add event'))
      ]),
      const SizedBox(height: 16),
      if (events.isEmpty)
        const Card(
            child: Padding(
                padding: EdgeInsets.all(22),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.calendar_month_outlined, size: 42),
                      SizedBox(height: 12),
                      Text('Your plans will appear here',
                          style: TextStyle(
                              fontSize: 21, fontWeight: FontWeight.w700)),
                      SizedBox(height: 8),
                      Text('Add appointments and events when you are ready.')
                    ])))
      else
        ...events.map((event) => Card(
            child: ListTile(
                leading: const Icon(Icons.event_outlined),
                title: Text(event.title),
                subtitle: Text(
                    '${_dateLabel(event.date)} · ${event.time.format(context)}${event.note.isEmpty ? '' : '\n${event.note}'}'),
                isThreeLine: event.note.isNotEmpty,
                trailing: IconButton(
                    tooltip: 'Delete event',
                    onPressed: () => _delete(event),
                    icon: const Icon(Icons.delete_outline))))),
      const SizedBox(height: 8),
      const Text(
          'Events are kept for this session until secure account storage is connected.'),
    ]);
  }

  Future<void> _addEvent() async {
    final result = await showDialog<_Event>(
        context: context, builder: (context) => const _EventDialog());
    if (result != null && mounted) setState(() => _events.add(result));
  }

  Future<void> _delete(_Event event) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Delete this event?'),
                content: Text('Remove “${event.title}” from this session?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Keep')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Delete'))
                ]));
    if (confirmed == true) setState(() => _events.remove(event));
  }

  String _dateLabel(DateTime date) => '${date.day}/${date.month}/${date.year}';
}

class _EventDialog extends StatefulWidget {
  const _EventDialog();
  @override
  State<_EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<_EventDialog> {
  final _title = TextEditingController();
  final _note = TextEditingController();
  DateTime? _date;
  TimeOfDay? _time;
  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Add calendar event'),
          content: SizedBox(
              width: 440,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: _title,
                    autofocus: true,
                    maxLength: 120,
                    decoration:
                        const InputDecoration(labelText: 'What is happening?')),
                TextField(
                    controller: _note,
                    maxLength: 500,
                    decoration:
                        const InputDecoration(labelText: 'Note (optional)')),
                Row(children: [
                  Expanded(
                      child: TextButton.icon(
                          onPressed: _chooseDate,
                          icon: const Icon(Icons.calendar_today),
                          label: Text(_date == null
                              ? 'Choose date'
                              : '${_date!.day}/${_date!.month}/${_date!.year}'))),
                  Expanded(
                      child: TextButton.icon(
                          onPressed: _chooseTime,
                          icon: const Icon(Icons.schedule),
                          label: Text(_time?.format(context) ?? 'Choose time')))
                ])
              ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed:
                    _title.text.trim().isEmpty || _date == null || _time == null
                        ? null
                        : () => Navigator.pop(
                            context,
                            _Event(
                                title: _title.text.trim(),
                                date: _date!,
                                time: _time!,
                                note: _note.text.trim())),
                child: const Text('Save'))
          ]);

  Future<void> _chooseDate() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
        context: context,
        initialDate: today,
        firstDate: DateTime(today.year - 1),
        lastDate: DateTime(today.year + 20));
    if (picked != null) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day));
    }
  }

  Future<void> _chooseTime() async {
    final picked =
        await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (picked != null) setState(() => _time = picked);
  }
}
