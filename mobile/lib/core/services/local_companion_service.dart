import '../models/everyday_records.dart';
import '../models/gentle_recall.dart';
import 'reminder_occurrences.dart';

/// Answers a small set of requests directly from records already on-device.
/// It deliberately returns no answer for open-ended questions: those use the
/// bundled local language model service.
class LocalCompanionService {
  const LocalCompanionService();

  String? answer({
    required String query,
    required List<ReminderRecord> reminders,
    required List<MedicationRecord> medications,
    required List<ContactRecord> contacts,
    required List<RecallStory> stories,
    DateTime? now,
  }) {
    final folded = query.trim().toLowerCase();
    final date = now ?? DateTime.now();

    final asksWeather = RegExp(
      r'\b(weather|forecast|temperature|raining|rainy|sunny|cloudy|humid|windy|degrees|celsius|fahrenheit)\b',
    ).hasMatch(folded);
    if (asksWeather) {
      return "I'm sorry, I don't have access to live weather updates right now. You can check the weather on the Home screen when location is enabled.";
    }

    final locationMatch = RegExp(
      r"\bwhere(?:'s| is| are)\s+(my\s+[a-z]+(?:\s+[a-z]+)?|he|she|they)\b",
    ).firstMatch(folded);
    if (locationMatch != null) {
      final target = locationMatch.group(1)?.trim() ?? '';
      if (target.startsWith('my ')) {
        final spokenTarget = 'your ${target.substring(3)}';
        return "I'm sorry, I don't know where $spokenTarget is right now, and I don't have access to live location information. If you'd like, you can reach out from My Contacts.";
      }
      return "I'm sorry, I don't know where they are right now, and I don't have access to live location information.";
    }

    final asksTomorrow = RegExp(
      r'\b(tomorrow|coming up tomorrow)\b',
    ).hasMatch(folded);
    final asksSchedule =
        !asksWeather &&
        RegExp(
          r'\b(reminders?|medications?|medicine|pills?|dose|dosage|schedule|tasks?|appointments?|events?|plans?|what am i doing|what is coming up|what’s coming up|whats coming up|what do i have|anything planned|anything scheduled|anything due|my day)\b',
        ).hasMatch(folded);
    if (asksSchedule) {
      final from = asksTomorrow
          ? DateTime(
              date.year,
              date.month,
              date.day,
            ).add(const Duration(days: 1))
          : date;
      final items = ReminderOccurrenceService().upcoming(
        reminders: reminders,
        medications: medications,
        from: from,
        days: 1,
      );
      final dayLabel = asksTomorrow ? 'tomorrow' : 'today';
      if (items.isEmpty) {
        return 'You have no upcoming reminders or medication doses saved for $dayLabel.';
      }
      final lines = items.take(8).map((item) {
        final time = TimeOfDayLabel.format(item.dueAt);
        if (item.isMedication) {
          final dosage = item.dosage.trim().isEmpty ? '' : ', ${item.dosage}';
          return '• $time — ${item.title}$dosage (medication)';
        }
        final label = item.isRefill ? 'refill reminder' : 'reminder';
        return '• $time — ${item.title} ($label)';
      });
      return 'Here is what you have planned for $dayLabel:\n${lines.join('\n')}';
    }

    final feelingReply = _replyToFeeling(folded);
    if (feelingReply != null) return feelingReply;

    if (folded.contains('birthday')) {
      final person = _personMentioned(folded, contacts);
      if (person == null) {
        return contacts.any((item) => item.birthday != null)
            ? 'Whose birthday would you like to check?'
            : 'I could not find any saved birthdays in your contacts.';
      }
      final birthday = person.birthday;
      if (birthday == null) {
        return 'I do not have a birthday saved for ${person.name}.';
      }
      final dateLabel = '${_monthName(birthday.month)} ${birthday.day}';
      return '${person.name}’s saved birthday is $dateLabel.';
    }

    final recall = _findStory(folded, stories);
    if (recall != null) return recall;

    if (folded.contains('reminder') || folded.contains('medication')) {
      return null;
    }
    return null;
  }

  String? _replyToFeeling(String query) {
    final feelsDown = RegExp(
      r"\b(i(?:'m| am|m)?\s+(?:feeling\s+)?(?:very\s+|so\s+|really\s+|a bit\s+|a little\s+)?(?:sad|down|upset|unhappy|depressed|low|blue|crying))\b|\bfeel\s+(?:so\s+|really\s+|very\s+)?(?:sad|down|upset|unhappy|low)\b",
    ).hasMatch(query);
    if (feelsDown) {
      return "I'm really sorry you're feeling sad right now. It's okay to feel that way, and I'm right here with you. Would you like to talk about what's on your mind, or listen to a favorite song together?";
    }
    final feelsLonely = RegExp(
      r"\b(i(?:'m| am|m)?\s+(?:feeling\s+)?(?:very\s+|so\s+|really\s+)?(?:lonely|alone|isolated))\b|\bfeel\s+(?:so\s+|really\s+|very\s+)?(?:lonely|alone)\b",
    ).hasMatch(query);
    if (feelsLonely) {
      return "I'm sorry you're feeling lonely. You don't have to sit with that alone—I'm here to keep you company. We could chat about a happy memory, or you could look at My Contacts to call someone you love.";
    }
    final feelsWorried = RegExp(
      r"\b(i(?:'m| am|m)?\s+(?:feeling\s+)?(?:very\s+|so\s+|really\s+|a bit\s+|a little\s+)?(?:worried|anxious|scared|afraid|nervous|stressed|overwhelmed|confused|lost))\b|\bfeel\s+(?:so\s+|really\s+|very\s+)?(?:worried|anxious|scared|afraid|nervous|stressed|confused)\b",
    ).hasMatch(query);
    if (feelsWorried) {
      return "I'm sorry you're feeling that way. Take a slow, gentle breath with me—you're safe right here. If you want to tell me what's making you feel uneasy, I'm listening.";
    }
    final feelsAngry = RegExp(
      r"\b(i(?:'m| am|m)?\s+(?:feeling\s+)?(?:very\s+|so\s+|really\s+)?(?:angry|frustrated|annoyed|mad))\b|\bfeel\s+(?:so\s+|really\s+|very\s+)?(?:angry|frustrated|annoyed)\b",
    ).hasMatch(query);
    if (feelsAngry) {
      return "I hear how frustrating that must feel, and it's completely understandable. I'm here to listen whenever you want to share more—no rush at all.";
    }
    final feelsHappy = RegExp(
      r"\b(i(?:'m| am|m)?\s+(?:feeling\s+)?(?:very\s+|so\s+|really\s+)?(?:happy|glad|great|good|wonderful|grateful|excited|peaceful))\b",
    ).hasMatch(query);
    if (feelsHappy) {
      return "That makes me so happy to hear! I'd love to hear what's bringing you joy today.";
    }
    return null;
  }

  ContactRecord? _personMentioned(String query, List<ContactRecord> contacts) {
    final matches = contacts.where((contact) {
      final name = contact.name.trim().toLowerCase();
      return name.isNotEmpty && query.contains(name);
    }).toList();
    return matches.length == 1 ? matches.single : null;
  }

  String? _findStory(String query, List<RecallStory> stories) {
    final recallTerms = ['remember', 'memory', 'memories', 'story', 'told me'];
    if (!recallTerms.any(query.contains)) return null;
    final words = query
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((word) => word.length > 3)
        .toSet();
    final ranked =
        stories
            .map((story) {
              final body = '${story.title} ${story.text}'.toLowerCase();
              return (story: story, score: words.where(body.contains).length);
            })
            .where((item) => item.score > 0)
            .toList()
          ..sort((a, b) => b.score.compareTo(a.score));
    if (ranked.isEmpty) {
      return 'I could not find a saved story that matches. Would you like to share one?';
    }
    final story = ranked.first.story;
    final source = switch (story.source) {
      RecallStorySource.user => 'You shared',
      RecallStorySource.family =>
        story.contributor == null
            ? 'Your family shared'
            : '${story.contributor} shared',
      RecallStorySource.aiSummary => 'A saved AI summary says',
    };
    return '$source “${story.title}”: ${story.text}';
  }

  String _monthName(int month) => const [
    '',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][month];
}

class TimeOfDayLabel {
  static String format(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final minute = value.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${value.hour < 12 ? 'AM' : 'PM'}';
  }
}
