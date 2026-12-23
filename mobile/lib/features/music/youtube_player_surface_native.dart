import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'youtube_player_surface_stub.dart' as fallback;

const _appId = String.fromEnvironment(
  'YOUTUBE_PLAYER_APP_ID',
  defaultValue: 'com.example.smriti',
);

Widget buildYouTubePlayerSurface({
  required String videoId,
  required VoidCallback onPlaybackStarted,
  required ValueChanged<String> onError,
  required VoidCallback onOpenExternal,
}) {
  if (!{
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.macOS,
  }.contains(defaultTargetPlatform)) {
    return fallback.buildYouTubePlayerSurface(
      videoId: videoId,
      onPlaybackStarted: onPlaybackStarted,
      onError: onError,
      onOpenExternal: onOpenExternal,
    );
  }
  return _NativeYouTubePlayer(
    videoId: videoId,
    onPlaybackStarted: onPlaybackStarted,
    onError: onError,
    onOpenExternal: onOpenExternal,
  );
}

class _NativeYouTubePlayer extends StatefulWidget {
  const _NativeYouTubePlayer({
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
  State<_NativeYouTubePlayer> createState() => _NativeYouTubePlayerState();
}

class _NativeYouTubePlayerState extends State<_NativeYouTubePlayer> {
  WebViewController? _controller;
  bool _started = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final baseUrl = Uri.https(_appId, '/').toString();
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setBackgroundColor(Colors.black);
      await controller.addJavaScriptChannel(
        'SmritiPlayer',
        onMessageReceived: (message) {
          if (!mounted) return;
          if (message.message == 'playing' && !_started) {
            _started = true;
            widget.onPlaybackStarted();
          } else if (message.message.startsWith('error:')) {
            setState(() => _error =
                'This YouTube video is unavailable. Try another song.');
            widget.onError(_error!);
          }
        },
      );
      await controller.setNavigationDelegate(NavigationDelegate(
        onWebResourceError: (error) {
          if (error.isForMainFrame == false || !mounted) return;
          setState(() => _error =
              'The YouTube player could not load. Check the connection and try again.');
        },
      ));
      await controller.loadHtmlString(_playerHtml(widget.videoId),
          baseUrl: baseUrl);
      if (mounted) setState(() => _controller = controller);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The embedded player is unavailable here.');
      }
    }
  }

  String _playerHtml(String videoId) {
    final escapedId = jsonEncode(videoId);
    final origin = jsonEncode(Uri.https(_appId, '/').origin);
    return '''
<!doctype html>
<html><head><meta name="viewport" content="width=device-width, initial-scale=1.0">
<style>html,body,#player{margin:0;width:100%;height:100%;min-width:200px;min-height:200px;background:#000}</style></head>
<body><div id="player"></div><script>
var tag=document.createElement('script');tag.src='https://www.youtube.com/iframe_api';
document.head.appendChild(tag);
function onYouTubeIframeAPIReady(){
  new YT.Player('player',{
    height:'100%',width:'100%',videoId:$escapedId,
    playerVars:{playsinline:1,origin:$origin},
    events:{
      onStateChange:function(e){if(e.data===1)SmritiPlayer.postMessage('playing')},
      onError:function(e){SmritiPlayer.postMessage('error:'+e.data)}
    }
  });
}
</script></body></html>
''';
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
          child: _error != null
              ? Center(child: Text(_error!, textAlign: TextAlign.center))
              : _controller == null
                  ? const Center(child: CircularProgressIndicator())
                  : WebViewWidget(controller: _controller!),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: widget.onOpenExternal,
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open in YouTube'),
          ),
        ),
      ]);
}
