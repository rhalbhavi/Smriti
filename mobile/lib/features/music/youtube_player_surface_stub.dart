import 'package:flutter/material.dart';

Widget buildYouTubePlayerSurface({
  required String videoId,
  required VoidCallback onPlaybackStarted,
  required ValueChanged<String> onError,
  required VoidCallback onOpenExternal,
}) =>
    Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.open_in_browser, size: 38),
      const SizedBox(height: 10),
      const Text(
        'Embedded YouTube playback is available in the web app. Open this song in YouTube on this device.',
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: onOpenExternal,
        icon: const Icon(Icons.play_arrow),
        label: const Text('Open in YouTube'),
      ),
    ]);
