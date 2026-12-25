import '../models/everyday_records.dart';

/// Extracts a deliberately small, validated reminder intent from a request.
/// Ambiguous time requests are returned as clarification instead of silently
/// choosing a notification time.
class ReminderIntentParser {
  const ReminderIntentParser();

  ReminderIntentResult parse(String input, {DateTime? now}) {
    final text = input.trim();
    final folded = text.toLowerCase();
    if (!RegExp(
      r'\b(remind me|set a reminder|create a reminder)\b',
    ).hasMatch(folded)) {
      return const ReminderIntentResult.notReminder();
    }

    var title = text
        .replaceFirst(
          RegExp(
            r'^.*?\b(?:remind me|set a reminder|create a reminder)\b\s*(?:to|about)?\s*',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    if (title.isEmpty || title.toLowerCase() == text.toLowerCase()) {
      return const ReminderIntentResult.clarify(
        'What would you like me to remind you about?',
      );
    }

    final base = now ?? DateTime.now();
    var date = DateTime(base.year, base.month, base.day);
    var recurrence = ReminderRecurrence.none;
    if (RegExp(
      r'\b(every day|every morning|each day|daily)\b',
    ).hasMatch(folded)) {
      recurrence = ReminderRecurrence.daily;
    } else if (RegExp(r'\b(every weekday|weekdays)\b').hasMatch(folded)) {
      recurrence = ReminderRecurrence.weekdays;
    } else if (RegExp(r'\b(every week|weekly)\b').hasMatch(folded)) {
      recurrence = ReminderRecurrence.weekly;
    }
    if (RegExp(r'\btomorrow\b').hasMatch(folded)) {
      date = date.add(const Duration(days: 1));
    } else if (RegExp(r'\btoday\b').hasMatch(folded)) {
      // Keep today.
    } else {
      final namedDay = RegExp(
        r'\b(next\s+)?(monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b',
      ).firstMatch(folded);
      if (namedDay != null) {
        const weekdayNames = {
          'monday': DateTime.monday,
          'tuesday': DateTime.tuesday,
          'wednesday': DateTime.wednesday,
          'thursday': DateTime.thursday,
          'friday': DateTime.friday,
          'saturday': DateTime.saturday,
          'sunday': DateTime.sunday,
        };
        final wanted = weekdayNames[namedDay.group(2)]!;
        var delta = (wanted - date.weekday + 7) % 7;
        if (delta == 0 || namedDay.group(1) != null) delta += 7;
        date = date.add(Duration(days: delta));
      }
    }

    final timeMatch = RegExp(
      r'\b(?:at\s*)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b|\b(?:at\s*)(\d{1,2}):(\d{2})\b',
    ).firstMatch(folded);
    if (timeMatch == null) {
      return ReminderIntentResult.clarify(
        'What time should I set “${_cleanTitle(title)}” for?',
        draftTitle: _cleanTitle(title),
        recurrence: recurrence,
        category: _category(folded),
      );
    }

    var hour = int.parse(timeMatch.group(1) ?? timeMatch.group(4)!);
    final minute = int.parse(timeMatch.group(2) ?? timeMatch.group(5) ?? '0');
    final meridiem = timeMatch.group(3);
    if (minute > 59 ||
        hour > 23 ||
        (meridiem != null && (hour < 1 || hour > 12))) {
      return const ReminderIntentResult.clarify(
        'Please tell me a valid reminder time, such as 8 AM.',
      );
    }
    if (meridiem == 'pm' && hour != 12) hour += 12;
    if (meridiem == 'am' && hour == 12) hour = 0;
    title = _cleanTitle(title);
    final scheduledAt = DateTime(date.year, date.month, date.day, hour, minute);
    if (scheduledAt.isBefore(base) && recurrence == ReminderRecurrence.none) {
      return const ReminderIntentResult.clarify(
        'That time has already passed. What future date and time should I use?',
      );
    }
    return ReminderIntentResult.create(
      ReminderRecord(
        text: title,
        scheduledAt: scheduledAt,
        recurrence: recurrence,
        category: _category(folded),
        notificationEnabled: true,
      ),
    );
  }

  ReminderCategory _category(String text) =>
      RegExp(r'\b(medicine|medication|pill|dose)\b').hasMatch(text)
      ? ReminderCategory.health
      : RegExp(r'\b(appointment|doctor|clinic)\b').hasMatch(text)
      ? ReminderCategory.appointment
      : RegExp(r'\b(call|visit)\b').hasMatch(text)
      ? ReminderCategory.family
      : RegExp(r'\b(water|plant|home|clean)\b').hasMatch(text)
      ? ReminderCategory.household
      : ReminderCategory.personal;

  String _cleanTitle(String value) => value
      .replaceAll(
        RegExp(
          r'\b(tomorrow|today|next\s+\w+|every\s+\w+|daily|weekly|weekdays)\b',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll(
        RegExp(
          r'\b(?:at\s*)?\d{1,2}(?::\d{2})?\s*(?:am|pm)\b',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceFirst(RegExp(r'^(?:to|about)\s+', caseSensitive: false), '')
      .replaceAll(RegExp(r'^[, .]+|[, .]+$'), '')
      .trim();
}

class ReminderIntentResult {
  const ReminderIntentResult._({
    required this.isReminder,
    this.reminder,
    this.clarification,
    this.draftTitle,
    this.recurrence = ReminderRecurrence.none,
    this.category = ReminderCategory.personal,
  });

  const ReminderIntentResult.notReminder() : this._(isReminder: false);
  const ReminderIntentResult.clarify(
    String text, {
    String? draftTitle,
    ReminderRecurrence recurrence = ReminderRecurrence.none,
    ReminderCategory category = ReminderCategory.personal,
  }) : this._(
         isReminder: true,
         clarification: text,
         draftTitle: draftTitle,
         recurrence: recurrence,
         category: category,
       );
  const ReminderIntentResult.create(ReminderRecord value)
    : this._(isReminder: true, reminder: value);

  final bool isReminder;
  final ReminderRecord? reminder;
  final String? clarification;
  final String? draftTitle;
  final ReminderRecurrence recurrence;
  final ReminderCategory category;
}
