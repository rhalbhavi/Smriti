import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data/supabase_runtime.dart';
import '../../core/services/family_circle_service.dart';

class FamilyCircleScreen extends StatefulWidget {
  const FamilyCircleScreen({
    super.key,
    this.syncRevision = 0,
    this.onConnectionsChanged,
  });
  final int syncRevision;
  final VoidCallback? onConnectionsChanged;
  @override
  State<FamilyCircleScreen> createState() => _FamilyCircleScreenState();
}

class _FamilyCircleScreenState extends State<FamilyCircleScreen> {
  final _service = FamilyCircleService();
  final _joinController = TextEditingController();
  List<FamilyCircleMembership> _memberships = [];
  List<CaregiverConnection> _connections = [];
  bool _loading = true;
  bool _working = false;
  bool _sharingLocation = false;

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
      var connections = <CaregiverConnection>[];
      var locations = <Map<String, dynamic>>[];
      try {
        connections = await _service.loadCaregiverConnections();
        locations = await _service.loadSharedLocations();
      } catch (_) {
        // Existing Family Circle screens remain available while the additive
        // caregiver migration is pending in a deployment.
      }
      final userId = SupabaseRuntime.client?.auth.currentUser?.id;
      if (mounted) {
        setState(() {
          _memberships = result;
          _connections = connections;
          _sharingLocation = locations.any(
            (row) => row['recipient_id'] == userId,
          );
        });
        widget.onConnectionsChanged?.call();
      }
    } catch (_) {
      _message(
        'Could not load Family Circle. Check your connection and try again.',
      );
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
          decoration: const InputDecoration(labelText: 'Circle name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    await _run(() async {
      await _service.create(name);
      await _load();
    });
  }

  Future<void> _invite(FamilyCircleMembership membership) async {
    final inviteCaregiver = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create a care invite'),
        content: const Text(
          'Choose the role for the person receiving this code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Care recipient'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Caregiver'),
          ),
        ],
      ),
    );
    if (inviteCaregiver == null) return;
    await _run(() async {
      final code = await _service.createCaregiverInvite(
        membership.circleId,
        inviteCaregiver: inviteCaregiver,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Invite code'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Share this with the ${inviteCaregiver ? 'caregiver' : 'care recipient'}. It expires in 7 days and can be used once. Access stays pending until the care recipient accepts.',
              ),
              const SizedBox(height: 16),
              SelectableText(
                code,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Copy code'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _join() async {
    final code = _joinController.text.trim().toUpperCase();
    if (code.length != 12) {
      _message('Enter the 12-character invite code.');
      return;
    }
    await _run(() async {
      await _service.redeemCaregiverInvite(code);
      _joinController.clear();
      await _load();
      _message(
        'Invite redeemed. The care recipient must accept the connection before any data is shared.',
      );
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
          'This removes “${membership.name}”, its invitations, members, and explicitly shared items.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete circle'),
          ),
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
        'That action could not be completed. Check your connection and try again.',
      );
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
          child: Text('Sign in to create or join a Family Circle.'),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
      children: [
        Text(
          'Family Circle',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Membership does not share private reminders, medication details, chats, or photos. Share content only through an explicit share action.',
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Icon(
              _sharingLocation
                  ? Icons.location_on
                  : Icons.location_off_outlined,
            ),
            title: const Text('Circle location sharing'),
            subtitle: Text(
              _sharingLocation
                  ? 'Your current location is available to caregivers with location permission.'
                  : 'Location is off. Device location is requested only when you choose to share it.',
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Location sharing options',
              onSelected: (value) => value == 'share'
                  ? _shareCurrentLocation()
                  : _stopLocationSharing(),
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'share',
                  child: Text('Share current location'),
                ),
                if (_sharingLocation)
                  const PopupMenuItem(
                    value: 'stop',
                    child: Text('Stop sharing'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _working ? null : _create,
          icon: const Icon(Icons.add),
          label: const Text('Create a circle'),
        ),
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
              icon: const Icon(Icons.login),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text('Your circles', style: Theme.of(context).textTheme.titleLarge),
        if (_loading || _working) const LinearProgressIndicator(),
        if (!_loading && _memberships.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('You have not joined a Family Circle.'),
          ),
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
                  if (action == 'reminder') _shareReminder(item);
                  if (action == 'checkin') _postCheckin(item);
                  if (action == 'messages') _openCircleMessages(item);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'shared',
                    child: Text('View shared items'),
                  ),
                  const PopupMenuItem(
                    value: 'reminder',
                    child: Text('Share a care reminder'),
                  ),
                  const PopupMenuItem(
                    value: 'checkin',
                    child: Text('Post a check-in'),
                  ),
                  if (_connections.any(
                    (connection) =>
                        connection.circleId == item.circleId &&
                        connection.isRecipient &&
                        connection.status == 'active' &&
                        connection.shareMessages,
                  ))
                    const PopupMenuItem(
                      value: 'messages',
                      child: Text('Circle Messages'),
                    ),
                  if (item.role == 'owner')
                    const PopupMenuItem(
                      value: 'invite',
                      child: Text('Create invite code'),
                    ),
                  const PopupMenuItem(
                    value: 'leave',
                    child: Text('Leave circle'),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 20),
        Text('Care connections', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        const Text(
          'Only accepted connections can share data. You can change or revoke each permission at any time.',
        ),
        if (_connections.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Text('No caregiver connections yet.'),
          ),
        for (final connection in _connections)
          Card(
            child: ListTile(
              leading: Icon(
                connection.isRecipient
                    ? Icons.volunteer_activism_outlined
                    : Icons.person_outline,
              ),
              title: Text(connection.displayName),
              subtitle: Text(
                '${connection.isRecipient ? 'Care recipient' : 'Caregiver'} · ${connection.status}',
              ),
              trailing: connection.status == 'pending' && connection.isRecipient
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Decline connection',
                          onPressed: _working
                              ? null
                              : () => _connectionAction(
                                  () => _service.respondToConnection(
                                    connection.id,
                                    accept: false,
                                  ),
                                ),
                          icon: const Icon(Icons.close),
                        ),
                        IconButton(
                          tooltip: 'Accept connection',
                          onPressed: _working
                              ? null
                              : () => _connectionAction(
                                  () => _service.respondToConnection(
                                    connection.id,
                                    accept: true,
                                  ),
                                ),
                          icon: const Icon(Icons.check),
                        ),
                      ],
                    )
                  : connection.status == 'active' && connection.isRecipient
                  ? IconButton(
                      tooltip: 'Sharing permissions',
                      onPressed: _working
                          ? null
                          : () => _editPermissions(connection),
                      icon: const Icon(Icons.tune),
                    )
                  : connection.status == 'active'
                  ? IconButton(
                      tooltip: 'Leave care connection',
                      onPressed: _working
                          ? null
                          : () => _connectionAction(
                              () => _service.revokeConnection(connection.id),
                            ),
                      icon: const Icon(Icons.link_off),
                    )
                  : null,
            ),
          ),
      ],
    );
  }

  Future<void> _shareCurrentLocation() async {
    await _run(() async {
      await _service.shareCurrentLocation();
      await _load();
      _message(
        'Your current location was shared with caregivers who have location permission.',
      );
    });
  }

  Future<void> _stopLocationSharing() async {
    await _run(() async {
      await _service.stopLocationSharing();
      await _load();
      _message('Location sharing stopped.');
    });
  }

  Future<void> _shareReminder(FamilyCircleMembership membership) async {
    final titleController = TextEditingController();
    final detailsController = TextEditingController();
    var kind = 'reminder';
    final submit = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Share a care reminder'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Reminder'),
              ),
              TextField(
                controller: detailsController,
                decoration: const InputDecoration(
                  labelText: 'Details (optional)',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(value: 'reminder', child: Text('Reminder')),
                  DropdownMenuItem(
                    value: 'medication',
                    child: Text('Medication status'),
                  ),
                  DropdownMenuItem(value: 'event', child: Text('Event')),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => kind = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Share'),
            ),
          ],
        ),
      ),
    );
    final title = titleController.text.trim();
    final details = detailsController.text.trim();
    titleController.dispose();
    detailsController.dispose();
    if (submit != true || title.isEmpty) return;
    await _run(() async {
      await _service.shareReminder(
        circleId: membership.circleId,
        title: title,
        details: details,
        kind: kind,
      );
      _message(
        'Shared. Only caregivers with the matching permission can view it.',
      );
    });
  }

  Future<void> _postCheckin(FamilyCircleMembership membership) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('How are you doing?'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'doing_well'),
            child: const Text('Doing well'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'would_like_contact'),
            child: const Text('I would like someone to contact me'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'need_support'),
            child: const Text('I would like support'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    await _run(() async {
      await _service.postCheckin(circleId: membership.circleId, state: choice);
      _message('Check-in shared with caregivers who have check-in access.');
    });
  }

  Future<void> _openCircleMessages(FamilyCircleMembership membership) async {
    await showDialog<void>(
      context: context,
      builder: (context) => CircleMessagesDialog(
        service: _service,
        circleId: membership.circleId,
        circleName: membership.name,
      ),
    );
  }

  Future<void> _connectionAction(Future<void> Function() action) =>
      _run(() async {
        await action();
        await _load();
      });

  Future<void> _editPermissions(CaregiverConnection connection) async {
    var phone = connection.sharePhone;
    var reminders = connection.shareReminders;
    var medication = connection.shareMedicationStatus;
    var checkins = connection.shareCheckins;
    var messages = connection.shareMessages;
    var location = connection.shareLocation;
    var profile = connection.shareProfile;
    var aiSummaries = connection.shareAiSummaries;
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Share with ${connection.displayName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('Profile name'),
                  value: profile,
                  onChanged: (v) => setDialogState(() => profile = v),
                ),
                SwitchListTile(
                  title: const Text('Phone number'),
                  value: phone,
                  onChanged: (v) => setDialogState(() => phone = v),
                ),
                SwitchListTile(
                  title: const Text('Reminders'),
                  value: reminders,
                  onChanged: (v) => setDialogState(() => reminders = v),
                ),
                SwitchListTile(
                  title: const Text('Medication status'),
                  value: medication,
                  onChanged: (v) => setDialogState(() => medication = v),
                ),
                SwitchListTile(
                  title: const Text('Check-ins'),
                  value: checkins,
                  onChanged: (v) => setDialogState(() => checkins = v),
                ),
                SwitchListTile(
                  title: const Text('Circle messages'),
                  value: messages,
                  onChanged: (v) => setDialogState(() => messages = v),
                ),
                SwitchListTile(
                  title: const Text('Location'),
                  value: location,
                  onChanged: (v) => setDialogState(() => location = v),
                ),
                SwitchListTile(
                  title: const Text('AI summaries'),
                  value: aiSummaries,
                  onChanged: (v) => setDialogState(() => aiSummaries = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (save != true) return;
    await _run(() async {
      await _service.updateConnectionPermissions(
        connection,
        sharePhone: phone,
        shareReminders: reminders,
        shareMedicationStatus: medication,
        shareCheckins: checkins,
        shareMessages: messages,
        shareLocation: location,
        shareProfile: profile,
        shareAiSummaries: aiSummaries,
      );
      await _load();
    });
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
                : ListView(
                    shrinkWrap: true,
                    children: [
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
                                ? Image.memory(
                                    item.photoBytes!,
                                    height: 220,
                                    fit: BoxFit.contain,
                                  )
                                : Text(item.content),
                          ),
                        ),
                    ],
                  ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (_) {
      _message(
        'Could not load shared items. Check your connection and try again.',
      );
    }
  }
}

class CircleMessagesDialog extends StatefulWidget {
  const CircleMessagesDialog({super.key, 
    required this.service,
    required this.circleId,
    required this.circleName,
  });
  final FamilyCircleService service;
  final String circleId;
  final String circleName;

  @override
  State<CircleMessagesDialog> createState() => _CircleMessagesDialogState();
}

class _CircleMessagesDialogState extends State<CircleMessagesDialog> {
  final _controller = TextEditingController();
  late Future<List<Map<String, dynamic>>> _messages;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _messages = widget.service.loadCircleMessages(widget.circleId);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.service.sendCircleMessage(widget.circleId, text);
      _controller.clear();
      setState(
        () => _messages = widget.service.loadCircleMessages(widget.circleId),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Message could not be sent. Check sharing permissions and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('${widget.circleName} · Circle Messages'),
    content: SizedBox(
      width: 500,
      height: 420,
      child: Column(
        children: [
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _messages,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Circle Messages could not be loaded.'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.data!.isEmpty) {
                  return const Center(child: Text('No messages yet.'));
                }
                final userId = SupabaseRuntime.client?.auth.currentUser?.id;
                return ListView(
                  children: [
                    for (final message in snapshot.data!)
                      Align(
                        alignment: message['sender_id'] == userId
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  message['sender_id'] == userId
                                      ? 'You'
                                      : 'Circle member',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                Text(message['body'] as String? ?? ''),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Write a message',
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Send Circle Message',
                onPressed: _sending ? null : _send,
                icon: const Icon(Icons.send),
              ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}
