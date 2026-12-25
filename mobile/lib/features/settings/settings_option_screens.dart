import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';

class AccessibilitySettingsScreen extends StatelessWidget {
  const AccessibilitySettingsScreen({
    super.key,
    required this.textScale,
    required this.onTextScaleChanged,
  });

  final double textScale;
  final ValueChanged<double> onTextScaleChanged;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
    children: [
      Text('Accessibility', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Text size',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              const Text('Adjust text throughout Smriti.'),
              Slider(
                value: textScale.clamp(0.8, 1.5).toDouble(),
                min: 0.8,
                max: 1.5,
                divisions: 14,
                label: '${(textScale * 100).round()}%',
                onChanged: onTextScaleChanged,
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [Text('Smaller'), Text('Larger')],
              ),
            ],
          ),
        ),
      ),
      const Card(
        child: ListTile(
          leading: Icon(Icons.visibility_outlined),
          title: Text('Preview'),
          subtitle: Text(
            'Smriti can help with your day, reminders, and conversations.',
            style: TextStyle(fontSize: 16),
          ),
        ),
      ),
    ],
  );
}

class VoiceSettingsScreen extends StatelessWidget {
  const VoiceSettingsScreen({
    super.key,
    required this.locale,
    required this.speechRate,
    required this.onSpeechRateChanged,
  });

  final Locale locale;
  final double speechRate;
  final ValueChanged<double> onSpeechRateChanged;

  @override
  Widget build(BuildContext context) {
    final language = AppStrings.languageOptions
        .firstWhere(
          (item) => item.locale.languageCode == locale.languageCode,
          orElse: () => AppStrings.languageOptions.first,
        )
        .englishName;
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
      children: [
        Text('Voice', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Speaking speed',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                Slider(
                  value: speechRate.clamp(0.25, 0.8).toDouble(),
                  min: 0.25,
                  max: 0.8,
                  divisions: 11,
                  label: speechRate < 0.42
                      ? 'Slower'
                      : speechRate > 0.62
                      ? 'Faster'
                      : 'Normal',
                  onChanged: onSpeechRateChanged,
                ),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [Text('Slower'), Text('Faster')],
                ),
              ],
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.record_voice_over_outlined),
            title: const Text('Voice language'),
            subtitle: Text(language),
            trailing: const Icon(Icons.language),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.mic_none),
            title: Text('Touch to Speak'),
            subtitle: Text(
              'Use the microphone button on the bottom bar to talk with Smriti.',
            ),
          ),
        ),
      ],
    );
  }
}
