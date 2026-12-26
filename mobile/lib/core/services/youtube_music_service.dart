import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/supabase_runtime.dart';
import '../models/music_library.dart';

class YouTubeMusicException implements Exception {
  const YouTubeMusicException(this.message);
  final String message;
  @override
  String toString() => message;
}

class YouTubeMusicService {
  YouTubeMusicService({http.Client? client})
    : _client = client ?? http.Client();

  static const apiBaseUrl = String.fromEnvironment('SMRITI_API_BASE_URL');
  String get _resolvedApiBaseUrl => kIsWeb ? Uri.base.origin : apiBaseUrl;
  final http.Client _client;

  Future<List<MusicItem>> search(String query) async {
    final response = await _post('/search', {'query': query, 'limit': 12});
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return (body['items'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => _item(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<MusicItem?> lookupVideo(String videoId) async {
    final response = await _post('/videos', {'video_id': videoId});
    if (response.statusCode == 204 || response.body.trim() == 'null') {
      return null;
    }
    return _item(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<http.Response> _post(String path, Map<String, Object?> body) async {
    final apiUrl = _resolvedApiBaseUrl;
    if (apiUrl.isEmpty) {
      throw const YouTubeMusicException(
        'This app build has no Smara music API URL configured.',
      );
    }
    final token = SupabaseRuntime.client?.auth.currentSession?.accessToken;
    final guestPath = token == null || token.isEmpty ? '/guest' : '';
    try {
      final response = await _client
          .post(
            Uri.parse(
              '${apiUrl.replaceFirst(RegExp(r'/$'), '')}/v1/music$guestPath$path',
            ),
            headers: {
              'Content-Type': 'application/json',
              if (token != null && token.isNotEmpty)
                'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response;
      }
      var message = 'YouTube search is unavailable right now.';
      try {
        final detail = (jsonDecode(response.body) as Map)['detail'];
        if (detail is String && detail.isNotEmpty) message = detail;
      } catch (_) {}
      throw YouTubeMusicException(message);
    } on YouTubeMusicException {
      rethrow;
    } catch (_) {
      throw const YouTubeMusicException(
        'Could not reach the Smara music service. Check your connection.',
      );
    }
  }

  MusicItem _item(Map<String, dynamic> json) => MusicItem(
    videoId: json['video_id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    artist: json['artist'] as String? ?? '',
    thumbnailUrl: json['thumbnail_url'] as String? ?? '',
    durationSeconds: json['duration_seconds'] as int?,
  );
}
