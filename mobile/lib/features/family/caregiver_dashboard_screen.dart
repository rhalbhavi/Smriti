import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/supabase_runtime.dart';
import '../../core/services/family_circle_service.dart';
import 'caregiver_circle_map_card.dart';
import 'family_circle_screen.dart';

class CaregiverDashboardScreen extends StatefulWidget {
  const CaregiverDashboardScreen({super.key});

  @override
  State<CaregiverDashboardScreen> createState() =>
      _CaregiverDashboardScreenState();
}

class _CaregiverDashboardScreenState extends State<CaregiverDashboardScreen> {
  final _service = FamilyCircleService();
  bool _loading = true;
  String? _error;
  List<CaregiverConnection> _people = const [];
  List<CircleCareRecord> _reminders = const [];
  List<CircleCareRecord> _checkins = const [];
  List<Map<String, dynamic>> _locations = const [];
  List<Map<String, dynamic>> _notifications = const [];
  RealtimeChannel? _locationChannel;

  @override
  void initState() {
    super.initState();
    _load();
    final client = SupabaseRuntime.client;
    if (client != null) {
      final channel = client.channel('caregiver-circle-locations');
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'circle_locations',
        callback: (_) {
          if (mounted) unawaited(_load());
        },
      );
      _locationChannel = channel.subscribe();
    }
  }

  @override
  void dispose() {
    final channel = _locationChannel;
    final client = SupabaseRuntime.client;
    if (channel != null && client != null) {
      unawaited(client.removeChannel(channel).then((_) {}));
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait([
        _service.loadCaregiverConnections(),
        _service.loadSharedReminders(),
        _service.loadCheckins(),
        _service.loadSharedLocations(),
        _service.loadNotifications().catchError(
          (_) => <Map<String, dynamic>>[],
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _people = values[0] as List<CaregiverConnection>;
        _reminders = values[1] as List<CircleCareRecord>;
        _checkins = values[2] as List<CircleCareRecord>;
        _locations = values[3] as List<Map<String, dynamic>>;
        _notifications = values[4] as List<Map<String, dynamic>>;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Care information could not be loaded. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeCareRecipients = _people
        .where((p) => !p.isRecipient && p.status == 'active')
        .toList();
    final reminders = _reminders
        .where(
          (r) => activeCareRecipients.any(
            (p) =>
                p.personId == r.values['recipient_id'] &&
                (r.kind == 'medication'
                    ? p.shareMedicationStatus
                    : p.shareReminders),
          ),
        )
        .toList();
    final checkins = _checkins
        .where(
          (r) => activeCareRecipients.any(
            (p) => p.personId == r.values['recipient_id'] && p.shareCheckins,
          ),
        )
        .toList();
    final now = DateTime.now();
    final attention = reminders.where((item) {
      final dueAt = DateTime.tryParse(item.values['due_at'] as String? ?? '');
      return item.status == 'open' && dueAt != null && dueAt.isBefore(now);
    }).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        children: [
          Text(
            'Caregiver Dashboard',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Information appears here only after a care recipient accepts your connection and shares that category.',
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: LinearProgressIndicator(),
            ),
          if (_error != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_off_outlined),
                title: Text(_error!),
                trailing: IconButton(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                ),
              ),
            ),
          const SizedBox(height: 14),
          CaregiverCircleMapCard(
            people: _people,
            locations: _locations,
            onRefresh: _load,
          ),
          _section(
            context,
            'Notifications',
            Icons.notifications_active_outlined,
            _notifications.isEmpty
                ? const [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('You’re all caught up.'),
                    ),
                  ]
                : _notifications.map((notification) {
                    final id = notification['id'] as String?;
                    final unread = notification['read_at'] == null;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        unread
                            ? Icons.mark_email_unread_outlined
                            : Icons.drafts_outlined,
                      ),
                      title: Text(
                        notification['title'] as String? ?? 'Smriti update',
                      ),
                      subtitle: Text(notification['body'] as String? ?? ''),
                      onTap: !unread || id == null
                          ? null
                          : () async {
                              try {
                                await _service.markNotificationRead(id);
                                await _load();
                              } catch (_) {}
                            },
                    );
                  }).toList(),
          ),
          _section(
            context,
            'People',
            Icons.people_outline,
            activeCareRecipients.isEmpty
                ? const [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('No accepted caregiver connections.'),
                    ),
                  ]
                : activeCareRecipients.map((person) {
                    final location = _locations
                        .where(
                          (row) =>
                              row['recipient_id'] == person.personId &&
                              person.shareLocation,
                        )
                        .firstOrNull;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        child: Icon(Icons.person_outline),
                      ),
                      title: Text(person.displayName),
                      subtitle: Text(person.phone ?? 'Phone number not shared'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (person.shareMessages)
                            IconButton(
                              tooltip: 'Open Circle Messages',
                              icon: const Icon(Icons.forum_outlined),
                              onPressed: () => showDialog<void>(
                                context: context,
                                builder: (context) => CircleMessagesDialog(
                                  service: _service,
                                  circleId: person.circleId,
                                  circleName: person.displayName,
                                ),
                              ),
                            ),
                          if (location != null)
                            IconButton(
                              tooltip: 'Open shared location in maps',
                              icon: const Icon(Icons.map_outlined),
                              onPressed: () => launchUrl(
                                Uri.parse(
                                  'https://maps.google.com/?q=${location['latitude']},${location['longitude']}',
                                ),
                                mode: LaunchMode.externalApplication,
                              ),
                            ),
                        ],
                      ),
                    );
                  }).toList(),
          ),
          _section(
            context,
            'Shared Reminders',
            Icons.event_note_outlined,
            reminders.isEmpty
                ? const [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('No reminders have been shared.'),
                    ),
                  ]
                : reminders
                      .map(
                        (item) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            item.kind == 'medication'
                                ? Icons.medication_outlined
                                : Icons.notifications_none,
                          ),
                          title: Text(item.title),
                          subtitle: Text(
                            '${item.details.isEmpty ? item.kind : item.details} · ${item.status}',
                          ),
                          trailing: PopupMenuButton<String>(
                            tooltip: 'Update shared status',
                            onSelected: (status) async {
                              final messenger = ScaffoldMessenger.of(context);
                              try {
                                await _service.updateSharedReminderStatus(
                                  item.id,
                                  status,
                                );
                                await _load();
                              } catch (_) {
                                if (mounted) {
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not update this shared item.',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'acknowledged',
                                child: Text('Acknowledge'),
                              ),
                              PopupMenuItem(
                                value: item.kind == 'medication'
                                    ? 'taken'
                                    : 'completed',
                                child: Text(
                                  item.kind == 'medication'
                                      ? 'Mark taken'
                                      : 'Mark completed',
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
          ),
          _section(
            context,
            'Check-ins',
            Icons.favorite_border,
            checkins.isEmpty
                ? const [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('No check-ins have been shared.'),
                    ),
                  ]
                : checkins
                      .map(
                        (item) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.check_circle_outline),
                          title: Text(
                            _checkinLabel(
                              item.values['state'] as String? ?? '',
                            ),
                          ),
                          subtitle: Text(
                            item.details.isEmpty
                                ? _date(item.values['created_at'])
                                : item.details,
                          ),
                        ),
                      )
                      .toList(),
          ),
          _section(
            context,
            'Needs Attention',
            Icons.notifications_active_outlined,
            attention.isEmpty
                ? const [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('No overdue shared reminders.'),
                    ),
                  ]
                : attention
                      .map(
                        (item) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.schedule_outlined),
                          title: Text(item.title),
                          subtitle: const Text('Overdue shared reminder'),
                        ),
                      )
                      .toList(),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh care information'),
          ),
        ],
      ),
    );
  }

  Widget _section(
    BuildContext context,
    String title,
    IconData icon,
    List<Widget> children,
  ) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon),
              const SizedBox(width: 10),
              Text(title, style: Theme.of(context).textTheme.titleLarge),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );

  String _checkinLabel(String state) => switch (state) {
    'doing_well' => 'Doing well',
    'would_like_contact' => 'Would like contact',
    'need_support' => 'Would like support',
    _ => 'Check-in',
  };
  String _date(Object? value) =>
      DateTime.tryParse(value as String? ?? '')?.toLocal().toString() ?? '';
}
