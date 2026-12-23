import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../core/audio/offline_tts_player.dart';
import '../../core/models/chat_thread.dart';
import '../../core/models/gentle_recall.dart';
import '../../core/services/gentle_recall_service.dart';
import '../../core/theme/app_theme.dart';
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
      onError: _clearSpeaking,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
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
    if (localeCode != null) {
      if (kIsWeb) {
        // Invoke browser speech immediately from the tap handler. Awaiting a
        // platform language call first can lose the browser's activation.
        unawaited(_tts.setLanguage(localeCode));
      } else {
        await _tts.setLanguage(localeCode);
      }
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

  void _submit() {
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
      final recalledReply = _gentleRecallService.replyAboutSavedStories(
            text,
            widget.currentRecallContext?.savedStories ?? widget.recallStories,
          ) ??
          _gentleRecallService.replyAboutContextDetails(
            text,
            widget.currentRecallContext,
          );
      thread.messages.add(ChatMessage(
        isUser: false,
        text: recalledReply ??
            'Conversation responses will be connected in the AI companion phase.',
      ));
      _controller.clear();
      thread.updatedAt = DateTime.now();
    });
    _focusNode.requestFocus();
    widget.onMusicIntent?.call(text);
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

        return Stack(
          children: [
            Positioned.fill(
              left: sidebarOpen && isWide ? _sidebarWidth + 12 : 0,
              child: _buildMainChatArea(
                sidebarOpen: sidebarOpen,
                isWide: isWide,
              ),
            ),
            if (sidebarOpen && !isWide)
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _sidebarOverride = false),
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.2),
                  ),
                ),
              ),
            if (sidebarOpen)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: _buildSidebar(isWide: isWide, width: _sidebarWidth),
              ),
          ],
        );
      },
    );
  }

  Widget _buildSidebar({required bool isWide, required double width}) {
    return Container(
      width: width + (isWide ? 12 : 0),
      decoration: const BoxDecoration(
        color: Color(0xFFFAF8F3),
        border: Border(
          right: BorderSide(color: AppTheme.cardBorder),
        ),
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
                        icon: const Icon(
                          Icons.menu,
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
                                  color: AppTheme.bottomBarGold),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          icon: const Icon(
                            Icons.edit_outlined,
                            size: 20,
                          ),
                          label: const Text(
                            'New chat',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600),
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
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Delete chat',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              _deleteThread(thread),
                                          icon: const Icon(Icons.delete_outline,
                                              size: 20),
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
                    _sidebarWidth = (_sidebarWidth + details.delta.dx)
                        .clamp(248.0, maxWidth);
                  });
                },
                child: SizedBox(
                  width: 12,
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

  Widget _buildMainChatArea({
    required bool sidebarOpen,
    required bool isWide,
  }) {
    final activeMessages = _activeThread?.messages ?? const <ChatMessage>[];
    final displayName =
        widget.userName.trim().isEmpty ? 'Friend' : widget.userName.trim();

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
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: sidebarOpen
                        ? 'Close recent chats'
                        : 'Open recent chats',
                    onPressed: () =>
                        setState(() => _sidebarOverride = !sidebarOpen),
                    icon: const Icon(
                      Icons.menu,
                      size: AppTheme.standardIconSize,
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton.icon(
                    onPressed: () => _startNewChat(isWide: isWide),
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: AppTheme.standardIconSize,
                    ),
                    label: const Text('New chat'),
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
                            final bubble = Container(
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 14,
                              ),
                              constraints: const BoxConstraints(maxWidth: 680),
                              decoration: BoxDecoration(
                                color: msg.isUser
                                    ? AppTheme.goldSoft
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: msg.isUser
                                      ? AppTheme.bottomBarGold
                                      : AppTheme.cardBorder,
                                ),
                              ),
                              child: Text(
                                msg.text,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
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
                                    padding:
                                        const EdgeInsets.only(top: 8, right: 6),
                                    child: Image.asset(
                                      'assets/images/chat.png',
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
                                  languageCode: Localizations.localeOf(context)
                                      .languageCode,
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
  const _CurrentRecallContextBanner({
    required this.contextData,
    this.onClose,
  });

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
