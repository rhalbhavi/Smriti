import 'package:flutter/foundation.dart';

enum RecallContextType {
  photo,
  video,
  music,
  contact,
  story,
  place,
  calendar,
  generalChat,
}

enum RecallPromptStyle { recognition, supportedRecall, openRecall }

enum RecallStorySource { user, family, aiSummary }

enum RecallAction {
  tellStory,
  giveHint,
  showDetails,
  exploreRelated,
  justEnjoy,
  skip,
}

@immutable
class RecallStory {
  const RecallStory({
    required this.id,
    required this.title,
    required this.text,
    required this.contextType,
    required this.createdAt,
    this.contentId,
    this.source = RecallStorySource.user,
    this.contributor,
    this.isFavorite = false,
  });

  final String id;
  final String title;
  final String text;
  final RecallContextType contextType;
  final String? contentId;
  final RecallStorySource source;
  final String? contributor;
  final DateTime createdAt;
  final bool isFavorite;

  RecallStory copyWith({String? title, String? text, bool? isFavorite}) =>
      RecallStory(
        id: id,
        title: title ?? this.title,
        text: text ?? this.text,
        contextType: contextType,
        contentId: contentId,
        source: source,
        contributor: contributor,
        createdAt: createdAt,
        isFavorite: isFavorite ?? this.isFavorite,
      );
}

@immutable
class GentleRecallContext {
  const GentleRecallContext({
    required this.type,
    required this.subject,
    this.contentId,
    this.confirmedDetails = const {},
    this.savedStories = const [],
    this.languageCode = 'en',
  });

  final RecallContextType type;
  final String subject;
  final String? contentId;
  final Map<String, String> confirmedDetails;
  final List<RecallStory> savedStories;
  final String languageCode;

  bool get hasConfirmedDetails =>
      confirmedDetails.values.any((value) => value.trim().isNotEmpty) ||
      savedStories.isNotEmpty;
}

@immutable
class GentleRecallPrompt {
  const GentleRecallPrompt({
    required this.contextType,
    required this.style,
    required this.prompt,
    required this.actions,
    required this.hintAvailable,
    this.hint,
  });

  final RecallContextType contextType;
  final RecallPromptStyle style;
  final String prompt;
  final List<RecallAction> actions;
  final bool hintAvailable;
  final String? hint;
}
