import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/audio/offline_tts_player.dart';
import '../../core/models/chat_thread.dart';
import '../../core/models/gentle_recall.dart';
import '../../core/services/gentle_recall_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/seasonal_assets.dart';
import '../../shared/widgets/chat_prompt_section.dart';
import '../../shared/widgets/gentle_recall_card.dart';

class TalkScreen extends StatefulWidget {
  const TalkScreen({
    super.key,
    this.userName = 'Friend',
    this.ttsPlayer,
    this.threads,
    this.activeThreadId,
    this.onActiveThreadChanged,
    this.onThreadsChanged,
    this.recallService,
    this.recallStories = const [],
    this.recallSuggestionsEnabled = true,
    this.onRecallStorySaved,
    this.currentRecallContext,
    this.onClearRecallContext,
    this.onMusicIntent,
    this.onAssistantQuery,
    this.speechRate = 0.5,
    this.suggestions = const [
      'Create a reminder',
      'Plan an activity for me',
      'Add a medication',
      'Play my favorite songs',
    ],
  });

  final String userName;
  final TtsPlayer? ttsPlayer;
  final List<ChatThread>? threads;
  final int? activeThreadId;
  final ValueChanged<int?>? onActiveThreadChanged;
  final ValueChanged<List<ChatThread>>? onThreadsChanged;
  final GentleRecallService? recallService;
  final List<RecallStory> recallStories;
  final bool recallSuggestionsEnabled;
  final ValueChanged<RecallStory>? onRecallStorySaved;
  final GentleRecallContext? currentRecallContext;
  final VoidCallback? onClearRecallContext;
  final ValueChanged<String>? onMusicIntent;
  final Future<String?> Function(String text, List<(bool, String)> history)?
  onAssistantQuery;
  final double speechRate;
  final List<String> suggestions;

  @override
  State<TalkScreen> createState() => _TalkScreenState();
}

class _TalkScreenState extends State<TalkScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entryController;
  late final Animation<double> _inputFade;
  late final Animation<double> _emergeProgress;

  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final List<ChatThread> _localThreads = [];

  int _nextId = 1;
  int? _localActiveThreadId;
  bool? _sidebarOverride;
  double _sidebarWidth = 248;
  bool _hasText = false;
  bool _hasFocus = true;
  String _selectedMode = 'Chat';

  late final TtsPlayer _tts;
  late final GentleRecallService _gentleRecallService =
      widget.recallService ?? GentleRecallService();
  late final bool _ownsTts;
  String? _speakingMessageId;
  final Set<String> _liveAssistantMessageIds = {};

  List<ChatThread> get _threads => widget.threads ?? _localThreads;

  int? get _activeThreadId =>
      widget.threads != null ? widget.activeThreadId : _localActiveThreadId;

  void _setActiveThreadId(int? id) {
    if (widget.threads != null) {
      widget.onActiveThreadChanged?.call(id);
    } else {
      _localActiveThreadId = id;
    }
  }

  ChatThread? get _activeThread {
    final id = _activeThreadId;
    if (id == null) return null;
    for (final thread in _threads) {
      if (thread.id == id) return thread;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _inputFade = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    );
    _emergeProgress = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.38, 1.0, curve: Curves.easeOutCubic),
    );
    _entryController.forward();

    _controller.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);

    _ownsTts = widget.ttsPlayer == null;
    _tts = widget.ttsPlayer ?? OfflineTtsPlayer();
    _tts.setHandlers(
      onComplete: _clearSpeaking,
      onCancel: _clearSpeaking,
      onError: _handleSpeechError,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  void _handleSpeechError() {
    _clearSpeaking();
    final tts = _tts;
    final message = tts is OfflineTtsPlayer ? tts.lastError : null;
    if (message != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _clearSpeaking() {
    if (_speakingMessageId != null && mounted) {
      setState(() => _speakingMessageId = null);
    }
  }

  void _onTextChanged() {
    final next = _controller.text.trim().isNotEmpty;
    if (next != _hasText && mounted) {
      setState(() => _hasText = next);
    }
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus != _hasFocus && mounted) {
      setState(() => _hasFocus = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    if (_ownsTts) {
      _tts.dispose();
    } else {
      _tts.stop();
    }
    _entryController.dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _stopSpeech() async {
    await _tts.stop();
    if (mounted) {
      setState(() => _speakingMessageId = null);
    }
  }

  Future<void> _toggleSpeech(String messageId, String text) async {
    if (_speakingMessageId == messageId) {
      await _stopSpeech();
      return;
    }
    if (_speakingMessageId != null) {
      await _tts.stop();
    }
    if (!mounted) return;
    final localeCode = Localizations.maybeLocaleOf(context)?.languageCode;
    setState(() => _speakingMessageId = messageId);
    if (kIsWeb) {
      // Keep browser speech invocation synchronous inside the tap handler.
      if (localeCode != null) {
        unawaited(_tts.setLanguage(localeCode));
      }
      unawaited(_tts.setSpeechRate(widget.speechRate));
    } else {
      if (localeCode != null) {
        await _tts.setLanguage(localeCode);
      }
      await _tts.setSpeechRate(widget.speechRate);
    }
    if (!mounted || _speakingMessageId != messageId) return;
    await _tts.speak(text);
  }

  void _startNewChat({required bool isWide}) {
    _stopSpeech();
    setState(() {
      _setActiveThreadId(null);
      _controller.clear();
      if (!isWide) _sidebarOverride = false;
    });
    _entryController.forward(from: 0);
    _focusNode.requestFocus();
  }

  void _selectThread(ChatThread thread, {required bool isWide}) {
    _stopSpeech();
    setState(() {
      _setActiveThreadId(thread.id);
      if (!isWide) _sidebarOverride = false;
    });
    _focusNode.requestFocus();
  }

  void _deleteThread(ChatThread thread) {
    setState(() {
      _threads.removeWhere((item) => item.id == thread.id);
      if (_activeThreadId == thread.id) {
        _setActiveThreadId(null);
        _controller.clear();
      }
    });
    if (_speakingMessageId?.startsWith('${thread.id}:') ?? false) {
      _stopSpeech();
    }
    widget.onThreadsChanged?.call(_threads);
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    setState(() {
      var thread = _activeThread;
      if (thread == null) {
        final nextId = _threads.isEmpty
            ? _nextId++
            : _threads.map((t) => t.id).reduce((a, b) => a > b ? a : b) + 1;
        thread = ChatThread(id: nextId, title: text);
        _threads.insert(0, thread);
        _setActiveThreadId(thread.id);
      }
      thread.messages.add(ChatMessage(isUser: true, text: text));
      final recalledReply =
          _gentleRecallService.replyAboutSavedStories(
            text,
            widget.currentRecallContext?.savedStories ?? widget.recallStories,
          ) ??
          _gentleRecallService.replyAboutContextDetails(
            text,
            widget.currentRecallContext,
          );
      final localReply = recalledReply;
      thread.messages.add(
        ChatMessage(isUser: false, text: localReply ?? '.....'),
      );
      _controller.clear();
      thread.updatedAt = DateTime.now();
    });
    final targetThread = _activeThread!;
    final assistantIndex = targetThread.messages.length - 1;
    _liveAssistantMessageIds.add('${targetThread.id}:$assistantIndex');
    final history = targetThread.messages
        .take(assistantIndex - 1)
        .map((message) => (message.isUser, message.text))
        .toList();
    _focusNode.requestFocus();
    widget.onMusicIntent?.call(text);
    widget.onThreadsChanged?.call(_threads);
    final recalledReply =
        _gentleRecallService.replyAboutSavedStories(
          text,
          widget.currentRecallContext?.savedStories ?? widget.recallStories,
        ) ??
        _gentleRecallService.replyAboutContextDetails(
          text,
          widget.currentRecallContext,
        );
    if (recalledReply != null || widget.onAssistantQuery == null) {
      final reply =
          recalledReply ??
          'The on-device assistant is unavailable right now. Supported questions from saved Smriti information can still be answered.';
      _replaceAssistantReply(targetThread, assistantIndex, reply);
      return;
    }
    try {
      final reply = await widget.onAssistantQuery!(text, history);
      _replaceAssistantReply(
        targetThread,
        assistantIndex,
        reply ??
            'The on-device assistant is unavailable right now. Supported questions from saved Smriti information can still be answered.',
      );
    } catch (_) {
      _replaceAssistantReply(
        targetThread,
        assistantIndex,
        'The on-device assistant could not complete that reply. Please try again.',
      );
    }
  }

  void _replaceAssistantReply(ChatThread thread, int index, String text) {
    if (index >= thread.messages.length) return;
    setState(() {
      thread.messages[index] = ChatMessage(isUser: false, text: text);
      thread.updatedAt = DateTime.now();
    });
    widget.onThreadsChanged?.call(_threads);
  }

  void _fillStarter(String starter) {
    _controller.text = starter;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: _controller.text.length),
    );
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 760;
        final sidebarOpen = _sidebarOverride ?? isWide;
        final sidebarWidth = isWide
            ? _sidebarWidth.clamp(248.0, constraints.maxWidth * .55)
            : (constraints.maxWidth - 24).clamp(0.0, _sidebarWidth);

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              left: sidebarOpen && isWide ? _sidebarWidth + 12 : 0,
              child: _buildMainChatArea(sidebarOpen: sidebarOpen),
            ),
            if (sidebarOpen && !isWide)
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _sidebarOverride = false),
                  child: Container(color: Colors.black.withValues(alpha: 0.2)),
                ),
              ),
            if (sidebarOpen)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: _buildSidebar(isWide: isWide, width: sidebarWidth),
              ),
          ],
        );
      },
    );
  }

  Widget _buildSidebar({required bool isWide, required double width}) {
    return Container(
      width: width + (isWide ? 8 : 1),
      decoration: const BoxDecoration(
        color: Color(0xFFFAF8F3),
        border: Border(right: BorderSide(color: AppTheme.cardBorder)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Close sidebar',
                        onPressed: () =>
                            setState(() => _sidebarOverride = false),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                        icon: const Icon(
                          Icons.arrow_back,
                          size: AppTheme.standardIconSize,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _startNewChat(isWide: isWide),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.goldSoft,
                            foregroundColor: AppTheme.ink,
                            minimumSize: const Size(0, 42),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: const BorderSide(
                                color: AppTheme.bottomBarGold,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          label: const Text(
                            'New chat',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: Text(
                    'Recent',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Expanded(
                  child: _threads.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Text(
                            'No recent chats yet',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          itemCount: _threads.length,
                          itemBuilder: (context, index) {
                            final thread = _threads[index];
                            final selected = thread.id == _activeThreadId;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Material(
                                color: selected
                                    ? AppTheme.goldSoft
                                    : Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: BorderSide(
                                    color: selected
                                        ? AppTheme.bottomBarGold
                                        : Colors.transparent,
                                  ),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  hoverColor: AppTheme.goldSoft,
                                  onTap: () =>
                                      _selectThread(thread, isWide: isWide),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.chat_bubble_outline,
                                          size: AppTheme.standardIconSize,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            thread.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodyMedium,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Delete chat',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              _deleteThread(thread),
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 20,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          if (isWide)
            MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (details) {
                  final maxWidth = (MediaQuery.sizeOf(context).width * .55)
                      .clamp(248.0, 560.0);
                  setState(() {
                    _sidebarWidth = (_sidebarWidth + details.delta.dx).clamp(
                      248.0,
                      maxWidth,
                    );
                  });
                },
                child: SizedBox(
                  width: 7,
                  height: double.infinity,
                  child: Center(
                    child: Container(
                      width: 2,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppTheme.cardBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMainChatArea({required bool sidebarOpen}) {
    final activeMessages = _activeThread?.messages ?? const <ChatMessage>[];
    final displayName = widget.userName.trim().isEmpty
        ? 'Friend'
        : widget.userName.trim();

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (_focusNode.hasFocus) _focusNode.unfocus();
      },
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Wrap(
                spacing: 4,
                children: [
                  IconButton(
                    tooltip: sidebarOpen
                        ? 'Close recent chats'
                        : 'Open recent chats',
                    onPressed: () =>
                        setState(() => _sidebarOverride = !sidebarOpen),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    icon: const Icon(
                      Icons.menu,
                      size: AppTheme.standardIconSize,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: activeMessages.isNotEmpty
                ? Column(
                    children: [
                      if (widget.currentRecallContext != null)
                        _CurrentRecallContextBanner(
                          contextData: widget.currentRecallContext!,
                          onClose: widget.onClearRecallContext,
                        ),
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 16,
                          ),
                          itemCount: activeMessages.length,
                          itemBuilder: (context, index) {
                            final msg = activeMessages[index];
                            final messageId =
                                '${_activeThread?.id ?? 0}:$index';
                            final isSpeaking = _speakingMessageId == messageId;
                            if (!msg.isUser && msg.text == '.....') {
                              _liveAssistantMessageIds.add(messageId);
                            }
                            final isLiveAssistant =
                                !msg.isUser &&
                                _liveAssistantMessageIds.contains(messageId);
                            final bubble = msg.isUser
                                ? Container(
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: 14,
                                    ),
                                    constraints: const BoxConstraints(
                                      maxWidth: 680,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.goldSoft,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: AppTheme.bottomBarGold,
                                      ),
                                    ),
                                    child: Text(
                                      msg.text,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodyLarge,
                                    ),
                                  )
                                : _AssistantMessageBubble(
                                    key: ValueKey('assistant-$messageId'),
                                    text: msg.text,
                                    animate: isLiveAssistant,
                                  );
                            if (msg.isUser) {
                              return Align(
                                alignment: Alignment.centerRight,
                                child: bubble,
                              );
                            }
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 8,
                                      right: 6,
                                    ),
                                    child: Image.asset(
                                      SeasonalAssets.chatProfile,
                                      width: 24,
                                      height: 24,
                                      fit: BoxFit.contain,
                                      semanticLabel: 'Smriti response',
                                    ),
                                  ),
                                  Flexible(child: bubble),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    tooltip: isSpeaking
                                        ? 'Pause audio'
                                        : 'Read aloud',
                                    onPressed: () =>
                                        _toggleSpeech(messageId, msg.text),
                                    iconSize: 22,
                                    constraints: const BoxConstraints(
                                      minWidth: 36,
                                      minHeight: 36,
                                    ),
                                    padding: const EdgeInsets.all(6),
                                    icon: Icon(
                                      isSpeaking
                                          ? Icons.pause
                                          : Icons.volume_up_outlined,
                                      size: 22,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: ChatInputBar(
                            controller: _controller,
                            focusNode: _focusNode,
                            hasText: _hasText,
                            hasFocus: _hasFocus,
                            onSubmitted: _submit,
                            autofocus: true,
                          ),
                        ),
                      ),
                    ],
                  )
                : Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 20,
                      ),
                      child: AnimatedBuilder(
                        animation: _entryController,
                        builder: (context, _) => Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.currentRecallContext != null)
                              GentleRecallCard(
                                contextData: widget.currentRecallContext!,
                                service: _gentleRecallService,
                                contributor: widget.userName,
                                onStorySaved: widget.onRecallStorySaved,
                              )
                            else if (widget.recallSuggestionsEnabled &&
                                widget.recallStories.isNotEmpty)
                              GentleRecallCard(
                                contextData: GentleRecallContext(
                                  type: RecallContextType.generalChat,
                                  subject: 'a saved story',
                                  savedStories: widget.recallStories,
                                  languageCode: Localizations.localeOf(
                                    context,
                                  ).languageCode,
                                ),
                                service: _gentleRecallService,
                                contributor: widget.userName,
                                onStorySaved: widget.onRecallStorySaved,
                              ),
                            ChatPromptSection(
                              displayName: displayName,
                              controller: _controller,
                              focusNode: _focusNode,
                              hasText: _hasText,
                              hasFocus: _hasFocus,
                              selectedMode: _selectedMode,
                              onModeChanged: (mode) =>
                                  setState(() => _selectedMode = mode),
                              onFillStarter: () =>
                                  _fillStarter('Help me find the words '),
                              onSubmitted: _submit,
                              suggestions: widget.suggestions,
                              autofocus: true,
                              inputOpacity: _inputFade.value,
                              emergeProgress: _emergeProgress.value,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _CurrentRecallContextBanner extends StatelessWidget {
  const _CurrentRecallContextBanner({required this.contextData, this.onClose});

  final GentleRecallContext contextData;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Material(
    color: AppTheme.goldSoft,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.auto_awesome_outlined),
          const SizedBox(width: 8),
          Expanded(child: Text('Looking at: ${contextData.subject}')),
          IconButton(
            tooltip: 'Clear chat context',
            onPressed: onClose,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    ),
  );
}

Widget _messageText(BuildContext context, String text, TextStyle? style) {
  final spans = <InlineSpan>[];
  final pattern = RegExp(r'(?<![\w])\+?[0-9][0-9() .-]{1,}[0-9](?![\w])');
  var offset = 0;
  for (final match in pattern.allMatches(text)) {
    final number = match.group(0)!.trim();
    final digits = number.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 3 || digits.length > 15) continue;
    spans.add(
      TextSpan(text: text.substring(offset, match.start), style: style),
    );
    spans.add(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () async {
                final uri = Uri(
                  scheme: 'tel',
                  path: number.replaceAll(RegExp(r'[^+0-9]'), ''),
                );
                await launchUrl(uri);
              },
              child: Text(
                number,
                style: style?.copyWith(
                  color: AppTheme.ink,
                  decoration: TextDecoration.underline,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Copy $number',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.copy, size: 15),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: number));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Number copied')),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
    offset = match.end;
  }
  if (spans.isEmpty) return Text(text, style: style);
  spans.add(TextSpan(text: text.substring(offset), style: style));
  return Text.rich(TextSpan(children: spans));
}

class _AssistantMessageBubble extends StatefulWidget {
  const _AssistantMessageBubble({
    super.key,
    required this.text,
    required this.animate,
  });

  final String text;
  final bool animate;

  @override
  State<_AssistantMessageBubble> createState() =>
      _AssistantMessageBubbleState();
}

class _AssistantMessageBubbleState extends State<_AssistantMessageBubble>
    with TickerProviderStateMixin {
  late final AnimationController _fadeController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: widget.animate ? 0 : 1,
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _fadeController,
    curve: Curves.easeOut,
  );
  AnimationController? _typeController;
  String _lastRevealedText = '';

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _fadeController.forward();
      if (widget.text != '.....') {
        _startTypewriter(widget.text);
      }
    }
  }

  @override
  void didUpdateWidget(covariant _AssistantMessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != oldWidget.text &&
        widget.text != '.....' &&
        (widget.animate || oldWidget.text == '.....')) {
      _fadeController.forward();
      _startTypewriter(widget.text);
    }
  }

  void _startTypewriter(String text) {
    _typeController?.dispose();
    final charCount = text.characters.length;
    if (charCount == 0) return;
    _lastRevealedText = text;
    final totalMs = (charCount * 16).clamp(180, 1400);
    _typeController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    )..forward();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _typeController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = widget.text == '.....';
    final style = Theme.of(context).textTheme.bodyLarge;

    Widget content;
    if (isLoading) {
      content = const _AnimatedBoppingDots();
    } else if (_typeController != null && _lastRevealedText == widget.text) {
      final characters = widget.text.characters;
      content = AnimatedBuilder(
        animation: _typeController!,
        builder: (context, _) {
          final visibleCount = (characters.length * _typeController!.value)
              .ceil()
              .clamp(0, characters.length);
          return _messageText(
            context,
            characters.take(visibleCount).toString(),
            style,
          );
        },
      );
    } else {
      content = _messageText(context, widget.text, style);
    }

    return FadeTransition(
      opacity: _opacity,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        constraints: const BoxConstraints(maxWidth: 680),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.cardBorder),
        ),
        child: content,
      ),
    );
  }
}

class _AnimatedBoppingDots extends StatefulWidget {
  const _AnimatedBoppingDots();

  @override
  State<_AnimatedBoppingDots> createState() => _AnimatedBoppingDotsState();
}

class _AnimatedBoppingDotsState extends State<_AnimatedBoppingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Thinking',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(5, (index) {
              final phase = (_controller.value - index * 0.14) % 1.0;
              final bounce = phase < 0.45
                  ? math.sin((phase / 0.45) * math.pi)
                  : 0.0;
              return Padding(
                padding: EdgeInsets.only(right: index == 4 ? 0 : 4),
                child: Transform.translate(
                  offset: Offset(0, -4.5 * bounce),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppTheme.ink,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
