import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../models/everyday_records.dart';
import 'reminder_occurrences.dart';

typedef ReminderNotificationAction = void Function(
  String payload,
  String? actionId,
);

class ReminderNotificationService {
  ReminderNotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final ReminderOccurrenceService _occurrences = ReminderOccurrenceService();
  ReminderNotificationAction? _actionHandler;
  bool _initialized = false;

  void setActionHandler(ReminderNotificationAction handler) {
    _actionHandler = handler;
  }

  Future<bool> initializeAndRequestPermission() async {
    if (kIsWeb) return false;
    if (!_initialized) {
      timezone_data.initializeTimeZones();
      try {
        final local = await FlutterTimezone.getLocalTimezone();
        timezone.setLocalLocation(timezone.getLocation(local.identifier));
      } catch (_) {
        timezone.setLocalLocation(timezone.getLocation('UTC'));
      }
      await _plugin.initialize(
        InitializationSettings(
          android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            notificationCategories: [
              DarwinNotificationCategory(
                'reminder_actions',
                actions: [
                  DarwinNotificationAction.plain('done', 'Done'),
                  DarwinNotificationAction.plain('taken', 'Taken'),
                  DarwinNotificationAction.plain('skipped', 'Skipped'),
                ],
              ),
            ],
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload != null) {
            _actionHandler?.call(payload, response.actionId);
          }
        },
      );
      _initialized = true;
    }

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      return await ios.requestPermissions(
            alert: true,
            badge: false,
            sound: true,
          ) ??
          false;
    }
    final mac = _plugin.resolvePlatformSpecificImplementation<
        MacOSFlutterLocalNotificationsPlugin>();
    if (mac != null) {
      return await mac.requestPermissions(
            alert: true,
            badge: false,
            sound: true,
          ) ??
          false;
    }
    return true;
  }

  Future<bool> rescheduleAll({
    required List<ReminderRecord> reminders,
    required List<MedicationRecord> medications,
    bool requestPermission = false,
  }) async {
    if (kIsWeb) return false;
    if (requestPermission) {
      if (!await initializeAndRequestPermission()) return false;
    } else {
      await _initializeWithoutRequest();
    }
    await _setLocalTimezone();

    final now = DateTime.now();
    for (final notification in await _plugin.pendingNotificationRequests()) {
      await _plugin.cancel(notification.id);
    }

    final remindersWithNotifications =
        reminders.where((item) => item.notificationEnabled).toList();
    final itemsById = <String, UpcomingReminderItem>{
      for (final item in _occurrences.upcoming(
        reminders: remindersWithNotifications,
        medications: medications,
        from: now,
        days: 30,
      ))
        item.id: item,
    };
    final longerTermEvents = _occurrences.upcoming(
      reminders: remindersWithNotifications
          .where((item) => item.kind != ReminderKind.task)
          .toList(),
      medications: const [],
      from: now,
      days: 400,
    );
    for (final item in longerTermEvents) {
      itemsById[item.id] = item;
    }
    final items = itemsById.values.toList()
      ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    for (final item in items) {
      if (item.dueAt.isBefore(now)) continue;
      if (item.isMedication) {
        final medication = medications.firstWhere(
          (entry) => entry.id == item.medicationId,
        );
        if (!medication.scheduledTimes.isNotEmpty) continue;
      }
      final payload = item.isRefill
          ? 'refill|${item.medicationId}|${item.scheduledAt.toIso8601String()}'
          : item.isMedication
              ? 'medication|${item.medicationId}|${item.scheduledAt.toIso8601String()}'
              : 'reminder|${item.reminderId}|${item.scheduledAt.toIso8601String()}';
      final isMedication = item.isMedication;
      final isRefill = item.isRefill;
      final reminder =
          reminders.where((entry) => entry.id == item.reminderId).firstOrNull;
      final schedules = <({DateTime at, int? advance})>[
        (at: item.dueAt, advance: null),
        if (reminder != null)
          for (final minutes in reminder.advanceNotificationMinutes)
            (
              at: item.scheduledAt.subtract(Duration(minutes: minutes)),
              advance: minutes,
            ),
      ];
      for (final schedule in schedules) {
        if (schedule.at.isBefore(now)) continue;
        await _plugin.zonedSchedule(
          _notificationId(schedule.advance == null
              ? item.id
              : '${item.id}:advance:${schedule.advance}'),
          schedule.advance != null
              ? 'Upcoming ${_eventLabel(item.kind)}'
              : isRefill
                  ? 'Refill reminder'
                  : isMedication
                      ? 'Medication reminder'
                      : _eventLabel(item.kind),
          isRefill
              ? item.title
              : isMedication
                  ? '${item.title}${item.dosage.isEmpty ? '' : ' · ${item.dosage}'}'
                  : _eventBody(item, reminder, schedule.advance),
          timezone.TZDateTime.from(schedule.at, timezone.local),
          NotificationDetails(
            android: AndroidNotificationDetails(
              'smriti_reminders',
              'Smriti Reminders',
              channelDescription: 'Daily task and medication reminders',
              importance: Importance.high,
              priority: Priority.high,
              actions: [
                if (isMedication && !isRefill) ...[
                  const AndroidNotificationAction('taken', 'Taken'),
                  const AndroidNotificationAction('skipped', 'Skipped'),
                ] else if (!isRefill)
                  const AndroidNotificationAction('done', 'Done'),
              ],
            ),
            iOS: const DarwinNotificationDetails(
              categoryIdentifier: 'reminder_actions',
            ),
            macOS: const DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
      }
    }
    return true;
  }

  Future<void> _initializeWithoutRequest() async {
    if (_initialized) return;
    timezone_data.initializeTimeZones();
    await _setLocalTimezone();
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
        macOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null) {
          _actionHandler?.call(payload, response.actionId);
        }
      },
    );
    _initialized = true;
  }

  Future<void> _setLocalTimezone() async {
    try {
      final local = await FlutterTimezone.getLocalTimezone();
      timezone.setLocalLocation(timezone.getLocation(local.identifier));
    } catch (_) {
      timezone.setLocalLocation(timezone.getLocation('UTC'));
    }
  }

  int _notificationId(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash = (hash ^ unit) * 0x01000193 & 0x7fffffff;
    }
    return hash;
  }

  String _eventLabel(ReminderKind kind) => switch (kind) {
        ReminderKind.task => 'Reminder',
        ReminderKind.appointment => 'appointment',
        ReminderKind.birthday => 'birthday'
      };

  String _eventBody(
      UpcomingReminderItem item, ReminderRecord? reminder, int? advance) {
    if (reminder == null) return item.title;
    final prefix = advance == null
        ? item.title
        : '${item.title} is coming up in ${_durationLabel(advance)}';
    final details = [
      if (item.location.isNotEmpty) item.location,
      if (item.peopleInvolved.isNotEmpty)
        'With ${item.peopleInvolved.join(', ')}',
    ];
    return details.isEmpty ? prefix : '$prefix · ${details.join(' · ')}';
  }

  String _durationLabel(int minutes) {
    if (minutes % 10080 == 0) return '${minutes ~/ 10080} week';
    if (minutes % 1440 == 0) return '${minutes ~/ 1440} day';
    if (minutes % 60 == 0) return '${minutes ~/ 60} hour';
    return '$minutes minutes';
  }
}
