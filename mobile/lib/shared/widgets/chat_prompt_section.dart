import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/seasonal_assets.dart';

class ChatInputBar extends StatelessWidget {
  const ChatInputBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hasText,
    required this.hasFocus,
    required this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasText;
  final bool hasFocus;
  final VoidCallback onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    const glowColor = AppTheme.bottomBarGold;
    return TapRegion(
      onTapOutside: (_) {
        if (focusNode.hasFocus) {
          focusNode.unfocus();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: glowColor, width: 2),
          boxShadow: [
            BoxShadow(
              color: glowColor.withValues(alpha: hasFocus ? 0.55 : 0.35),
              blurRadius: hasFocus ? 22 : 16,
              spreadRadius: hasFocus ? 2 : 1,
              offset: const Offset(0, 2),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 320;
            return Row(
              children: [
                if (!compact)
                  IconButton(
                    tooltip: 'Add',
                    onPressed: () => focusNode.requestFocus(),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    icon: const Icon(
                      Icons.add,
                      size: AppTheme.standardIconSize,
                    ),
                  ),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    autofocus: autofocus,
                    cursorColor: AppTheme.ink,
                    style: const TextStyle(fontSize: 20, color: AppTheme.ink),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSubmitted(),
                    decoration: const InputDecoration(
                      hintText: 'Ask Smriti',
                      hintStyle: TextStyle(
                        fontSize: 20,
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
                if (!compact)
                  IconButton(
                    tooltip: 'Voice input',
                    onPressed: () {},
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    icon: const Icon(
                      Icons.mic_none,
                      size: AppTheme.standardIconSize,
                    ),
                  ),
                if (hasText) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: 'Submit',
                    child: Material(
                      color: AppTheme.bottomBarGold,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        hoverColor: AppTheme.goldHover,
                        onTap: onSubmitted,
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
            );
          },
        ),
      ),
    );
  }
}

class ChatPromptSection extends StatelessWidget {
  const ChatPromptSection({
    super.key,
    required this.displayName,
    required this.controller,
    required this.focusNode,
    required this.hasText,
    required this.hasFocus,
    required this.selectedMode,
    required this.onModeChanged,
    required this.onFillStarter,
    required this.onSubmitted,
    this.suggestions = const [
      'Create a reminder',
      'Plan an activity for me',
      'Add a medication',
      'Play my favorite songs',
    ],
    this.onSuggestionTap,
    this.autofocus = false,
    this.inputOpacity = 1.0,
    this.emergeProgress = 1.0,
    this.showGreeting = true,
    this.showCompanionImage = true,
  });

  final String displayName;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasText;
  final bool hasFocus;
  final String selectedMode;
  final ValueChanged<String> onModeChanged;
  final VoidCallback onFillStarter;
  final VoidCallback onSubmitted;
  final List<String> suggestions;
  final ValueChanged<String>? onSuggestionTap;
  final bool autofocus;
  final double inputOpacity;
  final double emergeProgress;
  final bool showGreeting;
  final bool showCompanionImage;

  @override
  Widget build(BuildContext context) {
    final slideDistance = 56.0 * (1.0 - emergeProgress);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 960),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Transform.translate(
            offset: Offset(0, slideDistance),
            child: Opacity(
              opacity: emergeProgress,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showCompanionImage)
                    Semantics(
                      image: true,
                      label: 'Smriti companion',
                      child: const _FloatingCompanionImage(),
                    ),
                  if (showGreeting) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Hello, $displayName!',
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.headlineMedium?.copyWith(fontSize: 34),
                    ),
                    const SizedBox(height: 14),
                  ] else
                    const SizedBox(height: 14),
                  OutlinedButton(
                    onPressed: onFillStarter,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppTheme.goldSoft,
                      foregroundColor: AppTheme.ink,
                      side: const BorderSide(color: AppTheme.bottomBarGold),
                      minimumSize: const Size(0, 48),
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
          Opacity(
            opacity: inputOpacity,
            child: ChatInputBar(
              controller: controller,
              focusNode: focusNode,
              hasText: hasText,
              hasFocus: hasFocus,
              onSubmitted: onSubmitted,
              autofocus: autofocus,
            ),
          ),
          Transform.translate(
            offset: Offset(0, -slideDistance),
            child: Opacity(
              opacity: emergeProgress,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 16),
                  for (final suggestion in suggestions.take(4)) ...[
                    OutlinedButton(
                      onPressed: () {
                        if (onSuggestionTap != null) {
                          onSuggestionTap!(suggestion);
                        } else {
                          controller.text = suggestion;
                          controller.selection = TextSelection.fromPosition(
                            TextPosition(offset: controller.text.length),
                          );
                          focusNode.requestFocus();
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        backgroundColor: const Color(0xFFEAF3FF),
                        foregroundColor: AppTheme.ink,
                        side: const BorderSide(color: Color(0xFF7EB0F5)),
                        minimumSize: const Size(0, 47),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 19,
                          vertical: 9,
                        ),
                      ),
                      child: Text(
                        suggestion,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: AppTheme.buttonFontSize - 1,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 4),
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
      ),
    );
  }
}

class _FloatingCompanionImage extends StatefulWidget {
  const _FloatingCompanionImage();

  @override
  State<_FloatingCompanionImage> createState() =>
      _FloatingCompanionImageState();
}

class _FloatingCompanionImageState extends State<_FloatingCompanionImage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _floatController,
    child: Image.asset(
      SeasonalAssets.chatLanding,
      width: 68,
      height: 68,
      fit: BoxFit.contain,
    ),
    builder: (context, child) => Transform.translate(
      offset: Offset(
        0,
        -4.5 * Curves.easeInOut.transform(_floatController.value),
      ),
      child: child,
    ),
  );
}
