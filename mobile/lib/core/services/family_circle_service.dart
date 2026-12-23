import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/supabase_runtime.dart';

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
  const FamilySharedItem(
      {required this.title,
      required this.content,
      required this.authorId,
      required this.itemType,
      this.photoBytes});
  final String title;
  final String content;
  final String authorId;
  final String itemType;
  final Uint8List? photoBytes;
}

class FamilyCircleService {
  static const _uuid = Uuid();
  SupabaseClient? get _client => SupabaseRuntime.client;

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
      for (final row in circles) row['id'] as String: row['name'] as String
    };
    return [
      for (final row in memberships)
        FamilyCircleMembership(
          circleId: row['circle_id'] as String,
          name: byId[row['circle_id']] ?? 'Family Circle',
          role: row['role'] as String? ?? 'member',
          joinedAt: DateTime.tryParse(row['joined_at'] as String? ?? '') ??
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
    final code =
        List.generate(12, (_) => alphabet[random.nextInt(alphabet.length)])
            .join();
    await client.rpc('issue_family_invite', params: {
      'circle_to_invite': circleId,
      'invite_secret': code,
    });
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
    await client
        .rpc('leave_family_circle', params: {'circle_to_leave': circleId});
  }

  Future<void> deleteCircle(String circleId) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;
    await client
        .rpc('delete_family_circle', params: {'circle_to_delete': circleId});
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
      await client.storage.from('smriti-family').uploadBinary(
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
          photoBytes =
              await client.storage.from('smriti-family').download(path);
        } catch (_) {}
      }
      items.add(FamilySharedItem(
        title: row['title'] as String,
        content: row['content'] as String? ?? '',
        authorId: row['shared_by'] as String,
        itemType: row['item_type'] as String? ?? 'story',
        photoBytes: photoBytes,
      ));
    }
    return items;
  }
}
