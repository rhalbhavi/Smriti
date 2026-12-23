// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

int _nextPlayerId = 0;

Widget buildYouTubePlayerSurface({
  required String videoId,
  required VoidCallback onPlaybackStarted,
  required ValueChanged<String> onError,
  required VoidCallback onOpenExternal,
}) =>
    _YouTubeIframeSurface(
      videoId: videoId,
      onPlaybackStarted: onPlaybackStarted,
      onError: onError,
      onOpenExternal: onOpenExternal,
    );

class _YouTubeIframeSurface extends StatefulWidget {
  const _YouTubeIframeSurface({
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
  State<_YouTubeIframeSurface> createState() => _YouTubeIframeSurfaceState();
}

class _YouTubeIframeSurfaceState extends State<_YouTubeIframeSurface> {
  late final String _viewType;
  late final html.IFrameElement _iframe;
  late final StreamSubscription<html.MessageEvent> _messages;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _viewType = 'smriti-youtube-player-${_nextPlayerId++}';
    _iframe = html.IFrameElement()
      ..src = Uri.https('www.youtube.com', '/embed/${widget.videoId}', {
        'enablejsapi': '1',
        'playsinline': '1',
      }).toString()
      ..allow = 'autoplay; encrypted-media; picture-in-picture'
      ..allowFullscreen = true
      ..setAttribute('data-smriti-youtube-channel', _viewType)
      ..style.border = '0'
      ..style.width = '100%'
      ..style.height = '100%';
    ui_web.platformViewRegistry
        .registerViewFactory(_viewType, (int _) => _iframe);
    _messages = html.window.onMessage.listen((event) {
      if (!mounted || event.origin != html.window.location.origin) return;
      final data = event.data;
      if (data is! String && data is! Map) return;
      final message = data is String ? jsonDecode(data) as Map : data as Map;
      if (message['source'] != 'smriti-youtube-player' ||
          message['channel'] != _viewType) {
        return;
      }
      if (message['state'] == 1 && !_started) {
        _started = true;
        widget.onPlaybackStarted();
      } else if (message['error'] != null) {
        widget.onError('This YouTube video is unavailable. Try another song.');
      }
    });
  }

  @override
  void dispose() {
    _messages.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
          child: HtmlElementView(viewType: _viewType),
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
