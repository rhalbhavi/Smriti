import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/supabase_runtime.dart';
import '../models/chat_thread.dart';
import '../models/everyday_records.dart';
import '../models/gentle_recall.dart';
import '../models/personal_memory.dart';

class AccountDataSnapshot {
  const AccountDataSnapshot({
    this.contacts = const [],
    this.stories = const [],
    this.threads = const [],
    this.memories = const [],
    this.storyConflicts = const [],
    this.recallSuggestionsEnabled = true,
    this.personalMemoryEnabled = true,
    this.speechRate = 0.5,
    this.deletedContactIds = const {},
    this.deletedStoryIds = const {},
    this.deletedThreadIds = const {},
    this.deletedMemoryIds = const {},
  });

  final List<ContactRecord> contacts;
  final List<RecallStory> stories;
  final List<ChatThread> threads;
  final List<PersonalMemory> memories;
  final List<RecallStoryConflict> storyConflicts;
  final bool recallSuggestionsEnabled;
  final bool personalMemoryEnabled;
  final double speechRate;
  final Set<String> deletedContactIds;
  final Set<String> deletedStoryIds;
  final Set<String> deletedThreadIds;
  final Set<String> deletedMemoryIds;

  Map<String, Object?> toJson() => {
    'contacts': contacts.map((item) => item.toJson()).toList(),
    'stories': stories.map((item) => item.toJson()).toList(),
    'threads': threads.map((item) => item.toJson()).toList(),
    'memories': memories.map((item) => item.toJson()).toList(),
    'story_conflicts': storyConflicts.map((item) => item.toJson()).toList(),
    'recall_suggestions_enabled': recallSuggestionsEnabled,
    'personal_memory_enabled': personalMemoryEnabled,
    'speech_rate': speechRate,
    'deleted_contact_ids': deletedContactIds.toList(),
    'deleted_story_ids': deletedStoryIds.toList(),
    'deleted_thread_ids': deletedThreadIds.toList(),
    'deleted_memory_ids': deletedMemoryIds.toList(),
  };

  factory AccountDataSnapshot.fromJson(
    Map<String, Object?> json,
  ) => AccountDataSnapshot(
    contacts: (json['contacts'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => ContactRecord.fromJson(Map<String, Object?>.from(item)))
        .toList(),
    stories: (json['stories'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => RecallStory.fromJson(Map<String, Object?>.from(item)))
        .toList(),
    threads: (json['threads'] as List? ?? const [])
        .whereType<Map>()
        .toList()
        .asMap()
        .entries
        .map(
          (entry) => ChatThread.fromJson(
            Map<String, Object?>.from(entry.value),
            id: entry.key + 1,
          ),
        )
        .toList(),
    memories: (json['memories'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => PersonalMemory.fromJson(Map<String, Object?>.from(item)))
        .toList(),
    storyConflicts: (json['story_conflicts'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (item) =>
              RecallStoryConflict.fromJson(Map<String, Object?>.from(item)),
        )
        .toList(),
    recallSuggestionsEnabled:
        json['recall_suggestions_enabled'] as bool? ?? true,
    personalMemoryEnabled: json['personal_memory_enabled'] as bool? ?? true,
    speechRate: (json['speech_rate'] as num?)?.toDouble() ?? 0.5,
    deletedContactIds: (json['deleted_contact_ids'] as List? ?? const [])
        .whereType<String>()
        .toSet(),
    deletedStoryIds: (json['deleted_story_ids'] as List? ?? const [])
        .whereType<String>()
        .toSet(),
    deletedThreadIds: (json['deleted_thread_ids'] as List? ?? const [])
        .whereType<String>()
        .toSet(),
    deletedMemoryIds: (json['deleted_memory_ids'] as List? ?? const [])
        .whereType<String>()
        .toSet(),
  );
}

/// Offline-first sync for the private app state that does not have a
/// feature-specific table yet. Reminders and music keep their typed tables.
class AccountDataRepository {
  AccountDataRepository({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _uuid = Uuid();
  final FlutterSecureStorage _storage;
  final Map<String, String> _memoryFallback = {};
  SupabaseClient? get _client => SupabaseRuntime.client;
  String get _ownerId => _client?.auth.currentUser?.id ?? 'local';
  String get _key => 'smriti.account_data.v1.$_ownerId';

  Future<AccountDataSnapshot> load() async {
    final local = await _readLocal();
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return _normalize(local);
    try {
      final row = await client
          .from('user_app_snapshots')
          .select('state,version')
          .eq('owner_id', user.id)
          .maybeSingle();
      if (row == null || row['state'] is! Map) {
        final normalized = _normalize(local);
        await save(normalized);
        return normalized;
      }
      final remote = AccountDataSnapshot.fromJson(
        Map<String, Object?>.from(row['state'] as Map),
      );
      final merged = _merge(local, remote);
      await _writeLocal(merged);
      if (jsonEncode(merged.toJson()) != jsonEncode(remote.toJson())) {
        await save(merged);
      }
      return merged;
    } catch (_) {
      return _normalize(local);
    }
  }

  Future<void> save(AccountDataSnapshot snapshot) async {
    final previous = await _readLocal();
    final normalized = _normalize(
      AccountDataSnapshot(
        contacts: snapshot.contacts,
        stories: snapshot.stories,
        threads: snapshot.threads,
        memories: snapshot.memories,
        storyConflicts: snapshot.storyConflicts,
        recallSuggestionsEnabled: snapshot.recallSuggestionsEnabled,
        personalMemoryEnabled: snapshot.personalMemoryEnabled,
        speechRate: snapshot.speechRate,
        deletedContactIds: {
          ...snapshot.deletedContactIds,
          ...previous.contacts
              .map((item) => item.id)
              .where((id) => !snapshot.contacts.any((item) => item.id == id)),
        },
        deletedStoryIds: {
          ...snapshot.deletedStoryIds,
          ...previous.stories
              .map((item) => item.id)
              .where((id) => !snapshot.stories.any((item) => item.id == id)),
        },
        deletedThreadIds: {
          ...snapshot.deletedThreadIds,
          ...previous.threads
              .map((item) => item.syncId)
              .where(
                (id) => !snapshot.threads.any((item) => item.syncId == id),
              ),
        },
        deletedMemoryIds: {
          ...snapshot.deletedMemoryIds,
          ...previous.memories
              .map((item) => item.id)
              .where((id) => !snapshot.memories.any((item) => item.id == id)),
        },
      ),
    );
    await _writeLocal(normalized);
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    try {
      final current = await client
          .from('user_app_snapshots')
          .select('version')
          .eq('owner_id', user.id)
          .maybeSingle();
      final version = (current?['version'] as num? ?? 0).toInt() + 1;
      await client.from('user_app_snapshots').upsert({
        'owner_id': user.id,
        'state': normalized.toJson(),
        'version': version,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {
      // The local secure snapshot remains queued for the next successful load.
    }
  }

  Future<void> migrateGuestDataToCurrentAccount() async {
    if (_client?.auth.currentUser == null) return;
    final raw = await _readRaw('smriti.account_data.v1.local');
    if (raw == null || raw.isEmpty) return;
    try {
      final guest = AccountDataSnapshot.fromJson(
        Map<String, Object?>.from(jsonDecode(raw) as Map),
      );
      final account = await load();
      await save(_merge(guest, account));
    } catch (_) {
      // Keep the original guest snapshot intact if it cannot be merged.
    }
  }

  Future<AccountDataSnapshot> _readLocal() async {
    final raw = await _readRaw(_key);
    if (raw == null || raw.isEmpty) return const AccountDataSnapshot();
    try {
      return AccountDataSnapshot.fromJson(
        Map<String, Object?>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return const AccountDataSnapshot();
    }
  }

  Future<String?> _readRaw(String key) async {
    try {
      return await _storage.read(key: key) ?? _memoryFallback[key];
    } catch (_) {
      return _memoryFallback[key];
    }
  }

  Future<void> _writeLocal(AccountDataSnapshot value) async {
    final encoded = jsonEncode(value.toJson());
    _memoryFallback[_key] = encoded;
    try {
      await _storage.write(key: _key, value: encoded);
    } catch (_) {}
  }

  AccountDataSnapshot _normalize(AccountDataSnapshot value) =>
      AccountDataSnapshot(
        contacts: [
          for (final item in value.contacts)
            item.id.isEmpty ? item.copyWith(id: _uuid.v4()) : item,
        ],
        stories: value.stories,
        threads: value.threads,
        memories: value.memories,
        storyConflicts: value.storyConflicts,
        recallSuggestionsEnabled: value.recallSuggestionsEnabled,
        personalMemoryEnabled: value.personalMemoryEnabled,
        speechRate: value.speechRate,
        deletedContactIds: value.deletedContactIds.difference(
          value.contacts.map((item) => item.id).toSet(),
        ),
        deletedStoryIds: value.deletedStoryIds.difference(
          value.stories.map((item) => item.id).toSet(),
        ),
        deletedThreadIds: value.deletedThreadIds.difference(
          value.threads.map((item) => item.syncId).toSet(),
        ),
        deletedMemoryIds: value.deletedMemoryIds.difference(
          value.memories.map((item) => item.id).toSet(),
        ),
      );

  AccountDataSnapshot _merge(
    AccountDataSnapshot left,
    AccountDataSnapshot right,
  ) {
    final contacts = <String, ContactRecord>{
      for (final item in left.contacts) item.id: item,
    };
    for (final item in right.contacts) {
      final existing = contacts[item.id];
      if (existing == null ||
          (item.updatedAt?.isAfter(existing.updatedAt ?? DateTime(0)) ??
              false)) {
        contacts[item.id] = item;
      }
    }
    final stories = <String, RecallStory>{
      for (final item in left.stories) item.id: item,
    };
    final conflicts = <String, RecallStoryConflict>{
      for (final item in left.storyConflicts) item.storyId: item,
      for (final item in right.storyConflicts) item.storyId: item,
    };
    for (final item in right.stories) {
      final existing = stories[item.id];
      if (existing != null &&
          (existing.title != item.title || existing.text != item.text)) {
        conflicts[item.id] = RecallStoryConflict(
          storyId: item.id,
          localVersion: existing,
          remoteVersion: item,
        );
      }
      if (existing == null ||
          (item.updatedAt ?? item.createdAt).isAfter(
            existing.updatedAt ?? existing.createdAt,
          )) {
        stories[item.id] = item;
      }
    }
    final threads = <String, ChatThread>{
      for (final item in left.threads) item.syncId: item,
    };
    for (final item in right.threads) {
      final existing = threads[item.syncId];
      if (existing == null || item.updatedAt.isAfter(existing.updatedAt)) {
        threads[item.syncId] = item;
      }
    }
    final memories = <String, PersonalMemory>{
      for (final item in left.memories) item.id: item,
    };
    for (final item in right.memories) {
      final existing = memories[item.id];
      if (existing == null || item.updatedAt.isAfter(existing.updatedAt)) {
        memories[item.id] = item;
      }
    }
    final deletedContacts = {
      ...left.deletedContactIds,
      ...right.deletedContactIds,
    };
    final deletedStories = {...left.deletedStoryIds, ...right.deletedStoryIds};
    final deletedThreads = {
      ...left.deletedThreadIds,
      ...right.deletedThreadIds,
    };
    final deletedMemories = {
      ...left.deletedMemoryIds,
      ...right.deletedMemoryIds,
    };
    return AccountDataSnapshot(
      contacts: contacts.values
          .where((item) => !deletedContacts.contains(item.id))
          .toList(),
      stories: stories.values
          .where((item) => !deletedStories.contains(item.id))
          .toList(),
      threads: threads.values
          .where((item) => !deletedThreads.contains(item.syncId))
          .toList(),
      memories: memories.values
          .where((item) => !deletedMemories.contains(item.id))
          .toList(),
      storyConflicts: conflicts.values
          .where((item) => !deletedStories.contains(item.storyId))
          .toList(),
      recallSuggestionsEnabled: right.recallSuggestionsEnabled,
      personalMemoryEnabled: right.personalMemoryEnabled,
      speechRate: right.speechRate,
      deletedContactIds: deletedContacts,
      deletedStoryIds: deletedStories,
      deletedThreadIds: deletedThreads,
      deletedMemoryIds: deletedMemories,
    );
  }
}
