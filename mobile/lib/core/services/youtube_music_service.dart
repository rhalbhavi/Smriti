import 'dart:convert';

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
  final http.Client _client;

  Future<String> _token() async {
    final token = SupabaseRuntime.client?.auth.currentSession?.accessToken;
    if (token == null || token.isEmpty) {
      throw const YouTubeMusicException(
          'Sign in to search and import YouTube music.');
    }
    return token;
  }

  Future<List<MusicItem>> search(String query) async {
    final response = await _post('/v1/music/search', {
      'query': query,
      'limit': 12,
    });
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return (body['items'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => _item(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<MusicItem?> lookupVideo(String videoId) async {
    final response = await _post('/v1/music/videos', {'video_id': videoId});
    if (response.statusCode == 204 || response.body.trim() == 'null') {
      return null;
    }
    return _item(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<http.Response> _post(String path, Map<String, Object?> body) async {
    if (apiBaseUrl.isEmpty) {
      throw const YouTubeMusicException(
          'YouTube search needs SMRITI_API_BASE_URL and a configured backend API key.');
    }
    final token = await _token();
    try {
      final response = await _client
          .post(
            Uri.parse('${apiBaseUrl.replaceFirst(RegExp(r'/$'), '')}$path'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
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
          'Could not reach the Smriti music service. Check your connection.');
    }
  }

  MusicItem _item(Map<String, dynamic> json) => MusicItem(
        videoId: json['video_id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        artist: json['artist'] as String? ?? '',
        thumbnailUrl: json['thumbnail_url'] as String? ?? '',
      );
}
