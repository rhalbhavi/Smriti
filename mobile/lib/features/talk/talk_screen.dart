import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class TalkScreen extends StatefulWidget {
  const TalkScreen({super.key, this.userName = 'Friend'});

  final String userName;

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
  final List<({bool isUser, String text})> _messages = [];

  bool _hasText = false;
  bool _hasFocus = true;
  String _selectedMode = 'Chat';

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

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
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
    _entryController.dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _messages.add((isUser: true, text: text));
      _messages.add((
        isUser: false,
        text:
            'Conversation responses will be connected in the AI companion phase.',
      ));
      _controller.clear();
    });
    _focusNode.requestFocus();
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
    if (_messages.isNotEmpty) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          if (_focusNode.hasFocus) _focusNode.unfocus();
        },
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  return Align(
                    alignment: msg.isUser
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      constraints: const BoxConstraints(maxWidth: 520),
                      decoration: BoxDecoration(
                        color: msg.isUser ? AppTheme.goldSoft : Colors.white,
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
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: _buildInputBar(),
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (_focusNode.hasFocus) _focusNode.unfocus();
      },
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: AnimatedBuilder(
              animation: _entryController,
              builder: (context, _) {
                final emerge = _emergeProgress.value;
                final slideDistance = 56.0 * (1.0 - emerge);

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Above-center content emerging upward from center input
                    Transform.translate(
                      offset: Offset(0, slideDistance),
                      child: Opacity(
                        opacity: emerge,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Hello, ${widget.userName.trim().isEmpty ? 'Friend' : widget.userName.trim()}!',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(fontSize: 32),
                            ),
                            const SizedBox(height: 14),
                            OutlinedButton(
                              onPressed: () =>
                                  _fillStarter('Help me find the words '),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: AppTheme.goldSoft,
                                foregroundColor: AppTheme.ink,
                                side: const BorderSide(
                                  color: AppTheme.bottomBarGold,
                                ),
                                minimumSize: const Size(0, 44),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 10,
                                ),
                              ),
                              child: const Text(
                                'Help me find the words',
                                style: TextStyle(
                                  fontSize: AppTheme.buttonFontSize,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                          ],
                        ),
                      ),
                    ),

                    // Center input field fading in first
                    FadeTransition(
                      opacity: _inputFade,
                      child: _buildInputBar(),
                    ),

                    // Below-center content emerging downward from center input
                    Transform.translate(
                      offset: Offset(0, -slideDistance),
                      child: Opacity(
                        opacity: emerge,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(height: 18),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _ModePill(
                                  label: 'Chat',
                                  selected: _selectedMode == 'Chat',
                                  onTap: () =>
                                      setState(() => _selectedMode = 'Chat'),
                                ),
                                const SizedBox(width: 8),
                                _ModePill(
                                  label: 'Task',
                                  selected: _selectedMode == 'Task',
                                  onTap: () =>
                                      setState(() => _selectedMode = 'Task'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'I’m here whenever you’d like to talk.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return TapRegion(
      onTapOutside: (_) {
        if (_focusNode.hasFocus) {
          _focusNode.unfocus();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(
            color: _hasFocus ? AppTheme.bottomBarGold : AppTheme.cardBorder,
            width: _hasFocus ? 2 : 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Add',
              onPressed: () => _focusNode.requestFocus(),
              icon: const Icon(Icons.add, size: AppTheme.standardIconSize),
            ),
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                autofocus: true,
                cursorColor: AppTheme.ink,
                style: const TextStyle(
                  fontSize: 18,
                  color: AppTheme.ink,
                ),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  hintText: 'Ask Smriti',
                  hintStyle: TextStyle(
                    fontSize: 18,
                    color: Color(0xFF7A736D),
                  ),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Voice input',
              onPressed: () {},
              icon: const Icon(
                Icons.mic_none,
                size: AppTheme.standardIconSize,
              ),
            ),
            if (_hasText) ...[
              const SizedBox(width: 4),
              Tooltip(
                message: 'Submit',
                child: Material(
                  color: AppTheme.bottomBarGold,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    hoverColor: AppTheme.goldHover,
                    onTap: _submit,
                    child: const Padding(
                      padding: EdgeInsets.all(10),
                      child: Icon(
                        Icons.arrow_upward,
                        size: AppTheme.standardIconSize,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        backgroundColor: selected ? AppTheme.bottomBarGold : Colors.transparent,
        foregroundColor: AppTheme.ink,
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        shape: const StadiumBorder(),
      ).copyWith(
        overlayColor: WidgetStatePropertyAll(
          selected ? AppTheme.goldHover : AppTheme.goldSoft,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppTheme.buttonFontSize,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: AppTheme.ink,
        ),
      ),
    );
  }
}
