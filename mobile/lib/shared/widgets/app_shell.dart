import 'dart:async';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/audio/offline_tts_player.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/chat_thread.dart';
import '../../core/models/everyday_records.dart';
import '../../core/models/gentle_recall.dart';
import '../../core/models/music_intent.dart';
import '../../core/models/music_library.dart';
import '../../core/models/personal_memory.dart';
import '../../core/services/gentle_recall_service.dart';
import '../../core/services/family_circle_service.dart';
import '../../core/services/account_data_repository.dart';
import '../../core/services/incoming_share_service.dart';
import '../../core/services/music_intent_parser.dart';
import '../../core/services/local_companion_service.dart';
import '../../core/services/local_inference_service.dart';
import '../../core/services/personal_memory_service.dart';
import '../../core/services/prompt_suggestion_service.dart';
import '../../core/services/reminder_intent_parser.dart';
import '../../core/services/reminder_notification_service.dart';
import '../../core/services/reminder_repository.dart';
import '../../core/services/device_gallery_indexer.dart';
import '../../core/data/supabase_runtime.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/seasonal_assets.dart';
import '../../features/auth/account_screen.dart';
import '../../features/auth/sign_in_screen.dart';
import '../../features/calendar/calendar_screen.dart';
import '../../features/contacts/my_contacts_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/family/family_circle_screen.dart';
import '../../features/family/caregiver_dashboard_screen.dart';
import '../../features/music/music_screen.dart';
import '../../features/music/youtube_player_surface.dart';
import '../../features/photos/photos_screen.dart';
import '../../features/reminders/reminders_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/settings/settings_option_screens.dart';
import '../../features/talk/talk_screen.dart';
import 'partial_dob_picker.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.locale,
    required this.onLocaleChanged,
    this.userName = 'Friend',
    this.accountMode = 'regular',
    this.onUserNameChanged,
    this.dob,
    this.onDobChanged,
    this.onAccountSignIn,
    this.accessibilityTextScale = 1,
    this.onAccessibilityTextScaleChanged,
    this.locationEnabled = true,
    this.onLocationEnabledChanged,
    this.onCreateAccount,
    this.guestMode = false,
  });
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  final String userName;
  final String accountMode;
  final ValueChanged<String>? onUserNameChanged;
  final PartialDateOfBirth? dob;
  final ValueChanged<PartialDateOfBirth?>? onDobChanged;
  final VoidCallback? onAccountSignIn;
  final double accessibilityTextScale;
  final ValueChanged<double>? onAccessibilityTextScaleChanged;
  final bool locationEnabled;
  final ValueChanged<bool>? onLocationEnabledChanged;
  final VoidCallback? onCreateAccount;
  final bool guestMode;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  static const _sidebarMinWidth = 264.0;
  static const _sidebarMaxWidth = 420.0;

  int _selected = 0;
  double _sidebarWidth = _sidebarMinWidth;
  bool _sidebarCollapsed = false;
  String _voiceState = 'idle';
  final SpeechToText _speechToText = SpeechToText();
  final TtsPlayer _voiceTts = OfflineTtsPlayer();
  bool _speechInitialized = false;
  String? _topPage = 'Home';
  MusicIntent? _pendingMusicIntent;
  String? _pendingHomeReminderEditId;
  MusicItem? _activeMusicTrack;
  bool _musicPlayerExpanded = false;
  final MusicIntentParser _musicIntentParser = const MusicIntentParser();
  final LocalCompanionService _localCompanion = const LocalCompanionService();
  final PromptSuggestionService _promptSuggestionService =
      const PromptSuggestionService();
  List<String>? _aiSuggestions;
  String? _aiSuggestionsKey;
  bool _loadingAiSuggestions = false;
  final PersonalMemoryService _personalMemoryService =
      const PersonalMemoryService();
  final LocalInferenceService _localInference = LocalInferenceService();
  final IncomingShareService _incomingShareService = IncomingShareService();

  final List<ChatThread> _chatThreads = [];
  int? _activeChatThreadId;
  int _chatResetToken = 0;
  int _nextChatId = 1;

  List<ContactRecord> _contacts = [];
  List<ReminderRecord> _reminders = [];
  List<MedicationRecord> _medications = [];
  final GentleRecallService _gentleRecallService = GentleRecallService();
  final AccountDataRepository _accountDataRepository = AccountDataRepository();
  Future<void> _accountDataQueue = Future<void>.value();
  RealtimeChannel? _accountRealtimeChannel;
  RealtimeChannel? _reminderRealtimeChannel;
  RealtimeChannel? _musicRealtimeChannel;
  RealtimeChannel? _calendarRealtimeChannel;
  RealtimeChannel? _photoRealtimeChannel;
  RealtimeChannel? _familyRealtimeChannel;
  int _musicSyncRevision = 0;
  int _calendarSyncRevision = 0;
  int _photoSyncRevision = 0;
  int _familySyncRevision = 0;
  String? _primaryCaregiverName;
  bool _canAccessCaregiverDashboard = false;
  final ReminderRepository _reminderRepository = ReminderRepository();
  final ReminderIntentParser _reminderIntentParser =
      const ReminderIntentParser();
  final ReminderNotificationService _reminderNotifications =
      ReminderNotificationService();
  static const _uuid = Uuid();
  final List<RecallStory> _recallStories = [];
  final List<PersonalMemory> _personalMemories = [];
  final Set<String> _deletedPersonalMemoryIds = {};
  bool _personalMemoryEnabled = true;
  double _speechRate = 0.5;
  final List<RecallStoryConflict> _storyConflicts = [];
  bool _settingsChild = false;
  GentleRecallContext? _currentRecallContext;
  bool _locationPromptHandled = false;
  bool _galleryAccessPromptHandled = false;
  final DeviceGalleryIndexer _deviceGalleryIndexer = DeviceGalleryIndexer();
  bool _locationEnabled = true;
  int _reminderMutationRevision = 0;
  String? _pendingReminderTitle;
  ReminderRecurrence _pendingReminderRecurrence = ReminderRecurrence.none;
  ReminderCategory _pendingReminderCategory = ReminderCategory.personal;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locationEnabled = widget.locationEnabled;
    _reminderNotifications.setActionHandler(_handleReminderNotificationAction);
    _voiceTts.setHandlers(
      onComplete: () {
        if (mounted) setState(() => _voiceState = 'idle');
      },
      onCancel: () {
        if (mounted) setState(() => _voiceState = 'idle');
      },
      onError: () {
        if (mounted) setState(() => _voiceState = 'idle');
      },
    );
    _localInference.addListener(_onLocalInferenceChanged);
    unawaited(_localInference.initializeBundledModel());
    _incomingShareService.initialize(_handleIncomingShare);
    _loadReminderData();
    _loadAccountData();
    _loadPrimaryCaregiver();
    _subscribeToAccountChanges();
  }

  Future<void> _loadPrimaryCaregiver() async {
    try {
      final connections = await FamilyCircleService()
          .loadCaregiverConnections();
      final caregiver = connections
          .where(
            (item) =>
                item.isRecipient &&
                item.status == 'active' &&
                item.shareProfile,
          )
          .firstOrNull;
      final canCare = connections.any(
        (item) => !item.isRecipient && item.status == 'active',
      );
      if (mounted) {
        setState(() {
          _primaryCaregiverName = caregiver?.displayName;
          _canAccessCaregiverDashboard =
              widget.accountMode == 'caregiver' || canCare;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _primaryCaregiverName = null;
          _canAccessCaregiverDashboard = widget.accountMode == 'caregiver';
        });
      }
    }
  }

  void _onLocalInferenceChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _requestDeviceGalleryAccess() async {
    if (_galleryAccessPromptHandled ||
        !DeviceGalleryIndexer.supportsDeviceLibrary) {
      return;
    }
    _galleryAccessPromptHandled = true;
    try {
      if (await _deviceGalleryIndexer.hasAccess() || !mounted) return;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Let Smara show your device Gallery?'),
          content: const Text(
            'Smara needs access to the photos and videos stored on this device to show them in Gallery and keep that view up to date. Granting access does not upload or change your original files. Sharing an item is a separate action, and you can change this permission in your device settings.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
      await _deviceGalleryIndexer.requestAccess();
      if (await _deviceGalleryIndexer.hasAccess() || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gallery access was not granted. You can allow it in device settings.',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not request Gallery access on this device.'),
          ),
        );
      }
    }
  }

  void _subscribeToAccountChanges() {
    final client = SupabaseRuntime.client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    PostgresChangeFilter ownerFilter() => PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'owner_id',
      value: user.id,
    );
    _accountRealtimeChannel = client
        .channel('smriti-account-${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'user_app_snapshots',
          filter: ownerFilter(),
          callback: (_) => _loadAccountData(),
        )
        .subscribe();
    _reminderRealtimeChannel = client
        .channel('smriti-reminders-${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'reminders',
          filter: ownerFilter(),
          callback: (_) => _loadReminderData(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'medications',
          filter: ownerFilter(),
          callback: (_) => _loadReminderData(),
        )
        .subscribe();
    _musicRealtimeChannel = client
        .channel('smriti-music-${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'music_library_snapshots',
          filter: ownerFilter(),
          callback: (_) {
            if (mounted) setState(() => _musicSyncRevision++);
          },
        )
        .subscribe();
    _calendarRealtimeChannel = client
        .channel('smriti-calendar-${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'calendar_events',
          filter: ownerFilter(),
          callback: (_) {
            if (mounted) setState(() => _calendarSyncRevision++);
          },
        )
        .subscribe();
    _photoRealtimeChannel = client
        .channel('smriti-photos-${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'photo_assets',
          filter: ownerFilter(),
          callback: (_) {
            if (mounted) setState(() => _photoSyncRevision++);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'albums',
          filter: ownerFilter(),
          callback: (_) {
            if (mounted) setState(() => _photoSyncRevision++);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'confirmed_photo_people',
          filter: ownerFilter(),
          callback: (_) {
            if (mounted) setState(() => _photoSyncRevision++);
          },
        )
        .subscribe();
    _familyRealtimeChannel = client
        .channel('smriti-family-${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'family_circle_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: user.id,
          ),
          callback: (_) {
            if (mounted) setState(() => _familySyncRevision++);
          },
        )
        .subscribe();
  }

  Future<void> _loadAccountData() async {
    AccountDataSnapshot snapshot;
    try {
      snapshot = await _accountDataRepository.load();
    } catch (_) {
      snapshot = const AccountDataSnapshot();
    }
    if (!mounted) return;
    setState(() {
      _contacts = snapshot.contacts;
      _recallStories
        ..clear()
        ..addAll(snapshot.stories);
      _personalMemories
        ..clear()
        ..addAll(snapshot.memories);
      _deletedPersonalMemoryIds
        ..clear()
        ..addAll(snapshot.deletedMemoryIds);
      _storyConflicts
        ..clear()
        ..addAll(snapshot.storyConflicts);
      _chatThreads
        ..clear()
        ..addAll(snapshot.threads);
      _nextChatId = _chatThreads.isEmpty
          ? 1
          : _chatThreads
                    .map((thread) => thread.id)
                    .reduce((a, b) => a > b ? a : b) +
                1;
      _personalMemoryEnabled = snapshot.personalMemoryEnabled;
      _speechRate = snapshot.speechRate.clamp(0.25, 0.8).toDouble();
    });
  }

  void _saveAccountData() {
    final snapshot = AccountDataSnapshot(
      contacts: [..._contacts],
      stories: [..._recallStories],
      memories: [..._personalMemories],
      threads: [..._chatThreads],
      storyConflicts: [..._storyConflicts],
      recallSuggestionsEnabled: true,
      personalMemoryEnabled: _personalMemoryEnabled,
      speechRate: _speechRate,
      deletedMemoryIds: {..._deletedPersonalMemoryIds},
    );
    _accountDataQueue = _accountDataQueue
        .then((_) => _accountDataRepository.save(snapshot))
        .catchError((Object _) {});
  }

  void _updateContacts(List<ContactRecord> next) {
    final now = DateTime.now();
    setState(() {
      _contacts = [
        for (final item in next)
          item.copyWith(
            id: item.id.isEmpty ? _uuid.v4() : item.id,
            updatedAt: item.updatedAt ?? now,
          ),
      ];
    });
    _saveAccountData();
  }

  void _updateThreads(List<ChatThread> next) {
    final updated = [...next];
    updated.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    setState(() {
      _chatThreads
        ..clear()
        ..addAll(updated);
    });
    _saveAccountData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final client = SupabaseRuntime.client;
    if (client != null) {
      if (_accountRealtimeChannel != null) {
        unawaited(client.removeChannel(_accountRealtimeChannel!));
      }
      if (_reminderRealtimeChannel != null) {
        unawaited(client.removeChannel(_reminderRealtimeChannel!));
      }
      if (_musicRealtimeChannel != null) {
        unawaited(client.removeChannel(_musicRealtimeChannel!));
      }
      if (_calendarRealtimeChannel != null) {
        unawaited(client.removeChannel(_calendarRealtimeChannel!));
      }
      if (_photoRealtimeChannel != null) {
        unawaited(client.removeChannel(_photoRealtimeChannel!));
      }
      if (_familyRealtimeChannel != null) {
        unawaited(client.removeChannel(_familyRealtimeChannel!));
      }
    }
    _speechToText.cancel();
    _voiceTts.dispose();
    _localInference.removeListener(_onLocalInferenceChanged);
    _localInference.dispose();
    super.dispose();
  }

  Future<void> _toggleVoiceInput() async {
    if (_voiceState == 'speaking') {
      await _voiceTts.stop();
      if (mounted) setState(() => _voiceState = 'idle');
      return;
    }
    if (_speechToText.isListening) {
      await _speechToText.stop();
      if (mounted) setState(() => _voiceState = 'idle');
      return;
    }
    try {
      if (!_speechInitialized) {
        _speechInitialized = await _speechToText.initialize(
          onStatus: (status) {
            if (!mounted) return;
            setState(
              () => _voiceState = status == 'listening' ? 'listening' : 'idle',
            );
          },
          onError: (error) {
            if (!mounted) return;
            setState(() => _voiceState = 'idle');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Speech input is unavailable: ${error.errorMsg}'),
              ),
            );
          },
        );
      }
      if (!_speechInitialized) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Speech recognition is not available on this device.',
              ),
            ),
          );
        }
        return;
      }
      setState(() => _voiceState = 'listening');
      final screenContext =
          _topPage ??
          switch (_selected) {
            0 => 'Home',
            1 => 'Chat',
            _ => 'My Contacts',
          };
      await _speechToText.listen(
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(seconds: 20),
          pauseFor: const Duration(seconds: 3),
        ),
        onResult: (result) {
          if (!result.finalResult || result.recognizedWords.trim().isEmpty) {
            return;
          }
          final phrase = result.recognizedWords.trim();
          if (mounted) setState(() => _voiceState = 'processing');
          _speechToText.stop().whenComplete(() {
            if (mounted) _handleVoicePhrase(phrase, screenContext);
          });
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _voiceState = 'idle');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not start speech recognition.')),
      );
    }
  }

  Future<void> _captureRecallResponse(ValueChanged<String> onResult) async {
    if (_speechToText.isListening) await _speechToText.stop();
    try {
      if (!_speechInitialized) {
        _speechInitialized = await _speechToText.initialize(
          onError: (error) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Speech input is unavailable: ${error.errorMsg}'),
              ),
            );
          },
        );
      }
      if (!_speechInitialized) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Speech recognition is not available on this device.',
            ),
          ),
        );
        return;
      }
      await _speechToText.listen(
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(seconds: 20),
          pauseFor: const Duration(seconds: 3),
        ),
        onResult: (result) {
          if (result.finalResult && result.recognizedWords.trim().isNotEmpty) {
            onResult(result.recognizedWords.trim());
            unawaited(_speechToText.stop());
          }
        },
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Speech recognition is not available on this device.',
            ),
          ),
        );
      }
    }
  }

  void _handleVoicePhrase(String phrase, String screenContext) {
    final navigation = _navigationIntent(phrase);
    if (navigation != null) {
      setState(() {
        if (navigation == 'Chat') {
          _selected = 0;
          _topPage = null;
        } else if (navigation == 'My Contacts') {
          _selected = 1;
          _topPage = null;
        } else {
          _topPage = navigation;
        }
        _voiceState = 'idle';
      });
      return;
    }
    unawaited(_respondToVoice(phrase, screenContext));
  }

  Future<void> _respondToVoice(String phrase, String screenContext) async {
    final musicIntent = _musicIntentParser.parse(phrase);
    if (musicIntent != null) {
      setState(() {
        _pendingMusicIntent = musicIntent;
        _topPage = 'Music';
        _voiceState = 'idle';
      });
      return;
    }
    String reply;
    try {
      reply =
          await _answerWithLocalModel(
            phrase,
            _activeVoiceHistory(),
            screenContext: screenContext,
          ) ??
          'I heard: “$phrase”. The on-device assistant is unavailable right now, but supported questions from saved information still work.';
    } catch (_) {
      reply =
          'I heard: “$phrase”. The on-device assistant could not complete a reply just now.';
    }
    if (!mounted) return;
    _recordVoiceExchange(phrase, reply);
    setState(() => _voiceState = 'idle');
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Speak'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('I heard: $phrase'),
                const SizedBox(height: 12),
                Text(reply),
              ],
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                if (_voiceState == 'speaking') {
                  await _voiceTts.stop();
                  if (mounted) setState(() => _voiceState = 'idle');
                  setDialogState(() {});
                  return;
                }
                setState(() => _voiceState = 'speaking');
                final language = Localizations.maybeLocaleOf(
                  context,
                )?.languageCode;
                if (language != null) await _voiceTts.setLanguage(language);
                await _voiceTts.setSpeechRate(_speechRate);
                await _voiceTts.speak(reply);
                setDialogState(() {});
              },
              icon: Icon(
                _voiceState == 'speaking' ? Icons.stop : Icons.volume_up,
              ),
              label: Text(
                _voiceState == 'speaking' ? 'Stop speaking' : 'Read aloud',
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
    if (mounted && _voiceState == 'speaking') {
      await _voiceTts.stop();
      setState(() => _voiceState = 'idle');
    }
  }

  List<(bool, String)> _activeVoiceHistory() {
    final thread = _chatThreads
        .where((item) => item.id == _activeChatThreadId)
        .firstOrNull;
    if (thread == null) return const [];
    final start = (thread.messages.length - 8).clamp(0, thread.messages.length);
    return thread.messages
        .skip(start)
        .map((message) => (message.isUser, message.text))
        .toList();
  }

  void _recordVoiceExchange(String phrase, String reply) {
    final thread =
        _chatThreads
            .where((item) => item.id == _activeChatThreadId)
            .firstOrNull ??
        ChatThread(id: _nextChatId++, title: phrase);
    if (!_chatThreads.contains(thread)) _chatThreads.insert(0, thread);
    thread.messages.addAll([
      ChatMessage(isUser: true, text: phrase),
      ChatMessage(isUser: false, text: reply),
    ]);
    thread.updatedAt = DateTime.now();
    _activeChatThreadId = thread.id;
    _saveAccountData();
  }

  String? _navigationIntent(String text) {
    final lower = text.toLowerCase();
    if (!RegExp(
      r'\b(open|go to|show|take me to|navigate to)\b',
    ).hasMatch(lower)) {
      return null;
    }
    if (lower.contains('reminder')) return 'Reminders';
    if (lower.contains('gallery') ||
        lower.contains('photo') ||
        lower.contains('picture')) {
      return 'Photos';
    }
    if (lower.contains('music') || lower.contains('song')) return 'Music';
    if (lower.contains('contact')) return 'My Contacts';
    if (lower.contains('calendar') || lower.contains('event')) {
      return 'Calendar';
    }
    if (lower.contains('family')) return 'Family Circle';
    if (lower.contains('setting')) return 'Settings';
    if (lower.contains('chat')) return 'Chat';
    if (lower.contains('home')) return 'Home';
    return null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reminderNotifications
          .rescheduleAll(reminders: _reminders, medications: _medications)
          .catchError((_) => false);
    }
  }

  Future<void> _loadReminderData() async {
    final revision = _reminderMutationRevision;
    final snapshot = await _reminderRepository.load();
    if (!mounted) return;
    if (_reminderMutationRevision != revision) return;
    setState(() {
      _reminders = snapshot.reminders;
      _medications = snapshot.medications;
    });
    try {
      await _reminderNotifications.rescheduleAll(
        reminders: _reminders,
        medications: _medications,
      );
    } catch (_) {
      // Notification support depends on the current platform and permission.
    }
  }

  Future<void> _saveReminderData({bool askPermission = false}) async {
    try {
      await _reminderRepository.save(_reminders, _medications);
    } catch (_) {
      // In-memory app state stays available if local storage is unavailable.
    }
    try {
      await _reminderNotifications.rescheduleAll(
        reminders: _reminders,
        medications: _medications,
        requestPermission: askPermission,
      );
    } catch (_) {
      // Notification support depends on the current platform and permission.
    }
  }

  void _updateReminders(List<ReminderRecord> next) {
    _reminderMutationRevision++;
    final now = DateTime.now();
    setState(() {
      _reminders = next
          .map(
            (item) => item.copyWith(
              id: item.id.isEmpty ? _uuid.v4() : item.id,
              updatedAt: item.updatedAt ?? now,
            ),
          )
          .toList();
    });
    _saveReminderData(
      askPermission: next.any((item) => item.notificationEnabled),
    );
  }

  void _updateMedications(List<MedicationRecord> next) {
    _reminderMutationRevision++;
    setState(() {
      _medications = next
          .map(
            (item) =>
                item.copyWith(updatedAt: item.updatedAt ?? DateTime.now()),
          )
          .toList();
    });
    _saveReminderData();
  }

  void _handleReminderNotificationAction(String payload, String? actionId) {
    final parts = payload.split('|');
    if (parts.length != 3) return;
    final scheduledAt = DateTime.tryParse(parts[2]);
    if (scheduledAt == null) return;
    if (parts[0] == 'reminder' && actionId == 'done') {
      final reminder = _reminders
          .where((item) => item.id == parts[1])
          .firstOrNull;
      if (reminder == null) return;
      final key =
          '${scheduledAt.year.toString().padLeft(4, '0')}-${scheduledAt.month.toString().padLeft(2, '0')}-${scheduledAt.day.toString().padLeft(2, '0')}';
      if (reminder.recurrence == ReminderRecurrence.none) {
        _updateReminders(
          _reminders
              .map(
                (item) => item.id == reminder.id
                    ? item.copyWith(done: true, updatedAt: DateTime.now())
                    : item,
              )
              .toList(),
        );
      } else {
        _updateReminders(
          _reminders
              .map(
                (item) => item.id == reminder.id
                    ? item.copyWith(
                        completedOccurrenceKeys: {
                          ...item.completedOccurrenceKeys,
                          key,
                        },
                        updatedAt: DateTime.now(),
                      )
                    : item,
              )
              .toList(),
        );
      }
    } else if (parts[0] == 'medication' &&
        (actionId == 'taken' || actionId == 'skipped')) {
      final index = _medications.indexWhere((item) => item.id == parts[1]);
      if (index < 0) return;
      final medication = _medications[index];
      final log = MedicationLog(
        id: _uuid.v4(),
        scheduledAt: scheduledAt,
        status: actionId == 'taken'
            ? MedicationLogStatus.taken
            : MedicationLogStatus.skipped,
        confirmedAt: DateTime.now(),
      );
      _updateMedications(
        _medications
            .map(
              (item) => item.id == medication.id
                  ? item.copyWith(
                      logs: [...item.logs, log],
                      updatedAt: DateTime.now(),
                    )
                  : item,
            )
            .toList(),
      );
    }
  }

  void _openChatWithRecallContext(GentleRecallContext context) {
    setState(() {
      _currentRecallContext = context;
      _selected = 0;
      _topPage = null;
    });
  }

  void _handleIncomingShare(String sharedText) {
    final links = RegExp(r'https?://[^\s<>]+', caseSensitive: false)
        .allMatches(sharedText)
        .map((match) => match.group(0)!.replaceAll(RegExp(r'[),.]$'), ''));
    final link = links.firstWhere((candidate) {
      final uri = Uri.tryParse(candidate);
      if (uri == null) return false;
      final host = uri.host.toLowerCase();
      return const {
            'youtube.com',
            'www.youtube.com',
            'm.youtube.com',
            'youtu.be',
          }.contains(host) &&
          (uri.path == '/watch' ||
              uri.pathSegments.isNotEmpty &&
                  {'shorts', 'embed', 'live'}.contains(uri.pathSegments.first));
    }, orElse: () => '');
    if (link.isEmpty) return;
    setState(() {
      _pendingMusicIntent = MusicIntent(
        eventType: 'music_import_link',
        value: link,
        source: 'android_share_sheet',
        createdAt: DateTime.now(),
      );
      _topPage = 'Music';
    });
  }

  void _saveRecallStory(RecallStory story) {
    setState(() => _recallStories.insert(0, story));
    _saveAccountData();
  }

  void _replaceRecallStory(RecallStory story) {
    setState(() {
      final index = _recallStories.indexWhere((item) => item.id == story.id);
      if (index >= 0) _recallStories[index] = story;
    });
    _saveAccountData();
  }

  void _deleteRecallStory(RecallStory story) {
    setState(() => _recallStories.removeWhere((item) => item.id == story.id));
    _saveAccountData();
  }

  void _resolveStoryConflict(
    RecallStoryConflict conflict,
    RecallStory selected,
  ) {
    setState(() {
      final index = _recallStories.indexWhere((item) => item.id == selected.id);
      if (index == -1) {
        _recallStories.add(selected);
      } else {
        _recallStories[index] = selected;
      }
      _storyConflicts.removeWhere((item) => item.storyId == conflict.storyId);
    });
    _saveAccountData();
  }

  Future<void> _submitFromHome(String text, String mode) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final musicIntent = _musicIntentParser.parse(trimmed);
    final recallReply = _gentleRecallService.replyAboutSavedStories(
      trimmed,
      _recallStories,
    );
    final reply = recallReply ?? _answerLocally(trimmed);
    final thread = ChatThread(
      id: _nextChatId++,
      title: trimmed,
      messages: [
        ChatMessage(isUser: true, text: trimmed),
        ChatMessage(isUser: false, text: reply ?? '.....'),
      ],
    );
    setState(() {
      _chatThreads.insert(0, thread);
      _activeChatThreadId = thread.id;
      _selected = 0;
      _pendingMusicIntent = musicIntent;
      _topPage = musicIntent == null ? null : 'Music';
    });
    _saveAccountData();
    if (reply == null) {
      final response = await _answerWithLocalModel(
        trimmed,
        const [],
        screenContext: mode,
      );
      if (!mounted) return;
      final messageIndex = thread.messages.length - 1;
      setState(() {
        if (messageIndex < thread.messages.length) {
          thread.messages[messageIndex] = ChatMessage(
            isUser: false,
            text:
                response ??
                'The on-device assistant is unavailable right now. I can still answer supported questions from your saved Smara information.',
          );
        }
      });
      _saveAccountData();
    }
  }

  String? _answerLocally(String text) => _localCompanion.answer(
    query: text,
    reminders: _reminders,
    medications: _medications,
    contacts: _contacts,
    stories: _recallStories,
  );

  Future<String?> _answerWithLocalModel(
    String text,
    List<(bool, String)> history, {
    String screenContext = 'Chat',
  }) async {
    final safetyReply = LocalInferenceService.crisisResponse(
      text,
      countryCode: widget.locale.countryCode,
    );
    if (safetyReply != null) return safetyReply;
    final memoryIntent = _personalMemoryService.parse(text);
    switch (memoryIntent.kind) {
      case PersonalMemoryIntentKind.review:
        if (!_personalMemoryEnabled) {
          return 'Personal memory is turned off. You can turn it back on in Settings.';
        }
        return _personalMemoryService.formatReview(_personalMemories);
      case PersonalMemoryIntentKind.decline:
        return 'Okay. I will not save that as a personal memory.';
      case PersonalMemoryIntentKind.disable:
        if (!_personalMemoryEnabled) {
          return 'Personal memory is already turned off.';
        }
        if (await _confirmMemorySetting(false)) {
          setState(() => _personalMemoryEnabled = false);
          _saveAccountData();
          return 'Personal memory is now turned off. Your existing saved memories remain available if you turn it back on.';
        }
        return 'I left personal memory turned on.';
      case PersonalMemoryIntentKind.enable:
        if (_personalMemoryEnabled) {
          return 'Personal memory is already turned on.';
        }
        if (await _confirmMemorySetting(true)) {
          setState(() => _personalMemoryEnabled = true);
          _saveAccountData();
          return 'Personal memory is on again. I will still ask before saving new details.';
        }
        return 'I left personal memory turned off.';
      case PersonalMemoryIntentKind.forget:
        final matches = _personalMemoryService.matchesForDeletion(
          memoryIntent.content,
          _personalMemories,
        );
        if (matches.isEmpty) {
          return _personalMemories.isEmpty
              ? 'There are no saved personal memories to remove.'
              : 'I could not find a saved memory matching that. Tell me a specific word or topic from it.';
        }
        final forgetAll = RegExp(
          r'^(?:everything|all my memories|all memories)$',
          caseSensitive: false,
        ).hasMatch(memoryIntent.content.trim());
        if (forgetAll) {
          if (!await _confirmForgetAllMemories(matches.length)) {
            return 'I kept your saved memories.';
          }
          setState(() {
            _deletedPersonalMemoryIds.addAll(
              _personalMemories.map((item) => item.id),
            );
            _personalMemories.clear();
          });
          _saveAccountData();
          return 'I forgot all saved personal memories.';
        }
        if (matches.length > 1) {
          final choices = matches.take(5).map((item) => '• ${item.content}');
          return 'I found several saved details. Which one should I forget?\n${choices.join('\n')}';
        }
        final remove = matches.single;
        if (await _confirmMemoryDeletion(remove)) {
          setState(() {
            _personalMemories.removeWhere((item) => item.id == remove.id);
            _deletedPersonalMemoryIds.add(remove.id);
          });
          _saveAccountData();
          return 'I forgot that saved detail.';
        }
        return 'I kept that saved detail.';
      case PersonalMemoryIntentKind.remember:
        if (!_personalMemoryEnabled) {
          return 'Personal memory is turned off. Turn it on in Settings before saving a detail.';
        }
        return _confirmAndSaveMemory(memoryIntent);
      case PersonalMemoryIntentKind.none:
        break;
    }
    final completingReminder =
        _pendingReminderTitle != null &&
        RegExp(
          r'\b(?:\d{1,2}(?::\d{2})?\s*(?:am|pm)|\d{1,2}:\d{2})\b',
          caseSensitive: false,
        ).hasMatch(text);
    var reminderRequest = text;
    if (completingReminder) {
      reminderRequest = 'Remind me to $_pendingReminderTitle at $text';
    }
    var reminderIntent = _reminderIntentParser.parse(reminderRequest);
    if (completingReminder && reminderIntent.reminder != null) {
      reminderIntent = ReminderIntentResult.create(
        reminderIntent.reminder!.copyWith(
          recurrence: _pendingReminderRecurrence,
          category: _pendingReminderCategory,
        ),
      );
    }
    if (reminderIntent.isReminder) {
      final draft = reminderIntent.reminder;
      if (draft == null) {
        if (reminderIntent.draftTitle != null) {
          _pendingReminderTitle = reminderIntent.draftTitle;
          _pendingReminderRecurrence = reminderIntent.recurrence;
          _pendingReminderCategory = reminderIntent.category;
        }
        return reminderIntent.clarification ??
            'Please tell me the reminder date and time.';
      }
      _pendingReminderTitle = null;
      final confirmed = await _confirmReminder(draft);
      if (!confirmed) return 'I did not save that reminder.';
      _updateReminders([..._reminders, draft]);
      return 'Reminder saved: ${draft.text} for ${_reminderDateLabel(draft.scheduledAt!)}. You can see it in Reminders.';
    }
    final localAnswer = _answerLocally(text);
    if (localAnswer != null) return localAnswer;
    if (!_localInference.isReady) {
      await _localInference.initializeBundledModel();
    }
    if (!_localInference.isReady) {
      final reason =
          _localInference.error ??
          _localInference.deviceReport?.reason ??
          'The bundled model is not supported by this device.';
      return 'The on-device assistant is unavailable: $reason Saved-information answers and reminders remain available.';
    }
    final language =
        AppStrings.languageOptions
            .where(
              (item) => item.locale.languageCode == widget.locale.languageCode,
            )
            .map((item) => item.englishName)
            .firstOrNull ??
        'English';
    final context = _contextForLocalModel(text);
    return _localInference.respond(
      userText: text,
      languageName: language,
      personalContext: context,
      selectedLanguageCode: widget.locale.languageCode,
      countryCode: widget.locale.countryCode,
      screenContext: screenContext,
      history: history,
    );
  }

  Future<String> _confirmAndSaveMemory(PersonalMemoryIntent intent) async {
    final candidate = PersonalMemory(
      topic: intent.topic,
      content: intent.content,
    );
    final existing = _personalMemoryService.duplicateOrContradiction(
      candidate,
      _personalMemories,
    );
    if (existing?.content.toLowerCase() == candidate.content.toLowerCase()) {
      return 'I already have that detail saved.';
    }
    final shouldSave =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(
              existing == null ? 'Remember this?' : 'Update this memory?',
            ),
            content: Text(
              '${candidate.content}\n\nI will save this separately from your chat history.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Do not save'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(existing == null ? 'Remember' : 'Update memory'),
              ),
            ],
          ),
        ) ??
        false;
    if (!shouldSave) return 'I did not save that as a personal memory.';
    setState(() {
      if (existing == null) {
        _personalMemories.add(candidate);
      } else {
        final index = _personalMemories.indexWhere(
          (item) => item.id == existing.id,
        );
        if (index >= 0) {
          _personalMemories[index] = existing.copyWith(
            topic: candidate.topic,
            content: _personalMemoryService.contentAfterCorrection(
              candidate,
              existing,
            ),
          );
        }
      }
      final preference = candidate.content.toLowerCase();
      if (preference.contains('slow') || preference.contains('slower')) {
        _speechRate = 0.4;
      } else if (preference.contains('fast') || preference.contains('faster')) {
        _speechRate = 0.65;
      }
    });
    _saveAccountData();
    return existing == null
        ? 'I will remember that: ${candidate.content}'
        : 'I updated that saved detail.';
  }

  Future<bool> _confirmMemoryDeletion(PersonalMemory memory) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Forget this saved detail?'),
          content: Text(memory.content),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep it'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Forget'),
            ),
          ],
        ),
      ) ??
      false;

  Future<bool> _confirmForgetAllMemories(int count) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Forget all saved memories?'),
          content: Text('This will remove $count saved personal detail(s).'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Forget all'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _deletePersonalMemory(PersonalMemory memory) async {
    if (!await _confirmMemoryDeletion(memory)) return;
    setState(() {
      _personalMemories.removeWhere((item) => item.id == memory.id);
      _deletedPersonalMemoryIds.add(memory.id);
    });
    _saveAccountData();
  }

  Future<void> _setPersonalMemoryEnabled(bool enabled) async {
    if (enabled == _personalMemoryEnabled) return;
    if (!await _confirmMemorySetting(enabled)) return;
    setState(() => _personalMemoryEnabled = enabled);
    _saveAccountData();
  }

  void _setSpeechRate(double value) {
    setState(() => _speechRate = value.clamp(0.25, 0.8).toDouble());
    _saveAccountData();
  }

  Future<bool> _confirmMemorySetting(bool enabled) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            enabled ? 'Turn on personal memory?' : 'Turn off personal memory?',
          ),
          content: Text(
            enabled
                ? 'Smara can use details you approve. It will ask before saving new memories.'
                : 'Smara will stop using saved personal memories. Existing details will remain saved until you ask to forget them.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(enabled ? 'Turn on' : 'Turn off'),
            ),
          ],
        ),
      ) ??
      false;

  Future<bool> _confirmReminder(ReminderRecord reminder) async {
    if (!mounted) return false;
    final due = _reminderDateLabel(reminder.scheduledAt!);
    final recurrence = switch (reminder.recurrence) {
      ReminderRecurrence.none => '',
      ReminderRecurrence.daily => 'Repeats every day. ',
      ReminderRecurrence.weekdays => 'Repeats on weekdays. ',
      ReminderRecurrence.weekly => 'Repeats every week. ',
      _ => '',
    };
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Save this reminder?'),
            content: Text('$recurrence${reminder.text}\n$due'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Save reminder'),
              ),
            ],
          ),
        ) ??
        false;
  }

  String _reminderDateLabel(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} at $hour:$minute ${date.hour < 12 ? 'AM' : 'PM'}';
  }

  String _contextForLocalModel(String query) {
    final words = query
        .toLowerCase()
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((item) => item.length > 2)
        .toSet();
    final candidates = <String>[
      if (widget.userName.trim().isNotEmpty)
        'User profile: preferred name is ${widget.userName.trim()}.',
      'User profile: selected language is ${widget.locale.languageCode}.',
      if (_personalMemoryEnabled)
        for (final memory in _personalMemoryService.retrieve(
          query,
          _personalMemories,
        ))
          'User-approved personal memory (${memory.topic}): ${memory.content}',
      if (_personalMemoryEnabled)
        for (final memory in _personalMemories.where(
          (item) => item.topic == 'communication',
        ))
          'User-approved communication preference: ${memory.content}',
      for (final item in _contacts)
        'Saved contact: ${item.name}; relationship: ${item.relationshipConfirmed ? item.relationship : '(not confirmed)'}; birthday: ${item.birthday?.toIso8601String() ?? '(not saved)'}.',
      for (final item in _recallStories)
        'Saved story (${item.source.name}${item.contributor == null ? '' : ' by ${item.contributor}'}): ${item.title}. ${item.text}',
      for (final item in _reminders.where((item) => item.active))
        'Saved reminder: ${item.text}; time: ${item.scheduledAt?.toIso8601String() ?? '(not set)'}; repeats: ${item.recurrence.name}.',
      for (final item in _medications)
        'User-entered medication schedule: ${item.name}; dosage: ${item.dosage}; instructions: ${item.instructions}.',
    ];
    if (words.isEmpty) return '';
    final ranked =
        candidates
            .map((record) {
              final folded = record.toLowerCase();
              return (
                record: record,
                score: words.where(folded.contains).length,
              );
            })
            .where((entry) => entry.score > 0)
            .toList()
          ..sort((a, b) => b.score.compareTo(a.score));
    return ranked.take(6).map((item) => item.record).join('\n');
  }

  void _handleMusicIntent(String text) {
    final intent = _musicIntentParser.parse(text);
    if (intent == null) return;
    setState(() {
      _pendingMusicIntent = intent;
      _topPage = 'Music';
    });
  }

  List<String> _currentPromptSuggestions(BuildContext context) {
    final now = DateTime.now();
    final lastChat = _chatThreads.isNotEmpty ? _chatThreads.first.title : null;
    final lastMusic = _pendingMusicIntent?.value;
    final suggestionContext = PromptSuggestionContext(
      reminders: _reminders,
      medications: _medications,
      contacts: _contacts,
      stories: _recallStories,
      lastChatTopic: lastChat,
      lastMusicTitle: lastMusic,
    );
    final base = _promptSuggestionService.buildSuggestions(
      now: now,
      context: suggestionContext,
    );
    final phase = PromptSuggestionService.phaseForTime(now);
    final signature =
        '${phase.name}|${lastChat ?? ''}|${_reminders.length}|${_medications.length}|${_contacts.length}|${_recallStories.length}|${lastMusic ?? ''}';
    if (_aiSuggestionsKey == signature && _aiSuggestions != null) {
      return _aiSuggestions!;
    }
    if (_localInference.isReady &&
        !_loadingAiSuggestions &&
        _aiSuggestionsKey != signature) {
      final languageName =
          Localizations.maybeLocaleOf(context)?.languageCode ?? 'en';
      _loadingAiSuggestions = true;
      _aiSuggestionsKey = signature;
      unawaited(() async {
        try {
          final raw = await _localInference.respond(
            userText: _promptSuggestionService.buildAiPrompt(
              now: now,
              context: suggestionContext,
            ),
            languageName: languageName,
            personalContext: suggestionContext.toSummary(),
            screenContext: 'Chat',
          );
          final parsed = _promptSuggestionService.parseAiSuggestions(
            raw,
            fallback: base,
          );
          if (mounted && _aiSuggestionsKey == signature) {
            setState(() => _aiSuggestions = parsed);
          }
        } catch (_) {
          // Keep deterministic personalized suggestions if AI refinement fails.
        } finally {
          _loadingAiSuggestions = false;
        }
      }());
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.locale);
    final displayName = widget.userName.trim().isEmpty
        ? 'Friend'
        : widget.userName.trim();
    final media = MediaQuery.of(context);
    final isLandscape = media.orientation == Orientation.landscape;
    final isWide =
        isLandscape && media.size.width >= 900 && media.size.width - 260 >= 420;
    final pages = [
      TalkScreen(
        userName: displayName,
        threads: _chatThreads,
        activeThreadId: _activeChatThreadId,
        newChatRequest: _chatResetToken,
        onActiveThreadChanged: (id) => setState(() => _activeChatThreadId = id),
        onMusicIntent: _handleMusicIntent,
        onAssistantQuery: _answerWithLocalModel,
        speechRate: _speechRate,
        onThreadsChanged: _updateThreads,
        recallService: _gentleRecallService,
        recallStories: _recallStories,
        recallSuggestionsEnabled: true,
        onRecallStorySaved: _saveRecallStory,
        currentRecallContext: _currentRecallContext,
        onClearRecallContext: () =>
            setState(() => _currentRecallContext = null),
        suggestions: _currentPromptSuggestions(context),
      ),
      MyContactsScreen(
        contacts: _contacts,
        onContactsChanged: _updateContacts,
        recallService: _gentleRecallService,
        recallStories: _recallStories,
        recallSuggestionsEnabled: true,
        onRecallStorySaved: _saveRecallStory,
        onOpenChatWithContext: _openChatWithRecallContext,
        contributor: displayName,
      ),
    ];
    final homePage = HomeScreen(
      userName: displayName,
      promptForLocationOnOpen: !_locationPromptHandled && _locationEnabled,
      locationEnabled: _locationEnabled,
      onLocationPromptHandled: () =>
          setState(() => _locationPromptHandled = true),
      onDashboardOpened: _requestDeviceGalleryAccess,
      onOpenPhotoAlbum: () => _openSecondary('Photos'),
      onOpenReminders: () => _openSecondary('Reminders'),
      onEditReminder: _openHomeReminderEditor,
      onSubmitChat: _submitFromHome,
      contacts: _contacts,
      reminders: _reminders,
      medications: _medications,
      onRemindersChanged: _updateReminders,
      onMedicationsChanged: _updateMedications,
      recallService: _gentleRecallService,
      recallStories: _recallStories,
      recallSuggestionsEnabled: true,
      onRecallStorySaved: _saveRecallStory,
      onOpenChatWithContext: _openChatWithRecallContext,
      suggestions: _currentPromptSuggestions(context),
    );
    final activePage = switch (_topPage) {
      'Home' => homePage,
      'Photos' => PhotosScreen(
        contacts: _contacts,
        onContactsChanged: _updateContacts,
        syncRevision: _photoSyncRevision,
        recallService: _gentleRecallService,
        recallStories: _recallStories,
        storyConflicts: _storyConflicts,
        recallSuggestionsEnabled: true,
        onRecallStorySaved: _saveRecallStory,
        onRecallStoryUpdated: _replaceRecallStory,
        onRecallStoryDeleted: _deleteRecallStory,
        onStoryConflictResolved: _resolveStoryConflict,
        contributor: displayName,
        onOpenChatWithContext: _openChatWithRecallContext,
        onSpeechCapture: _captureRecallResponse,
      ),
      'Settings' => SettingsScreen(
        locale: widget.locale,
        onLocaleChanged: widget.onLocaleChanged,
        onAccountTap: () => _openSettingsChild('Account'),
        showCreateAccount: widget.guestMode,
        onCreateAccountTap: widget.guestMode ? widget.onCreateAccount : null,
        onDeleteAccountTap: () => _openSettingsChild('Delete Account'),
        onCalendarTap: () => _openSettingsChild('Calendar'),
        onFamilyTap: widget.accountMode == 'caregiver'
            ? () => _openSettingsChild('Family Circle')
            : null,
        onCaregiverTap: _canAccessCaregiverDashboard
            ? _openCaregiverDashboard
            : null,
        onAccessibilityTap: () => _openSettingsChild('Accessibility'),
        onVoiceTap: () => _openSettingsChild('Voice'),
        userName: displayName,
        onUserNameChanged: widget.onUserNameChanged,
        dob: widget.dob,
        onDobChanged: widget.onDobChanged,
        personalMemoryEnabled: _personalMemoryEnabled,
        personalMemories: List.unmodifiable(_personalMemories),
        onPersonalMemoryChanged: _setPersonalMemoryEnabled,
        onPersonalMemoryDeleted: (memory) =>
            unawaited(_deletePersonalMemory(memory)),
        locationEnabled: _locationEnabled,
        onLocationEnabledChanged: (enabled) {
          setState(() {
            _locationEnabled = enabled;
            if (enabled) _locationPromptHandled = true;
          });
          widget.onLocationEnabledChanged?.call(enabled);
        },
      ),
      'Account' => AccountScreen(
        onSignInTap: widget.onAccountSignIn,
        onNameChanged: widget.onUserNameChanged,
      ),
      'Delete Account' => AccountScreen(
        onSignInTap: widget.onAccountSignIn,
        onNameChanged: widget.onUserNameChanged,
        startDeletion: true,
      ),
      'Accessibility' => AccessibilitySettingsScreen(
        textScale: widget.accessibilityTextScale,
        onTextScaleChanged: (value) =>
            widget.onAccessibilityTextScaleChanged?.call(value),
      ),
      'Voice' => VoiceSettingsScreen(
        locale: widget.locale,
        speechRate: _speechRate,
        onSpeechRateChanged: _setSpeechRate,
      ),
      'Calendar' => CalendarScreen(syncRevision: _calendarSyncRevision),
      'Family Circle' => FamilyCircleScreen(
        syncRevision: _familySyncRevision,
        onConnectionsChanged: () => unawaited(_loadPrimaryCaregiver()),
      ),
      'Caregiver Dashboard' => const CaregiverDashboardScreen(),
      'Reminders' => RemindersScreen(
        reminders: _reminders,
        onRemindersChanged: _updateReminders,
        medications: _medications,
        onMedicationsChanged: _updateMedications,
        onOpenCalendar: () => _openSettingsChild('Calendar'),
        initialEditReminderId: _pendingHomeReminderEditId,
        onInitialEditHandled: () =>
            setState(() => _pendingHomeReminderEditId = null),
      ),
      'Music' => MusicScreen(
        contacts: _contacts,
        onPlayTrack: (item) => setState(() {
          _activeMusicTrack = item;
          _musicPlayerExpanded = false;
        }),
        syncRevision: _musicSyncRevision,
        initialMusicIntent: _pendingMusicIntent,
        onMusicIntentHandled: (intent) {
          if (_pendingMusicIntent == intent) {
            setState(() => _pendingMusicIntent = null);
          }
        },
      ),
      final title? => _SecondaryScreen(title: title),
      null => pages[_selected],
    };
    if (_topPage == 'Caregiver Dashboard') {
      return Scaffold(
        backgroundColor: AppTheme.screenTint,
        appBar: AppBar(
          backgroundColor: AppTheme.screenTint,
          leading: IconButton(
            tooltip: 'Back to Settings',
            onPressed: _backToSettings,
            icon: const Icon(Icons.arrow_back),
          ),
          title: const Text('Caregiver Dashboard'),
        ),
        body: const SafeArea(child: CaregiverDashboardScreen()),
      );
    }
    return Scaffold(
      backgroundColor: AppTheme.screenTint,
      appBar: AppBar(
        backgroundColor: AppTheme.screenTint,
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        toolbarHeight: 63,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: SizedBox(
            height: 1,
            width: double.infinity,
            child: ColoredBox(color: AppTheme.cardBorder),
          ),
        ),
        title: SizedBox(
          height: 63,
          child: Row(
            children: [
              InkWell(
                onTap: () => _openSecondary('Home'),
                hoverColor: AppTheme.goldHover,
                child: SizedBox(
                  height: 63,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            SeasonalAssets.topbar,
                            width: 42,
                            height: 42,
                          ),
                          if (isWide) ...[
                            const SizedBox(width: 8),
                            Text(
                              'Smara',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Row(
                  children: isWide
                      ? [
                          Expanded(
                            child: _TopAction(
                              icon: Icons.home_outlined,
                              label: 'Dashboard',
                              selected: _topPage == 'Home',
                              onPressed: () => _openSecondary('Home'),
                            ),
                          ),
                          Expanded(
                            child: _TopAction(
                              icon: Icons.people_outline,
                              label: strings.get('contacts'),
                              selected: _topPage == null && _selected == 1,
                              onPressed: () => setState(() {
                                _topPage = null;
                                _selected = 1;
                              }),
                            ),
                          ),
                          Expanded(
                            child: _TopAction(
                              icon: Icons.notifications_none,
                              label: strings.get('reminders'),
                              selected: _topPage == 'Reminders',
                              onPressed: () => _openSecondary('Reminders'),
                            ),
                          ),
                          Expanded(
                            child: _TopAction(
                              icon: Icons.settings_outlined,
                              label: strings.get('settings'),
                              selected:
                                  _topPage == 'Settings' ||
                                  _topPage == 'Account' ||
                                  _topPage == 'Create Account',
                              onPressed: () => _openSecondary('Settings'),
                            ),
                          ),
                        ]
                      : [
                          Expanded(
                            child: _TopAction(
                              icon: Icons.people_outline,
                              label: strings.get('contacts'),
                              selected: _topPage == null && _selected == 1,
                              onPressed: () => setState(() {
                                _topPage = null;
                                _selected = 1;
                              }),
                            ),
                          ),
                          Expanded(
                            child: _TopAction(
                              icon: Icons.notifications_none,
                              label: strings.get('reminders'),
                              selected: _topPage == 'Reminders',
                              onPressed: () => _openSecondary('Reminders'),
                            ),
                          ),
                          Expanded(
                            child: _TopAction(
                              icon: Icons.photo_library_outlined,
                              label: strings.get('photos'),
                              selected: _topPage == 'Photos',
                              onPressed: () => _openSecondary('Photos'),
                            ),
                          ),
                          Expanded(
                            child: _TopAction(
                              icon: Icons.music_note_outlined,
                              label: 'Music',
                              selected: _topPage == 'Music',
                              onPressed: () => _openSecondary('Music'),
                            ),
                          ),
                        ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final showSidebar = isWide;
          final sidebarWidth = _sidebarCollapsed ? 76.0 : _sidebarWidth;
          return Row(
            children: [
              if (showSidebar)
                SizedBox(
                  width: sidebarWidth,
                  child: ColoredBox(
                    color: AppTheme.screenTint,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            if (!_sidebarCollapsed)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    top: 4,
                                    right: 4,
                                    bottom: 4,
                                  ),
                                  child: Material(
                                    color: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      side: const BorderSide(
                                        color: AppTheme.cardBorder,
                                      ),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () => _openSecondary('Chat'),
                                      child: SizedBox(
                                        height: 40,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            left: 18,
                                            right: 10,
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.search,
                                                size: AppTheme.standardIconSize,
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  'Search chats',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(
                                                    context,
                                                  ).textTheme.bodySmall,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (_sidebarCollapsed)
                              Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: IconButton(
                                  tooltip: 'Expand sidebar',
                                  onPressed: () =>
                                      setState(() => _sidebarCollapsed = false),
                                  icon: const Icon(Icons.chevron_right),
                                ),
                              )
                            else ...[
                              IconButton(
                                tooltip: 'Collapse sidebar',
                                onPressed: () =>
                                    setState(() => _sidebarCollapsed = true),
                                icon: const Icon(Icons.chevron_left),
                              ),
                            ],
                          ],
                        ),
                        _SidebarItem(
                          icon: Icons.add_comment_outlined,
                          label: 'New Chat',
                          collapsed: _sidebarCollapsed,
                          onTap: () {
                            setState(() {
                              _selected = 0;
                              _topPage = null;
                              _activeChatThreadId = null;
                              _chatResetToken++;
                            });
                          },
                        ),
                        _SidebarItem(
                          icon: Icons.photo_library_outlined,
                          label: strings.get('photos'),
                          collapsed: _sidebarCollapsed,
                          selected: _topPage == 'Photos',
                          onTap: () => _openSecondary('Photos'),
                        ),
                        _SidebarItem(
                          icon: Icons.music_note_outlined,
                          label: 'Music',
                          collapsed: _sidebarCollapsed,
                          selected: _topPage == 'Music',
                          onTap: () => _openSecondary('Music'),
                        ),
                        if (!_sidebarCollapsed)
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16),
                            child: Divider(
                              height: 1,
                              thickness: 1,
                              color: AppTheme.cardBorder,
                            ),
                          ),
                        if (!_sidebarCollapsed)
                          const Padding(
                            padding: EdgeInsets.fromLTRB(16, 14, 8, 6),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Recent Chats',
                                style: TextStyle(
                                  fontSize: AppTheme.navBarFontSize,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.ink,
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: ListView(
                            children: _chatThreads
                                .take(10)
                                .map(
                                  (thread) => _SidebarItem(
                                    icon: Icons.chat_bubble_outline,
                                    label: thread.title,
                                    collapsed: _sidebarCollapsed,
                                    selected:
                                        _topPage == null &&
                                        _activeChatThreadId == thread.id,
                                    onTap: () => setState(() {
                                      _selected = 0;
                                      _topPage = null;
                                      _activeChatThreadId = thread.id;
                                    }),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (showSidebar && !_sidebarCollapsed)
                MouseRegion(
                  cursor: SystemMouseCursors.resizeColumn,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragUpdate: (details) => setState(
                      () => _sidebarWidth = (_sidebarWidth + details.delta.dx)
                          .clamp(_sidebarMinWidth, _sidebarMaxWidth),
                    ),
                    child: SizedBox(
                      width: 12,
                      height: double.infinity,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 1,
                              height: double.infinity,
                              color: AppTheme.cardBorder,
                            ),
                          ),
                          Icon(
                            Icons.more_vert,
                            size: 16,
                            color: AppTheme.ink.withValues(alpha: 0.55),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          2,
                          _settingsChild ? 72 : 0,
                          2,
                          0,
                        ),
                        child: activePage,
                      ),
                    ),
                    if (_settingsChild)
                      Positioned(
                        top: 10,
                        left: 12,
                        child: FilledButton(
                          onPressed: _backToSettings,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.bottomBarGold,
                            foregroundColor: AppTheme.ink,
                            minimumSize: const Size(56, 56),
                            padding: EdgeInsets.zero,
                          ),
                          child: const Icon(
                            Icons.arrow_back,
                            semanticLabel: 'Back to Settings',
                          ),
                        ),
                      ),
                    if (_activeMusicTrack != null &&
                        _topPage != 'Caregiver Dashboard')
                      Positioned(
                        right: 14,
                        bottom: 10,
                        width: (media.size.width * 0.42).clamp(260.0, 390.0),
                        height: _musicPlayerExpanded ? 254 : 98,
                        child: Material(
                          elevation: 10,
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              SizedBox(
                                height: 46,
                                child: Row(
                                  children: [
                                    const SizedBox(
                                      width: 12,
                                      child: Icon(Icons.music_note, size: 18),
                                    ),
                                    Expanded(
                                      child: Text(
                                        _activeMusicTrack!.artist.isEmpty
                                            ? _activeMusicTrack!.title
                                            : '${_activeMusicTrack!.title} · ${_activeMusicTrack!.artist}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: _musicPlayerExpanded
                                          ? 'Minimise music player'
                                          : 'Expand music player',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setState(
                                        () => _musicPlayerExpanded =
                                            !_musicPlayerExpanded,
                                      ),
                                      icon: Icon(
                                        _musicPlayerExpanded
                                            ? Icons.expand_more
                                            : Icons.open_in_full,
                                        size: 18,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Stop and close music player',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setState(() {
                                        _activeMusicTrack = null;
                                        _musicPlayerExpanded = false;
                                      }),
                                      icon: const Icon(Icons.close, size: 18),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: YouTubePlayerSurface(
                                  key: ValueKey(_activeMusicTrack!.videoId),
                                  videoId: _activeMusicTrack!.videoId,
                                  onPlaybackStarted: () {},
                                  onError: (message) =>
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(content: Text(message)),
                                      ),
                                  onOpenExternal: () =>
                                      _openMusicExternally(_activeMusicTrack!),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: isLandscape
          ? _LandscapeVoiceBar(
              voiceState: _voiceState,
              voiceLabel: _voiceState == 'listening'
                  ? 'Listening…'
                  : strings.get('touch'),
              onVoice: _toggleVoiceInput,
            )
          : _PrimaryBottomBar(
              dashboardSelected: _topPage == 'Home',
              settingsSelected:
                  _topPage == 'Settings' ||
                  _topPage == 'Account' ||
                  _topPage == 'Create Account',
              voiceState: _voiceState,
              onDashboard: () => _openSecondary('Home'),
              onVoice: _toggleVoiceInput,
              onSettings: () => _openSecondary('Settings'),
              voiceLabel: _voiceState == 'listening'
                  ? 'Listening…'
                  : strings.get('touch'),
            ),
    );
  }

  void _openHomeReminderEditor(String reminderId) {
    if (!_reminders.any((reminder) => reminder.id == reminderId)) return;
    setState(() {
      _settingsChild = false;
      _topPage = 'Reminders';
      _pendingHomeReminderEditId = reminderId;
    });
  }

  void _openSecondary(String title) => setState(() {
    _settingsChild = false;
    _topPage = title;
  });

  void _openCaregiverDashboard() => setState(() {
    _activeMusicTrack = null;
    _musicPlayerExpanded = false;
    _settingsChild = true;
    _topPage = 'Caregiver Dashboard';
  });

  Future<void> _openMusicExternally(MusicItem item) async {
    final uri = Uri.parse(item.videoUrl);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('YouTube could not be opened.')),
      );
    }
  }

  void _openSettingsChild(String title) => setState(() {
    _settingsChild = true;
    _topPage = title;
  });

  void _backToSettings() => setState(() {
    _settingsChild = false;
    _topPage = 'Settings';
  });
}

class _LandscapeVoiceBar extends StatelessWidget {
  const _LandscapeVoiceBar({
    required this.voiceState,
    required this.voiceLabel,
    required this.onVoice,
  });

  final String voiceState;
  final String voiceLabel;
  final VoidCallback onVoice;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      color: AppTheme.bottomBarGold,
      child: SizedBox(
        height: 70,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  label: 'Touch to Speak',
                  button: true,
                  child: Transform.translate(
                    offset: const Offset(0, -2),
                    child: SizedBox(
                      width: 50,
                      height: 50,
                      child: OutlinedButton(
                        onPressed: onVoice,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppTheme.goldSoft,
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                          side: const BorderSide(
                            color: AppTheme.ink,
                            width: 1.5,
                          ),
                          foregroundColor: AppTheme.ink,
                        ),
                        child: Icon(
                          voiceState == 'listening'
                              ? Icons.graphic_eq
                              : Icons.mic_none,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  voiceLabel,
                  style: const TextStyle(
                    fontSize: AppTheme.navBarFontSize,
                    color: AppTheme.ink,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _PrimaryBottomBar extends StatelessWidget {
  const _PrimaryBottomBar({
    required this.dashboardSelected,
    required this.settingsSelected,
    required this.voiceState,
    required this.onDashboard,
    required this.onVoice,
    required this.onSettings,
    required this.voiceLabel,
  });
  final bool dashboardSelected;
  final bool settingsSelected;
  final String voiceState;
  final VoidCallback onDashboard;
  final VoidCallback onVoice;
  final VoidCallback onSettings;
  final String voiceLabel;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    left: false,
    right: false,
    child: Container(
      color: AppTheme.bottomBarGold,
      child: SizedBox(
        height: 70,
        child: Row(
          children: [
            Expanded(
              child: _BottomDestination(
                icon: Icons.home_outlined,
                label: 'Dashboard',
                selected: dashboardSelected,
                onPressed: onDashboard,
              ),
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          label: 'Touch to Speak',
                          button: true,
                          child: Transform.translate(
                            offset: const Offset(0, -2),
                            child: SizedBox(
                              width: 50,
                              height: 50,
                              child: OutlinedButton(
                                onPressed: onVoice,
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: AppTheme.goldSoft,
                                  shape: const CircleBorder(),
                                  padding: EdgeInsets.zero,
                                  side: const BorderSide(
                                    color: AppTheme.ink,
                                    width: 1.5,
                                  ),
                                  foregroundColor: AppTheme.ink,
                                ),
                                child: Icon(
                                  voiceState == 'listening'
                                      ? Icons.graphic_eq
                                      : Icons.mic_none,
                                  size: 24,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          voiceLabel,
                          style: const TextStyle(
                            fontSize: AppTheme.navBarFontSize,
                            color: AppTheme.ink,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _BottomDestination(
                icon: Icons.settings_outlined,
                label: 'Settings',
                selected: settingsSelected,
                onPressed: onSettings,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.collapsed,
    required this.onTap,
    this.selected = false,
  });
  final IconData icon;
  final String label;
  final bool collapsed;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: collapsed ? label : '',
    child: ListTile(
      leading: Icon(icon, size: AppTheme.standardIconSize),
      title: collapsed
          ? null
          : Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: AppTheme.navBarFontSize,
                color: AppTheme.ink,
              ),
            ),
      onTap: onTap,
      dense: true,
      minLeadingWidth: collapsed ? 0 : 40,
      selected: selected,
      selectedColor: AppTheme.ink,
      selectedTileColor: AppTheme.bottomBarGold,
      hoverColor: selected ? Colors.transparent : AppTheme.goldHover,
    ),
  );
}

class _BottomDestination extends StatelessWidget {
  const _BottomDestination({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final showLabel = MediaQuery.sizeOf(context).width < 420;
    return Semantics(
    button: true,
    selected: selected,
    label: label,
    child: Material(
      color: selected ? AppTheme.goldSoft : Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        hoverColor: AppTheme.bottomBarGold,
        child: SizedBox.expand(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: AppTheme.standardIconSize),
                if (showLabel) ...[
                  const SizedBox(height: 1),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
  }
}

class _TopAction extends StatelessWidget {
  const _TopAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 136;
      final screenSize = MediaQuery.sizeOf(context);
      final hideLabel =
          screenSize.width < 600 || screenSize.height >= screenSize.width;
      return Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Material(
          color: selected ? AppTheme.bottomBarGold : Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            focusColor: Colors.transparent,
            hoverColor: selected ? Colors.transparent : AppTheme.goldHover,
            highlightColor: selected
                ? Colors.transparent
                : AppTheme.bottomBarGold.withValues(alpha: 0.35),
            splashColor: selected
                ? Colors.transparent
                : AppTheme.bottomBarGold.withValues(alpha: 0.30),
            overlayColor: WidgetStateProperty.resolveWith((states) {
              if (selected) return Colors.transparent;
              if (states.contains(WidgetState.hovered)) {
                return AppTheme.goldHover;
              }
              if (states.contains(WidgetState.pressed)) {
                return AppTheme.bottomBarGold.withValues(alpha: 0.35);
              }
              return Colors.transparent;
            }),
            child: SizedBox.expand(
              child: Center(
                child: hideLabel
                    ? Icon(icon, size: AppTheme.standardIconSize)
                    : compact
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: AppTheme.standardIconSize),
                          const SizedBox(height: 1),
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: AppTheme.standardIconSize),
                          const SizedBox(width: 9),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: AppTheme.navBarFontSize,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: AppTheme.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _SecondaryScreen extends StatelessWidget {
  const _SecondaryScreen({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        '$title\n\nThis section is ready for its feature phase.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge,
      ),
    ),
  );
}
