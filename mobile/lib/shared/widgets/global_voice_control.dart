import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';

class GlobalVoiceControl extends StatelessWidget {
  const GlobalVoiceControl({
    super.key,
    required this.state,
    required this.onPressed,
  });
  final String state;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final text = switch (state) {
      'listening' => AppStrings.of(context).get('listening'),
      'processing' => AppStrings.of(context).get('thinking'),
      _ => AppStrings.of(context).get('touch'),
    };
    final listening = state == 'listening';
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SizedBox(
            width: double.infinity,
            height: 58,
            child: FilledButton.icon(
              onPressed: onPressed,
              icon: Icon(
                listening ? Icons.graphic_eq : Icons.mic_none,
                size: AppTheme.standardIconSize,
                color: AppTheme.ink,
              ),
              label: Text(
                text,
                style: const TextStyle(
                  fontSize: AppTheme.buttonFontSize,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.ink,
                ),
              ),
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.hovered) ||
                      states.contains(WidgetState.pressed)) {
                    return AppTheme.goldHover;
                  }
                  return listening
                      ? AppTheme.goldHover
                      : AppTheme.bottomBarGold;
                }),
                foregroundColor: const WidgetStatePropertyAll(AppTheme.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
