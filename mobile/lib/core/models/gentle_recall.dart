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
    this.updatedAt,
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
  final DateTime? updatedAt;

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
        updatedAt: DateTime.now(),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        'context_type': contextType.name,
        'content_id': contentId,
        'source': source.name,
        'contributor': contributor,
        'created_at': createdAt.toIso8601String(),
        'updated_at': (updatedAt ?? createdAt).toIso8601String(),
        'is_favorite': isFavorite,
      };

  factory RecallStory.fromJson(Map<String, Object?> json) => RecallStory(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        text: json['text'] as String? ?? '',
        contextType: RecallContextType.values.firstWhere(
          (item) => item.name == json['context_type'],
          orElse: () => RecallContextType.generalChat,
        ),
        contentId: json['content_id'] as String?,
        source: RecallStorySource.values.firstWhere(
          (item) => item.name == json['source'],
          orElse: () => RecallStorySource.user,
        ),
        contributor: json['contributor'] as String?,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.now(),
        updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
        isFavorite: json['is_favorite'] as bool? ?? false,
      );
}

@immutable
class RecallStoryConflict {
  const RecallStoryConflict(
      {required this.storyId,
      required this.localVersion,
      required this.remoteVersion});
  final String storyId;
  final RecallStory localVersion;
  final RecallStory remoteVersion;

  Map<String, Object?> toJson() => {
        'story_id': storyId,
        'local_version': localVersion.toJson(),
        'remote_version': remoteVersion.toJson(),
      };

  factory RecallStoryConflict.fromJson(Map<String, Object?> json) =>
      RecallStoryConflict(
        storyId: json['story_id'] as String? ?? '',
        localVersion: RecallStory.fromJson(
            Map<String, Object?>.from(json['local_version'] as Map)),
        remoteVersion: RecallStory.fromJson(
            Map<String, Object?>.from(json['remote_version'] as Map)),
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
