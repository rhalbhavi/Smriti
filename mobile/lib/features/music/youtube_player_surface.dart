import 'package:flutter/widgets.dart';

import 'youtube_player_surface_stub.dart'
    if (dart.library.html)
      'youtube_player_surface_web.dart'
    if (dart.library.io) 'youtube_player_surface_native.dart' as platform;

class YouTubePlayerSurface extends StatelessWidget {
  const YouTubePlayerSurface({
    super.key,
    required this.videoId,
    required this.onPlaybackStarted,
    required this.onError,
    required this.onOpenExternal,
  });

  final String videoId;
  final VoidCallback onPlaybackStarted;
  final ValueChanged<String> onError;
  final VoidCallback onOpenExternal;

  @override
  Widget build(BuildContext context) => platform.buildYouTubePlayerSurface(
        videoId: videoId,
        onPlaybackStarted: onPlaybackStarted,
        onError: onError,
        onOpenExternal: onOpenExternal,
      );
}
