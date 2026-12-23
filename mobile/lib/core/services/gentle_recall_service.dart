import '../models/gentle_recall.dart';

class GentleRecallService {
  static const _phrases = <RecallContextType, Map<RecallPromptStyle, String>>{
    RecallContextType.photo: {
      RecallPromptStyle.recognition: 'Does this photograph look familiar?',
      RecallPromptStyle.supportedRecall:
          'Would a saved detail help me explore this photograph?',
      RecallPromptStyle.openRecall:
          'What comes to mind when I look at this photograph?',
    },
    RecallContextType.video: {
      RecallPromptStyle.recognition: 'Does this video look familiar?',
      RecallPromptStyle.supportedRecall:
          'Would a saved detail help me explore this video?',
      RecallPromptStyle.openRecall: 'Does this video remind me of somewhere?',
    },
    RecallContextType.music: {
      RecallPromptStyle.recognition: 'Have I heard this song before?',
      RecallPromptStyle.supportedRecall:
          'Would a saved detail help me explore this song?',
      RecallPromptStyle.openRecall:
          'Does this song remind me of someone or a moment?',
    },
    RecallContextType.contact: {
      RecallPromptStyle.recognition:
          'Would I like to look through saved moments with this person?',
      RecallPromptStyle.supportedRecall:
          'Would a saved story help me revisit a moment with this person?',
      RecallPromptStyle.openRecall:
          'Would I like to share a story about this person?',
    },
    RecallContextType.story: {
      RecallPromptStyle.recognition: 'Does this story look familiar?',
      RecallPromptStyle.supportedRecall:
          'Would a saved detail help me revisit this story?',
      RecallPromptStyle.openRecall:
          'Would I like to share more about this story?',
    },
    RecallContextType.place: {
      RecallPromptStyle.recognition: 'Does this place look familiar?',
      RecallPromptStyle.supportedRecall:
          'Would a saved detail help me explore this place?',
      RecallPromptStyle.openRecall:
          'Would I like to share a story about this place?',
    },
    RecallContextType.calendar: {
      RecallPromptStyle.recognition:
          'Does this day bring a saved moment to mind?',
      RecallPromptStyle.supportedRecall:
          'Would a saved detail help me revisit this day?',
      RecallPromptStyle.openRecall:
          'Would I like to share a memory connected with this day?',
    },
    RecallContextType.generalChat: {
      RecallPromptStyle.recognition:
          'Would I like to look through a saved story?',
      RecallPromptStyle.supportedRecall:
          'Would a saved detail help me revisit a story?',
      RecallPromptStyle.openRecall:
          'Would I like to revisit a saved story or share something new?',
    },
  };

  final Set<String> _dismissedSuggestionIds = {};
  final Set<String> _shownPromptKeys = {};

  GentleRecallPrompt promptFor(
    GentleRecallContext context, {
    RecallPromptStyle? style,
  }) {
    final selectedStyle = style ?? _defaultStyle(context.type);
    final key = '${context.type.name}:${context.contentId ?? context.subject}';
    _shownPromptKeys.add('$key:${selectedStyle.name}');
    final hint = hintFor(context);
    return GentleRecallPrompt(
      contextType: context.type,
      style: selectedStyle,
      prompt: _phrases[context.type]![selectedStyle]!,
      actions: RecallAction.values,
      hintAvailable: hint != null,
      hint: hint,
    );
  }

  List<RecallPromptStyle> availableStylesFor(
    GentleRecallContext context,
    RecallPromptStyle current,
  ) {
    final key = '${context.type.name}:${context.contentId ?? context.subject}';
    final unused = RecallPromptStyle.values
        .where((style) =>
            style != current &&
            !_shownPromptKeys.contains('$key:${style.name}'))
        .toList();
    return unused.isEmpty
        ? RecallPromptStyle.values.where((style) => style != current).toList()
        : unused;
  }

  RecallPromptStyle _defaultStyle(RecallContextType type) => switch (type) {
        RecallContextType.photo ||
        RecallContextType.place =>
          RecallPromptStyle.recognition,
        RecallContextType.contact => RecallPromptStyle.supportedRecall,
        _ => RecallPromptStyle.openRecall,
      };

  RecallStory? nextLittleMoment(List<RecallStory> stories) {
    for (final story in stories) {
      if (!_dismissedSuggestionIds.contains(story.id)) return story;
    }
    return null;
  }

  void dismissLittleMoment(String storyId) {
    if (storyId.isNotEmpty) _dismissedSuggestionIds.add(storyId);
  }

  String? replyAboutSavedStories(String input, List<RecallStory> stories) {
    final query = input.toLowerCase();
    const recallWords = [
      'remember',
      'memory',
      'memories',
      'story',
      'childhood',
      'family',
      'old photo',
      'song',
      'revisit',
    ];
    if (!recallWords.any(query.contains)) return null;

    final queryWords = query
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((word) => word.length > 3)
        .toSet();
    final ranked = stories
        .map((story) {
          final text = '${story.title} ${story.text}'.toLowerCase();
          final score = queryWords.where(text.contains).length;
          final exactTitle = query.contains(story.title.toLowerCase()) ? 3 : 0;
          return (story: story, score: score + exactTitle);
        })
        .where((item) => item.score > 0)
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    if (ranked.isEmpty) {
      return "I don't have a saved story about that yet. Would you like to share one?";
    }
    final matches = ranked.take(2).map((item) {
      final story = item.story;
      final contributor =
          story.contributor == null ? '' : ' Shared by ${story.contributor}.';
      return '“${story.title}”$contributor ${story.text}';
    }).join('\n\n');
    return 'I found these saved stories:\n\n$matches';
  }

  /// Answers only with details explicitly supplied for the current item.
  /// Returns null when the message is not a recall question about those facts.
  String? replyAboutContextDetails(
    String input,
    GentleRecallContext? context,
  ) {
    if (context == null || context.confirmedDetails.isEmpty) return null;
    final query = input.toLowerCase();
    const recallWords = [
      'remember',
      'memory',
      'memories',
      'who',
      'where',
      'when',
      'what',
      'tell me',
      'about this',
    ];
    if (!recallWords.any(query.contains)) return null;

    final relevantDetails = context.confirmedDetails.entries.where((entry) {
      final key = entry.key.toLowerCase();
      return query.contains(key) ||
          key.split(RegExp(r'\s+')).any(
                (word) => word.length > 3 && query.contains(word),
              );
    }).toList();
    final details = relevantDetails.isEmpty
        ? context.confirmedDetails.entries.toList()
        : relevantDetails;
    final lines = details
        .where((entry) => entry.value.trim().isNotEmpty)
        .map((entry) => '${entry.key}: ${entry.value}')
        .toList();
    if (lines.isEmpty) return null;
    return 'Here are the details saved about ${context.subject}:\n'
        '${lines.join('\n')}';
  }

  String? hintFor(GentleRecallContext context) {
    for (final entry in context.confirmedDetails.entries) {
      if (entry.value.trim().isNotEmpty) {
        return 'I have this saved: ${entry.key}: ${entry.value}.';
      }
    }
    if (context.savedStories.isNotEmpty) {
      final story = context.savedStories.first;
      return 'I have a saved story called “${story.title}.”';
    }
    return null;
  }

  List<String> detailsFor(GentleRecallContext context) {
    final details = <String>[];
    for (final entry in context.confirmedDetails.entries) {
      if (entry.value.trim().isNotEmpty) {
        details.add('${entry.key}: ${entry.value}');
      }
    }
    for (final story in context.savedStories) {
      final source = switch (story.source) {
        RecallStorySource.user => 'My story',
        RecallStorySource.family =>
          'Family contribution${story.contributor == null ? '' : ' by ${story.contributor}'}',
        RecallStorySource.aiSummary => 'AI summary of saved stories',
      };
      details.add('$source — ${story.title}: ${story.text}');
    }
    return details;
  }

  /// Validates a future AI response and replaces any generated hint with a
  /// hint derived only from this context's confirmed details.
  GentleRecallPrompt? validateResponse(
    Map<String, Object?> json,
    GentleRecallContext context,
  ) {
    final type = RecallContextType.values.where(
      (item) => item.name == json['context_type'],
    );
    if (type.isEmpty || type.first != context.type) return null;

    final style = RecallPromptStyle.values.where(
      (item) => item.name == json['prompt_type'],
    );
    if (style.isEmpty) return null;

    final prompt = json['prompt'];
    if (prompt is! String || prompt.trim().isEmpty || prompt.length > 240) {
      return null;
    }
    final lower = prompt.toLowerCase();
    const disallowed = [
      'you forgot',
      'wrong answer',
      'try harder',
      'you should remember',
      'test your memory',
      'you got this wrong',
    ];
    if (disallowed.any(lower.contains)) return null;

    final actions = <RecallAction>[];
    final rawActions = json['actions'];
    if (rawActions is List) {
      for (final raw in rawActions) {
        if (raw is String) {
          for (final action in RecallAction.values) {
            if (action.name == raw && !actions.contains(action)) {
              actions.add(action);
            }
          }
        }
      }
    }
    if (!actions.contains(RecallAction.skip)) actions.add(RecallAction.skip);

    return GentleRecallPrompt(
      contextType: context.type,
      style: style.first,
      prompt: prompt.trim(),
      actions: actions,
      hintAvailable: context.hasConfirmedDetails,
      hint: hintFor(context),
    );
  }
}
