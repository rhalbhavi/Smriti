import '../models/music_intent.dart';

/// Extracts only clear music commands and explicitly stated preferences.
/// Informational questions and arbitrary song mentions are ignored.
class MusicIntentParser {
  const MusicIntentParser();

  MusicIntent? parse(String input) {
    final text = input.trim();
    final lower = text.toLowerCase();
    final createPlaylist = RegExp(
      r"^(?:please\s+)?(?:create|make)\s+(?:a\s+)?playlist\s+(?:called|named)\s+(.+)$",
      caseSensitive: false,
    ).firstMatch(text);
    if (createPlaylist != null && createPlaylist.group(1)!.trim().isNotEmpty) {
      return MusicIntent(
        eventType: 'music_create_playlist',
        value:
            createPlaylist.group(1)!.trim().replaceAll(RegExp(r'[.!?]+$'), ''),
      );
    }
    for (final prefix in const ['play ', 'listen to ']) {
      if (lower.startsWith(prefix) && text.length > prefix.length) {
        return MusicIntent(
          eventType: 'music_requested',
          value: text.substring(prefix.length).trim(),
        );
      }
    }
    for (final prefix in const ['i love ', 'i like ']) {
      if (lower.startsWith(prefix) && text.length > prefix.length) {
        final preference = text.substring(prefix.length).trim();
        if (_mentionsMusic(preference)) {
          return MusicIntent(
            eventType: 'music_preference_confirmed',
            value: preference,
          );
        }
      }
    }
    return null;
  }

  bool _mentionsMusic(String text) {
    final value = text.toLowerCase();
    return const [
      'song',
      'music',
      'songs',
      'bollywood',
      'ghazal',
      'classical',
      'devotional',
      'folk',
      'retro',
      'hindi',
      'kannada',
      'telugu',
      'tamil',
      'punjabi',
      'instrumental',
      'playlist',
      'singer',
      'artist',
    ].any(value.contains);
  }
}
