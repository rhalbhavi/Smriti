import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data/supabase_runtime.dart';
import '../../core/services/family_circle_service.dart';

class FamilyCircleScreen extends StatefulWidget {
  const FamilyCircleScreen({super.key, this.syncRevision = 0});
  final int syncRevision;
  @override
  State<FamilyCircleScreen> createState() => _FamilyCircleScreenState();
}

class _FamilyCircleScreenState extends State<FamilyCircleScreen> {
  final _service = FamilyCircleService();
  final _joinController = TextEditingController();
  List<FamilyCircleMembership> _memberships = [];
  bool _loading = true;
  bool _working = false;

  @override
  void didUpdateWidget(covariant FamilyCircleScreen oldWidget) {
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

  @override
  void dispose() {
    _joinController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final result = await _service.load();
      if (mounted) {
        setState(() => _memberships = result);
      }
    } catch (_) {
      _message(
          'Could not load Family Circle. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _create() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Create a Family Circle'),
              content: TextField(
                  controller: controller,
                  autofocus: true,
                  maxLength: 100,
                  decoration: const InputDecoration(labelText: 'Circle name')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, controller.text.trim()),
                    child: const Text('Create')),
              ],
            ));
    controller.dispose();
    if (name == null || name.isEmpty) return;
    await _run(() async {
      await _service.create(name);
      await _load();
    });
  }

  Future<void> _invite(FamilyCircleMembership membership) async {
    await _run(() async {
      final code = await _service.createInvite(membership.circleId);
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('Invite code'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text(
                      'Share this code with the person you want to invite. It expires in 7 days and can be used once.'),
                  const SizedBox(height: 16),
                  SelectableText(code,
                      style: Theme.of(context).textTheme.headlineSmall),
                ]),
                actions: [
                  TextButton(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: code));
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Copy code')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Done')),
                ],
              ));
    });
  }

  Future<void> _join() async {
    final code = _joinController.text.trim().toUpperCase();
    if (code.length != 12) {
      _message('Enter the 12-character invite code.');
      return;
    }
    await _run(() async {
      await _service.join(code);
      _joinController.clear();
      await _load();
      _message('You joined the Family Circle.');
    });
  }

  Future<void> _leave(FamilyCircleMembership membership) async {
    if (membership.role == 'owner') {
      await _deleteCircle(membership);
      return;
    }
    await _run(() async {
      await _service.leave(membership.circleId);
      await _load();
    });
  }

  Future<void> _deleteCircle(FamilyCircleMembership membership) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Family Circle?'),
        content: Text(
            'This removes “${membership.name}”, its invitations, members, and explicitly shared items.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete circle')),
        ],
      ),
    );
    if (confirm != true) return;
    await _run(() async {
      await _service.deleteCircle(membership.circleId);
      await _load();
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await action();
    } catch (_) {
      _message(
          'That action could not be completed. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (SupabaseRuntime.client?.auth.currentUser == null) {
      return const Center(
          child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                  'Sign in to create or join a Family Circle. Guest data stays private on this device.')));
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Family Circle', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      const Text(
          'Membership does not share private reminders, medication details, chats, or photos. Share content only through an explicit share action.'),
      const SizedBox(height: 16),
      FilledButton.icon(
          onPressed: _working ? null : _create,
          icon: const Icon(Icons.add),
          label: const Text('Create a circle')),
      const SizedBox(height: 12),
      TextField(
        controller: _joinController,
        maxLength: 12,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(
            labelText: 'Invite code',
            suffixIcon: IconButton(
                tooltip: 'Join Family Circle',
                onPressed: _working ? null : _join,
                icon: const Icon(Icons.login))),
      ),
      const SizedBox(height: 8),
      Text('Your circles', style: Theme.of(context).textTheme.titleLarge),
      if (_loading || _working) const LinearProgressIndicator(),
      if (!_loading && _memberships.isEmpty)
        const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('You have not joined a Family Circle.')),
      for (final item in _memberships)
        Card(
            child: ListTile(
          leading: const Icon(Icons.family_restroom_outlined),
          title: Text(item.name),
          subtitle: Text(item.role == 'owner' ? 'Owner' : 'Member'),
          trailing: PopupMenuButton<String>(
              onSelected: (action) {
                if (action == 'invite') _invite(item);
                if (action == 'leave') _leave(item);
                if (action == 'shared') _viewShared(item);
              },
              itemBuilder: (_) => [
                    const PopupMenuItem(
                        value: 'shared', child: Text('View shared items')),
                    if (item.role == 'owner')
                      const PopupMenuItem(
                          value: 'invite', child: Text('Create invite code')),
                    const PopupMenuItem(
                        value: 'leave', child: Text('Leave circle')),
                  ]),
        )),
    ]);
  }

  Future<void> _viewShared(FamilyCircleMembership membership) async {
    try {
      final items = await _service.loadSharedItems(membership.circleId);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${membership.name} shared items'),
          content: SizedBox(
            width: 480,
            child: items.isEmpty
                ? const Text('Nothing has been shared with this circle yet.')
                : ListView(shrinkWrap: true, children: [
                    for (final item in items)
                      Card(
                        child: ListTile(
                          leading: Icon(switch (item.itemType) {
                            'photo' => Icons.photo_outlined,
                            'event' => Icons.event_outlined,
                            _ => Icons.book_outlined,
                          }),
                          title: Text(item.title),
                          subtitle: item.photoBytes != null
                              ? Image.memory(item.photoBytes!,
                                  height: 220, fit: BoxFit.contain)
                              : Text(item.content),
                        ),
                      ),
                  ]),
          ),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close')),
          ],
        ),
      );
    } catch (_) {
      _message(
          'Could not load shared items. Check your connection and try again.');
    }
  }
}
