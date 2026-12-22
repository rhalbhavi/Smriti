import 'package:flutter/material.dart';

class _Reminder {
  _Reminder(this.text);
  final String text;
  bool done = false;
}

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});
  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  final List<_Reminder> _items = [];
  @override
  Widget build(BuildContext context) {
    final pending = _items.where((item) => !item.done).toList();
    final completed = _items.where((item) => item.done).toList();
    return ListView(padding: const EdgeInsets.all(20), children: [
      Row(children: [
        Expanded(
            child: Text('Reminders',
                style: Theme.of(context).textTheme.headlineMedium)),
        FilledButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: const Text('Add reminder'))
      ]),
      const SizedBox(height: 16),
      if (_items.isEmpty)
        const Card(
            child: Padding(
                padding: EdgeInsets.all(22),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.notifications_none, size: 42),
                      SizedBox(height: 12),
                      Text('A gentle nudge, when you need one',
                          style: TextStyle(
                              fontSize: 21, fontWeight: FontWeight.w700)),
                      SizedBox(height: 8),
                      Text(
                          'Add a reminder for something you would like to remember.')
                    ])))
      else ...[
        if (pending.isNotEmpty) ...[
          Text('To do', style: Theme.of(context).textTheme.titleLarge),
          for (final item in pending) _reminderTile(item)
        ],
        if (completed.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Completed', style: Theme.of(context).textTheme.titleLarge),
          for (final item in completed) _reminderTile(item)
        ],
      ],
      const SizedBox(height: 8),
      const Text(
          'Reminders are kept for this session. Notifications and account sync are not connected yet.'),
    ]);
  }

  Widget _reminderTile(_Reminder item) => Card(
      child: CheckboxListTile(
          value: item.done,
          onChanged: (value) => setState(() => item.done = value ?? false),
          title: Text(item.text),
          secondary: IconButton(
              tooltip: 'Delete reminder',
              onPressed: () => setState(() => _items.remove(item)),
              icon: const Icon(Icons.delete_outline))));

  Future<void> _add() async {
    final title = await showDialog<String>(
        context: context, builder: (_) => const _ReminderDialog());
    if (title != null && title.isNotEmpty && mounted) {
      setState(() => _items.add(_Reminder(title)));
    }
  }
}

class _ReminderDialog extends StatefulWidget {
  const _ReminderDialog();
  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<_ReminderDialog> {
  final _controller = TextEditingController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add reminder'),
        content: TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 160,
            decoration: const InputDecoration(
                labelText: 'What would you like to remember?')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, _controller.text.trim()),
              child: const Text('Save'))
        ],
      );
}
