import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/supabase_runtime.dart';
import 'device_location_service.dart';

class FamilyCircleMembership {
  const FamilyCircleMembership({
    required this.circleId,
    required this.name,
    required this.role,
    required this.joinedAt,
  });
  final String circleId;
  final String name;
  final String role;
  final DateTime joinedAt;
}

class FamilySharedItem {
  const FamilySharedItem({
    required this.title,
    required this.content,
    required this.authorId,
    required this.itemType,
    this.photoBytes,
  });
  final String title;
  final String content;
  final String authorId;
  final String itemType;
  final Uint8List? photoBytes;
}

class CaregiverConnection {
  const CaregiverConnection({
    required this.id,
    required this.personId,
    required this.circleId,
    required this.displayName,
    required this.status,
    required this.isRecipient,
    required this.shareProfile,
    required this.sharePhone,
    required this.shareReminders,
    required this.shareMedicationStatus,
    required this.shareCheckins,
    required this.shareMessages,
    required this.shareLocation,
    required this.shareAiSummaries,
    this.phone,
  });
  final String id;
  final String personId;
  final String circleId;
  final String displayName;
  final String status;
  final bool isRecipient;
  final bool shareProfile;
  final bool sharePhone;
  final bool shareReminders;
  final bool shareMedicationStatus;
  final bool shareCheckins;
  final bool shareMessages;
  final bool shareLocation;
  final bool shareAiSummaries;
  final String? phone;
  factory CaregiverConnection.fromJson(Map<String, dynamic> row) =>
      CaregiverConnection(
        id: row['connection_id'] as String,
        personId: row['person_id'] as String,
        circleId: row['circle_id'] as String,
        displayName: row['display_name'] as String? ?? 'Smriti member',
        phone: row['phone'] as String?,
        status: row['relation_status'] as String? ?? 'pending',
        isRecipient: row['is_recipient'] as bool? ?? false,
        shareProfile: row['share_profile'] as bool? ?? false,
        sharePhone: row['share_phone'] as bool? ?? false,
        shareReminders: row['share_reminders'] as bool? ?? false,
        shareMedicationStatus: row['share_medication_status'] as bool? ?? false,
        shareCheckins: row['share_checkins'] as bool? ?? false,
        shareMessages: row['share_messages'] as bool? ?? false,
        shareLocation: row['share_location'] as bool? ?? false,
        shareAiSummaries: row['share_ai_summaries'] as bool? ?? false,
      );
}

class CircleCareRecord {
  const CircleCareRecord(this.values);
  final Map<String, dynamic> values;
  String get id => values['id'] as String? ?? '';
  String get title => values['title'] as String? ?? '';
  String get details => values['details'] as String? ?? '';
  String get kind => values['kind'] as String? ?? 'reminder';
  String get status => values['status'] as String? ?? 'open';
}

class FamilyCircleService {
  static const _uuid = Uuid();
  SupabaseClient? get _client => SupabaseRuntime.client;

  Future<List<CaregiverConnection>> loadCaregiverConnections() async {
    final client = _client;
    if (client?.auth.currentUser == null) return const [];
    final rows = await client!.rpc('load_caregiver_people') as List;
    return rows
        .map(
          (row) => CaregiverConnection.fromJson(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadNotifications() async {
    final client = _client;
    if (client?.auth.currentUser == null) return const [];
    final rows = await client!
        .from('app_notifications')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> markNotificationRead(String id) async {
    await _client
        ?.from('app_notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id);
  }

  Future<String> createCaregiverInvite(
    String circleId, {
    required bool inviteCaregiver,
  }) async {
    final client = _client;
    if (client?.auth.currentUser == null) {
      throw const AuthException('Sign in to invite someone.');
    }
    const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
    final random = Random.secure();
    final code = List.generate(
      12,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
    await client!.rpc(
      'issue_caregiver_invite',
      params: {
        'circle_to_invite': circleId,
        'invite_secret': code,
        'invitee_role': inviteCaregiver ? 'caregiver' : 'recipient',
      },
    );
    return code;
  }

  Future<void> redeemCaregiverInvite(String code) async {
    final client = _client;
    if (client?.auth.currentUser == null) {
      throw const AuthException('Sign in to accept an invite.');
    }
    await client!.rpc(
      'redeem_caregiver_invite',
      params: {'invite_secret': code},
    );
  }

  Future<void> respondToConnection(String id, {required bool accept}) async {
    await _client?.rpc(
      'respond_caregiver_connection',
      params: {'connection_id': id, 'accept': accept},
    );
  }

  Future<void> revokeConnection(String id) async {
    await _client?.rpc(
      'revoke_caregiver_connection',
      params: {'connection_id': id},
    );
  }

  Future<List<CircleCareRecord>> loadSharedReminders() async {
    final client = _client;
    if (client?.auth.currentUser == null) return const [];
    final rows = await client!
        .from('circle_shared_reminders')
        .select()
        .order('due_at');
    return rows
        .map((row) => CircleCareRecord(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<List<CircleCareRecord>> loadCheckins() async {
    final client = _client;
    if (client?.auth.currentUser == null) return const [];
    final rows = await client!
        .from('circle_checkins')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return rows
        .map((row) => CircleCareRecord(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadSharedLocations() async {
    final client = _client;
    if (client?.auth.currentUser == null) return const [];
    final rows = await client!.from('circle_locations').select();
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> shareCurrentLocation() async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      throw const AuthException('Sign in to share location.');
    }
    final authorised = await client
        .from('caregiver_connections')
        .select('id')
        .eq('care_recipient_id', user.id)
        .eq('status', 'active')
        .eq('share_location', true)
        .limit(1);
    if ((authorised as List).isEmpty) {
      throw const AuthException(
        'Enable location sharing for an accepted caregiver connection first.',
      );
    }
    final position = await const GeolocatorDeviceLocationService()
        .currentPosition();
    await client.from('circle_locations').upsert({
      'recipient_id': user.id,
      'latitude': position.latitude,
      'longitude': position.longitude,
      'accuracy_meters': position.accuracy,
      'source': 'manual_device_share',
      'device_updated_at': position.timestamp.toUtc().toIso8601String(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> stopLocationSharing() async {
    final client = _client;
    final id = client?.auth.currentUser?.id;
    if (client == null || id == null) return;
    await client.from('circle_locations').delete().eq('recipient_id', id);
  }

  Future<void> updateSharedReminderStatus(String id, String status) async {
    await _client
        ?.from('circle_shared_reminders')
        .update({
          'status': status,
          'updated_by': _client?.auth.currentUser?.id,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id);
  }

  Future<void> shareReminder({
    required String circleId,
    required String title,
    required String details,
    required String kind,
    DateTime? dueAt,
  }) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      throw const AuthException('Sign in to share a reminder.');
    }
    await client.from('circle_shared_reminders').insert({
      'circle_id': circleId,
      'recipient_id': user.id,
      'updated_by': user.id,
      'title': title,
      'details': details,
      'kind': kind,
      'due_at': dueAt?.toUtc().toIso8601String(),
    });
  }

  Future<void> postCheckin({
    required String circleId,
    required String state,
    String note = '',
  }) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      throw const AuthException('Sign in to post a check-in.');
    }
    await client.from('circle_checkins').insert({
      'circle_id': circleId,
      'recipient_id': user.id,
      'state': state,
      'note': note,
    });
  }

  Future<List<Map<String, dynamic>>> loadCircleMessages(String circleId) async {
    final client = _client;
    if (client?.auth.currentUser == null) return const [];
    final rows = await client!
        .from('circle_messages')
        .select('id,sender_id,body,created_at')
        .eq('circle_id', circleId)
        .order('created_at');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> sendCircleMessage(String circleId, String body) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      throw const AuthException('Sign in to send a Circle Message.');
    }
    await client.from('circle_messages').insert({
      'circle_id': circleId,
      'sender_id': user.id,
      'body': body.trim(),
    });
  }

  Future<void> updateConnectionPermissions(
    CaregiverConnection connection, {
    required bool sharePhone,
    required bool shareReminders,
    required bool shareMedicationStatus,
    required bool shareCheckins,
    required bool shareMessages,
    required bool shareLocation,
    required bool shareProfile,
    required bool shareAiSummaries,
  }) async {
    final client = _client;
    if (client?.auth.currentUser == null) {
      throw const AuthException('Sign in to change sharing.');
    }
    await client!
        .from('caregiver_connections')
        .update({
          'share_phone': sharePhone,
          'share_reminders': shareReminders,
          'share_medication_status': shareMedicationStatus,
          'share_checkins': shareCheckins,
          'share_messages': shareMessages,
          'share_location': shareLocation,
          'share_profile': shareProfile,
          'share_ai_summaries': shareAiSummaries,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', connection.id);
  }

  Future<List<FamilyCircleMembership>> load() async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return const [];
    final memberships = await client
        .from('family_circle_members')
        .select('circle_id,role,joined_at')
        .eq('user_id', user.id);
    if (memberships.isEmpty) return const [];
    final ids = memberships.map((row) => row['circle_id'] as String).toList();
    final circles = await client
        .from('family_circles')
        .select('id,name')
        .inFilter('id', ids);
    final byId = {
      for (final row in circles) row['id'] as String: row['name'] as String,
    };
    return [
      for (final row in memberships)
        FamilyCircleMembership(
          circleId: row['circle_id'] as String,
          name: byId[row['circle_id']] ?? 'Family Circle',
          role: row['role'] as String? ?? 'member',
          joinedAt:
              DateTime.tryParse(row['joined_at'] as String? ?? '') ??
              DateTime.now(),
        ),
    ];
  }

  Future<void> create(String name) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) {
      throw const AuthException('Sign in to create a Family Circle.');
    }
    await client.rpc('create_family_circle', params: {'circle_name': name});
  }

  Future<String> createInvite(String circleId) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) {
      throw const AuthException('Sign in to invite family.');
    }
    const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
    final random = Random.secure();
    final code = List.generate(
      12,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
    await client.rpc(
      'issue_family_invite',
      params: {'circle_to_invite': circleId, 'invite_secret': code},
    );
    return code;
  }

  Future<void> join(String code) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) {
      throw const AuthException('Sign in to join a Family Circle.');
    }
    await client.rpc('redeem_family_invite', params: {'invite_secret': code});
  }

  Future<void> leave(String circleId) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;
    await client.rpc(
      'leave_family_circle',
      params: {'circle_to_leave': circleId},
    );
  }

  Future<void> deleteCircle(String circleId) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;
    await client.rpc(
      'delete_family_circle',
      params: {'circle_to_delete': circleId},
    );
  }

  Future<void> shareStory({
    required String circleId,
    required String storyId,
    required String title,
    required String text,
  }) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      throw const AuthException('Sign in to share a story.');
    }
    await client.from('family_shared_items').insert({
      'circle_id': circleId,
      'shared_by': user.id,
      'item_type': 'story',
      'source_record_id': storyId,
      'title': title,
      'content': text,
    });
  }

  Future<void> sharePhoto({
    required String circleId,
    required String sourcePhotoId,
    required String title,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      throw const AuthException('Sign in to share a photo.');
    }
    final sharedId = _uuid.v4();
    final extension = switch (contentType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/heic' => 'heic',
      _ => 'jpg',
    };
    final path = '$circleId/$sharedId.$extension';
    await client.from('family_shared_items').insert({
      'id': sharedId,
      'circle_id': circleId,
      'shared_by': user.id,
      'item_type': 'photo',
      'source_record_id': sourcePhotoId,
      'title': title,
      'storage_path': path,
    });
    try {
      await client.storage
          .from('smriti-family')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );
    } catch (_) {
      await client
          .from('family_shared_items')
          .delete()
          .eq('circle_id', circleId)
          .eq('id', sharedId);
      rethrow;
    }
  }

  Future<void> shareCalendarEvent({
    required String circleId,
    required String eventId,
    required String title,
    required String details,
  }) async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      throw const AuthException('Sign in to share a calendar event.');
    }
    await client.from('family_shared_items').insert({
      'circle_id': circleId,
      'shared_by': user.id,
      'item_type': 'event',
      'source_record_id': eventId,
      'title': title,
      'content': details,
    });
  }

  Future<List<FamilySharedItem>> loadSharedItems(String circleId) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return const [];
    final rows = await client
        .from('family_shared_items')
        .select('title,content,shared_by,item_type,storage_path')
        .eq('circle_id', circleId)
        .order('created_at', ascending: false);
    final items = <FamilySharedItem>[];
    for (final row in rows) {
      Uint8List? photoBytes;
      final path = row['storage_path'] as String?;
      if (path != null) {
        try {
          photoBytes = await client.storage
              .from('smriti-family')
              .download(path);
        } catch (_) {}
      }
      items.add(
        FamilySharedItem(
          title: row['title'] as String,
          content: row['content'] as String? ?? '',
          authorId: row['shared_by'] as String,
          itemType: row['item_type'] as String? ?? 'story',
          photoBytes: photoBytes,
        ),
      );
    }
    return items;
  }
}
