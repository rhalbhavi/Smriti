import 'dart:collection';

enum RecallPromptOutcome { completed, deferred, dismissed }

/// Coordinates recall prompts across screens in the current app session.
///
/// Screens ask this manager before opening a prompt so two features cannot
/// stack modals or repeatedly show the same item. User initiated prompts can
/// bypass the spontaneous cooldown, but still respect the single-modal gate.
class ActiveRecallPromptManager {
  ActiveRecallPromptManager({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static final shared = ActiveRecallPromptManager();

  final DateTime Function() _clock;
  final Map<String, DateTime> _lastPresented = {};
  final Set<String> _excluded = {};
  final Queue<String> _recent = Queue<String>();
  DateTime? _lastAnyPrompt;
  String? _activeContentId;
  bool spontaneousEnabled = true;
  Duration globalCooldown = const Duration(hours: 6);
  Duration contentCooldown = const Duration(days: 14);

  bool get hasOpenPrompt => _activeContentId != null;

  bool canPresent(String contentId, {bool userInitiated = false}) {
    if (contentId.trim().isEmpty || _excluded.contains(contentId)) return false;
    if (_activeContentId != null) return false;
    if (!userInitiated && !spontaneousEnabled) return false;
    final now = _clock();
    final lastAny = _lastAnyPrompt;
    if (!userInitiated &&
        lastAny != null &&
        now.difference(lastAny) < globalCooldown) {
      return false;
    }
    final previous = _lastPresented[contentId];
    return userInitiated ||
        previous == null ||
        now.difference(previous) >= contentCooldown;
  }

  bool begin(String contentId, {bool userInitiated = false}) {
    if (!canPresent(contentId, userInitiated: userInitiated)) return false;
    _activeContentId = contentId;
    _lastAnyPrompt = _clock();
    _lastPresented[contentId] = _clock();
    _recent.remove(contentId);
    _recent.addFirst(contentId);
    while (_recent.length > 30) {
      _lastPresented.remove(_recent.removeLast());
    }
    return true;
  }

  void finish(String contentId, RecallPromptOutcome outcome) {
    if (_activeContentId == contentId) _activeContentId = null;
    // Deferrals and dismissals still count as exposure, preventing immediate
    // reappearance. They never alter identity or saved memory records.
  }

  void exclude(String contentId) {
    if (contentId.isEmpty) return;
    _excluded.add(contentId);
    if (_activeContentId == contentId) _activeContentId = null;
  }

  void include(String contentId) => _excluded.remove(contentId);

  bool isExcluded(String contentId) => _excluded.contains(contentId);
}
