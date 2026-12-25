import '../models/everyday_records.dart';
import '../models/gentle_recall.dart';

enum DayPhase { morning, noon, evening, night }

class PromptSuggestionContext {
  const PromptSuggestionContext({
    this.reminders = const [],
    this.medications = const [],
    this.contacts = const [],
    this.stories = const [],
    this.lastChatTopic,
    this.lastMusicTitle,
  });

  final List<ReminderRecord> reminders;
  final List<MedicationRecord> medications;
  final List<ContactRecord> contacts;
  final List<RecallStory> stories;
  final String? lastChatTopic;
  final String? lastMusicTitle;

  String toSummary() {
    final parts = <String>[];
    final chat = lastChatTopic?.trim();
    if (chat != null && chat.isNotEmpty) {
      parts.add('Last chat topic: $chat');
    }
    if (reminders.isNotEmpty) {
      parts.add('Recent reminder: ${reminders.first.text}');
    }
    if (medications.isNotEmpty) {
      parts.add('Saved medication: ${medications.first.name}');
    }
    if (contacts.isNotEmpty) {
      parts.add('Contact: ${contacts.first.name}');
    }
    if (stories.isNotEmpty) {
      parts.add('Recent memory/photo story: ${stories.first.title}');
    }
    final music = lastMusicTitle?.trim();
    if (music != null && music.isNotEmpty) {
      parts.add('Recent music: $music');
    }
    return parts.isEmpty ? 'No recent activity yet.' : parts.join('\n');
  }
}

class PromptSuggestionService {
  const PromptSuggestionService();

  static const int maxSuggestions = 4;

  static DayPhase phaseForTime(DateTime now) {
    final hour = now.hour;
    if (hour >= 5 && hour < 12) return DayPhase.morning;
    if (hour >= 12 && hour < 17) return DayPhase.noon;
    if (hour >= 17 && hour < 21) return DayPhase.evening;
    return DayPhase.night;
  }

  static String phaseLabel(DayPhase phase) => switch (phase) {
    DayPhase.morning => 'morning',
    DayPhase.noon => 'afternoon',
    DayPhase.evening => 'evening',
    DayPhase.night => 'night',
  };

  List<String> buildSuggestions({
    DateTime? now,
    PromptSuggestionContext context = const PromptSuggestionContext(),
  }) {
    final phase = phaseForTime(now ?? DateTime.now());
    final candidates = <String>[];

    final hasMedications = context.medications.isNotEmpty;
    final hasReminders = context.reminders.isNotEmpty;
    final firstContact = context.contacts
        .where((item) => item.name.trim().isNotEmpty)
        .firstOrNull;
    final firstStory = context.stories
        .where((item) => item.title.trim().isNotEmpty)
        .firstOrNull;
    final lastChat = _shortTopic(context.lastChatTopic);
    final lastMusic = _shortTopic(context.lastMusicTitle);

    switch (phase) {
      case DayPhase.morning:
        candidates.add(
          hasReminders ? 'Check today’s reminders' : 'Create a reminder',
        );
        candidates.add(
          hasMedications ? 'Check my medications' : 'Add a medication',
        );
        candidates.add('Plan an activity for me');
        candidates.add(
          lastMusic != null
              ? 'Play $lastMusic'
              : 'Play my favorite songs',
        );
      case DayPhase.noon:
        candidates.add('Plan an activity for me');
        candidates.add('Create a reminder');
        candidates.add(
          firstStory != null
              ? 'Look back at ${firstStory.title}'
              : 'Look at my favorite photos',
        );
        candidates.add(
          hasMedications ? 'Check my medications' : 'Add a medication',
        );
      case DayPhase.evening:
        candidates.add(
          lastMusic != null
              ? 'Play $lastMusic'
              : 'Play my favorite songs',
        );
        candidates.add(
          firstContact != null
              ? 'Talk about ${firstContact.name}'
              : 'Call someone I love',
        );
        candidates.add(
          hasMedications ? 'Check my medications' : 'Add a medication',
        );
        candidates.add('Create a reminder');
      case DayPhase.night:
        candidates.add(
          lastMusic != null
              ? 'Play $lastMusic'
              : 'Play calming music',
        );
        candidates.add(
          lastChat != null
              ? 'Continue talking about $lastChat'
              : 'Talk about my day',
        );
        candidates.add('Create a reminder');
        candidates.add(
          hasMedications ? 'Check my medications' : 'Add a medication',
        );
    }

    // Prioritize a fresh activity tie-in when present (still max 4).
    if (lastChat != null &&
        (phase == DayPhase.noon || phase == DayPhase.evening)) {
      candidates.insert(1, 'Talk more about $lastChat');
    } else if (firstContact != null && phase == DayPhase.morning) {
      candidates.insert(2, 'Check in with ${firstContact.name}');
    }

    final fallbacks = <String>[
      'Create a reminder',
      'Plan an activity for me',
      'Add a medication',
      'Play my favorite songs',
    ];

    final result = <String>[];
    final seen = <String>{};
    for (final raw in [...candidates, ...fallbacks]) {
      final value = raw.trim();
      if (value.isEmpty) continue;
      final key = value.toLowerCase();
      if (seen.add(key)) {
        result.add(value);
      }
      if (result.length >= maxSuggestions) break;
    }
    return result;
  }

  String buildAiPrompt({
    required DateTime now,
    required PromptSuggestionContext context,
  }) {
    final phase = phaseLabel(phaseForTime(now));
    return 'Generate exactly 4 short, warm, helpful button suggestions for a senior companion app during the $phase. '
        'Base them gently on this user activity:\n${context.toSummary()}\n'
        'Rules: 3 to 6 words each, one per line, no numbering, no bullets, no quotes, simple friendly language. '
        'Include practical ideas like reminders, medications, activities, music, memories, or talking.';
  }

  List<String> parseAiSuggestions(
    String rawOutput, {
    required List<String> fallback,
  }) {
    final parsed = <String>[];
    final seen = <String>{};
    for (final line in rawOutput.split(RegExp(r'\r?\n'))) {
      var cleaned = line.trim();
      if (cleaned.isEmpty) continue;
      cleaned = cleaned
          .replaceFirst(RegExp(r'^(?:[-*•]|\d+[.)])\s*'), '')
          .replaceAll(RegExp(r'^["“”\x27]+|["“”\x27]+$'), '')
          .trim();
      if (cleaned.length < 4 || cleaned.length > 44) continue;
      final key = cleaned.toLowerCase();
      if (seen.add(key)) {
        parsed.add(cleaned);
      }
      if (parsed.length >= maxSuggestions) break;
    }
    if (parsed.isEmpty) {
      return fallback.take(maxSuggestions).toList();
    }
    for (final item in fallback) {
      if (parsed.length >= maxSuggestions) break;
      final key = item.toLowerCase();
      if (seen.add(key)) parsed.add(item);
    }
    return parsed.take(maxSuggestions).toList();
  }

  String? _shortTopic(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return null;
    if (value.length <= 24) return value;
    final words = value.split(RegExp(r'\s+'));
    final buffer = StringBuffer();
    for (final word in words) {
      final candidate = buffer.isEmpty ? word : '${buffer.toString()} $word';
      if (candidate.length > 22) break;
      buffer
        ..clear()
        ..write(candidate);
    }
    final result = buffer.toString().trim();
    return result.isEmpty ? null : result;
  }
}
