class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.startsAt,
    this.endsAt,
    this.note = '',
    this.updatedAt,
  });

  final String id;
  final String title;
  final DateTime startsAt;
  final DateTime? endsAt;
  final String note;
  final DateTime? updatedAt;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'starts_at': startsAt.toIso8601String(),
        'ends_at': endsAt?.toIso8601String(),
        'note': note,
        'updated_at': updatedAt?.toIso8601String(),
      };

  factory CalendarEvent.fromJson(Map<String, Object?> json) => CalendarEvent(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        startsAt: DateTime.tryParse(json['starts_at'] as String? ?? '') ??
            DateTime.now(),
        endsAt: DateTime.tryParse(json['ends_at'] as String? ?? ''),
        note: json['note'] as String? ?? '',
        updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
      );
}

class CalendarEventConflict {
  const CalendarEventConflict({
    required this.id,
    required this.localVersion,
    required this.remoteVersion,
  });
  final String id;
  final CalendarEvent localVersion;
  final CalendarEvent remoteVersion;

  Map<String, Object?> toJson() => {
        'id': id,
        'local': localVersion.toJson(),
        'remote': remoteVersion.toJson(),
      };

  factory CalendarEventConflict.fromJson(Map<String, Object?> json) =>
      CalendarEventConflict(
        id: json['id'] as String? ?? '',
        localVersion: CalendarEvent.fromJson(
            Map<String, Object?>.from(json['local'] as Map)),
        remoteVersion: CalendarEvent.fromJson(
            Map<String, Object?>.from(json['remote'] as Map)),
      );
}
