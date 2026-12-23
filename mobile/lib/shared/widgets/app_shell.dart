import 'dart:async';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/localization/app_strings.dart';
import '../../core/models/chat_thread.dart';
import '../../core/models/everyday_records.dart';
import '../../core/models/gentle_recall.dart';
import '../../core/models/music_intent.dart';
import '../../core/services/gentle_recall_service.dart';
import '../../core/services/account_data_repository.dart';
import '../../core/services/incoming_share_service.dart';
import '../../core/services/music_intent_parser.dart';
import '../../core/services/reminder_notification_service.dart';
import '../../core/services/reminder_repository.dart';
import '../../core/data/supabase_runtime.dart';
import '../../core/theme/app_theme.dart';
import '../../features/auth/account_screen.dart';
import '../../features/calendar/calendar_screen.dart';
import '../../features/contacts/my_contacts_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/family/family_circle_screen.dart';
import '../../features/music/music_screen.dart';
import '../../features/photos/photos_screen.dart';
import '../../features/reminders/reminders_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/talk/talk_screen.dart';
import 'partial_dob_picker.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.locale,
    required this.onLocaleChanged,
    this.userName = 'Friend',
    this.onUserNameChanged,
    this.dob,
    this.onDobChanged,
    this.onAccountSignIn,
  });
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  final String userName;
  final ValueChanged<String>? onUserNameChanged;
  final PartialDateOfBirth? dob;
  final ValueChanged<PartialDateOfBirth?>? onDobChanged;
  final VoidCallback? onAccountSignIn;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _selected = 0;
  String _voiceState = 'idle';
  final SpeechToText _speechToText = SpeechToText();
  bool _speechInitialized = false;
  String? _topPage = 'Home';
  MusicIntent? _pendingMusicIntent;
  final MusicIntentParser _musicIntentParser = const MusicIntentParser();
  final IncomingShareService _incomingShareService = IncomingShareService();

  final List<ChatThread> _chatThreads = [];
  int? _activeChatThreadId;
  int _nextChatId = 1;

  List<ContactRecord> _contacts = [];
  List<ReminderRecord> _reminders = [];
  List<MedicationRecord> _medications = [];
  final GentleRecallService _gentleRecallService = GentleRecallService();
  final AccountDataRepository _accountDataRepository = AccountDataRepository();
  bool _accountDataLoading = true;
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
  final ReminderRepository _reminderRepository = ReminderRepository();
  final ReminderNotificationService _reminderNotifications =
      ReminderNotificationService();
  static const _uuid = Uuid();
  final List<RecallStory> _recallStories = [];
  final List<RecallStoryConflict> _storyConflicts = [];
  bool _recallSuggestionsEnabled = true;
  GentleRecallContext? _currentRecallContext;
  bool _locationPromptHandled = false;
  int _reminderMutationRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reminderNotifications.setActionHandler(_handleReminderNotificationAction);
    _incomingShareService.initialize(_handleIncomingShare);
    _loadReminderData();
    _loadAccountData();
    _subscribeToAccountChanges();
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
    final snapshot = await _accountDataRepository.load();
    if (!mounted) return;
    setState(() {
      _contacts = snapshot.contacts;
      _recallStories
        ..clear()
        ..addAll(snapshot.stories);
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
      _recallSuggestionsEnabled = snapshot.recallSuggestionsEnabled;
      _accountDataLoading = false;
    });
  }

  void _saveAccountData() {
    final snapshot = AccountDataSnapshot(
      contacts: [..._contacts],
      stories: [..._recallStories],
      threads: [..._chatThreads],
      storyConflicts: [..._storyConflicts],
      recallSuggestionsEnabled: _recallSuggestionsEnabled,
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
    super.dispose();
  }

  Future<void> _toggleVoiceInput() async {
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
            setState(() =>
                _voiceState = status == 'listening' ? 'listening' : 'idle');
          },
          onError: (error) {
            if (!mounted) return;
            setState(() => _voiceState = 'idle');
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content:
                    Text('Speech input is unavailable: ${error.errorMsg}')));
          },
        );
      }
      if (!_speechInitialized) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content:
                  Text('Speech recognition is not available on this device.')));
        }
        return;
      }
      setState(() => _voiceState = 'listening');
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
            if (mounted) _submitFromHome(phrase, 'Chat');
          });
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _voiceState = 'idle');
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start speech recognition.')));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reminderNotifications
          .rescheduleAll(
            reminders: _reminders,
            medications: _medications,
          )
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
          .map((item) => item.copyWith(
                id: item.id.isEmpty ? _uuid.v4() : item.id,
                updatedAt: item.updatedAt ?? now,
              ))
          .toList();
    });
    _saveReminderData(
        askPermission: next.any((item) => item.notificationEnabled));
  }

  void _updateMedications(List<MedicationRecord> next) {
    _reminderMutationRevision++;
    setState(() {
      _medications = next
          .map((item) => item.copyWith(
                updatedAt: item.updatedAt ?? DateTime.now(),
              ))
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
      final reminder =
          _reminders.where((item) => item.id == parts[1]).firstOrNull;
      if (reminder == null) return;
      final key =
          '${scheduledAt.year.toString().padLeft(4, '0')}-${scheduledAt.month.toString().padLeft(2, '0')}-${scheduledAt.day.toString().padLeft(2, '0')}';
      if (reminder.recurrence == ReminderRecurrence.none) {
        _updateReminders(_reminders
            .map((item) => item.id == reminder.id
                ? item.copyWith(done: true, updatedAt: DateTime.now())
                : item)
            .toList());
      } else {
        _updateReminders(_reminders
            .map((item) => item.id == reminder.id
                ? item.copyWith(completedOccurrenceKeys: {
                    ...item.completedOccurrenceKeys,
                    key
                  }, updatedAt: DateTime.now())
                : item)
            .toList());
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
      _updateMedications(_medications
          .map((item) => item.id == medication.id
              ? item.copyWith(
                  logs: [...item.logs, log], updatedAt: DateTime.now())
              : item)
          .toList());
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
    final link = links.firstWhere(
      (candidate) {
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
                    {'shorts', 'embed', 'live'}
                        .contains(uri.pathSegments.first));
      },
      orElse: () => '',
    );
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
      RecallStoryConflict conflict, RecallStory selected) {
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

  void _submitFromHome(String text, String mode) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final musicIntent = _musicIntentParser.parse(trimmed);
    final recallReply =
        _gentleRecallService.replyAboutSavedStories(trimmed, _recallStories);
    final thread = ChatThread(
      id: _nextChatId++,
      title: trimmed,
      messages: [
        ChatMessage(isUser: true, text: trimmed),
        ChatMessage(
          isUser: false,
          text: recallReply ??
              'Conversation responses will be connected in the AI companion phase.',
        ),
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
  }

  void _handleMusicIntent(String text) {
    final intent = _musicIntentParser.parse(text);
    if (intent == null) return;
    setState(() {
      _pendingMusicIntent = intent;
      _topPage = 'Music';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_accountDataLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final strings = AppStrings(widget.locale);
    final displayName =
        widget.userName.trim().isEmpty ? 'Friend' : widget.userName.trim();
    final bottomActive = _topPage == null;
    final labels = [
      strings.get('home'),
      strings.get('chat'),
      strings.get('contacts'),
    ];
    final pages = [
      TalkScreen(
        userName: displayName,
        threads: _chatThreads,
        activeThreadId: _activeChatThreadId,
        onActiveThreadChanged: (id) => setState(() => _activeChatThreadId = id),
        onMusicIntent: _handleMusicIntent,
        onThreadsChanged: _updateThreads,
        recallService: _gentleRecallService,
        recallStories: _recallStories,
        recallSuggestionsEnabled: _recallSuggestionsEnabled,
        onRecallStorySaved: _saveRecallStory,
        currentRecallContext: _currentRecallContext,
        onClearRecallContext: () =>
            setState(() => _currentRecallContext = null),
      ),
      MyContactsScreen(
        contacts: _contacts,
        onContactsChanged: _updateContacts,
        recallService: _gentleRecallService,
        recallStories: _recallStories,
        recallSuggestionsEnabled: _recallSuggestionsEnabled,
        onRecallStorySaved: _saveRecallStory,
        onOpenChatWithContext: _openChatWithRecallContext,
        contributor: displayName,
      ),
    ];
    final homePage = HomeScreen(
      userName: displayName,
      promptForLocationOnOpen: !_locationPromptHandled,
      onLocationPromptHandled: () => setState(
        () => _locationPromptHandled = true,
      ),
      onOpenPhotoAlbum: () => _openSecondary('Photos'),
      onOpenReminders: () => _openSecondary('Reminders'),
      onSubmitChat: _submitFromHome,
      contacts: _contacts,
      reminders: _reminders,
      medications: _medications,
      onRemindersChanged: _updateReminders,
      onMedicationsChanged: _updateMedications,
      recallService: _gentleRecallService,
      recallStories: _recallStories,
      recallSuggestionsEnabled: _recallSuggestionsEnabled,
      onRecallStorySaved: _saveRecallStory,
      onOpenChatWithContext: _openChatWithRecallContext,
    );
    final activePage = switch (_topPage) {
      'Home' => homePage,
      'Photos' => PhotosScreen(
          syncRevision: _photoSyncRevision,
          recallService: _gentleRecallService,
          recallStories: _recallStories,
          storyConflicts: _storyConflicts,
          recallSuggestionsEnabled: _recallSuggestionsEnabled,
          onRecallStorySaved: _saveRecallStory,
          onRecallStoryUpdated: _replaceRecallStory,
          onRecallStoryDeleted: _deleteRecallStory,
          onStoryConflictResolved: _resolveStoryConflict,
          contributor: displayName,
          onOpenChatWithContext: _openChatWithRecallContext,
        ),
      'Settings' => SettingsScreen(
          locale: widget.locale,
          onLocaleChanged: widget.onLocaleChanged,
          onAccountTap: () => _openSecondary('Account'),
          onCalendarTap: () => _openSecondary('Calendar'),
          onFamilyTap: () => _openSecondary('Family Circle'),
          userName: displayName,
          onUserNameChanged: widget.onUserNameChanged,
          dob: widget.dob,
          onDobChanged: widget.onDobChanged,
          recallSuggestionsEnabled: _recallSuggestionsEnabled,
          onRecallSuggestionsChanged: (enabled) {
            setState(() => _recallSuggestionsEnabled = enabled);
            _saveAccountData();
          },
        ),
      'Account' => AccountScreen(
          onSignInTap: widget.onAccountSignIn,
          onNameChanged: widget.onUserNameChanged,
        ),
      'Calendar' => CalendarScreen(syncRevision: _calendarSyncRevision),
      'Family Circle' => FamilyCircleScreen(syncRevision: _familySyncRevision),
      'Reminders' => RemindersScreen(
          reminders: _reminders,
          onRemindersChanged: _updateReminders,
          medications: _medications,
          onMedicationsChanged: _updateMedications,
        ),
      'Music' => MusicScreen(
          contacts: _contacts,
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
    return Scaffold(
      backgroundColor: AppTheme.screenTint,
      appBar: AppBar(
        backgroundColor: AppTheme.screenTint,
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        toolbarHeight: 76,
        title: SizedBox(
          width: double.infinity,
          height: 76,
          child: Row(children: [
            Expanded(
              child: _TopAction(
                  icon: Icons.home_outlined,
                  label: strings.get('home'),
                  selected: _topPage == 'Home',
                  onPressed: () => _openSecondary('Home')),
            ),
            Expanded(
              child: _TopAction(
                  icon: Icons.notifications_none,
                  label: strings.get('reminders'),
                  selected: _topPage == 'Reminders',
                  onPressed: () => _openSecondary('Reminders')),
            ),
            Expanded(
              child: _TopAction(
                  icon: Icons.photo_library_outlined,
                  label: strings.get('photos'),
                  selected: _topPage == 'Photos',
                  onPressed: () => _openSecondary('Photos')),
            ),
            Expanded(
              child: _TopAction(
                  icon: Icons.music_note_outlined,
                  label: 'Music',
                  selected: _topPage == 'Music',
                  onPressed: () => _openSecondary('Music')),
            ),
            Expanded(
              child: _TopAction(
                  icon: Icons.settings_outlined,
                  label: strings.get('settings'),
                  selected: _topPage == 'Settings' || _topPage == 'Account',
                  onPressed: () => _openSecondary('Settings')),
            ),
          ]),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppTheme.contentMaxWidth),
          child: ColoredBox(
            color: Colors.white,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(2, 0, 2, 0),
                    child: activePage,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _PrimaryBottomBar(
        chatSelected: bottomActive && _selected == 0,
        contactsSelected: bottomActive && _selected == 1,
        voiceState: _voiceState,
        onChat: () => setState(() {
          _selected = 0;
          _topPage = null;
        }),
        onVoice: _toggleVoiceInput,
        onContacts: () => setState(() {
          _selected = 1;
          _topPage = null;
        }),
        chatLabel: labels[1],
        contactsLabel: labels[2],
        voiceLabel:
            _voiceState == 'listening' ? 'Listening…' : strings.get('touch'),
      ),
    );
  }

  void _openSecondary(String title) => setState(() => _topPage = title);
}

class _PrimaryBottomBar extends StatelessWidget {
  const _PrimaryBottomBar(
      {required this.chatSelected,
      required this.contactsSelected,
      required this.voiceState,
      required this.onChat,
      required this.onVoice,
      required this.onContacts,
      required this.chatLabel,
      required this.contactsLabel,
      required this.voiceLabel});
  final bool chatSelected;
  final bool contactsSelected;
  final String voiceState;
  final VoidCallback onChat;
  final VoidCallback onVoice;
  final VoidCallback onContacts;
  final String chatLabel;
  final String contactsLabel;
  final String voiceLabel;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        left: false,
        right: false,
        child: Container(
          color: AppTheme.bottomBarGold,
          child: SizedBox(
            height: 76,
            child: Row(children: [
              Expanded(
                  child: _BottomDestination(
                      icon: Icons.chat_bubble_outline,
                      label: chatLabel,
                      selected: chatSelected,
                      onPressed: onChat)),
              Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                    width: 54,
                    height: 54,
                    child: OutlinedButton(
                        onPressed: onVoice,
                        style: OutlinedButton.styleFrom(
                            shape: const CircleBorder(),
                            padding: EdgeInsets.zero,
                            side: const BorderSide(
                                color: AppTheme.ink, width: 1.5),
                            foregroundColor: AppTheme.ink),
                        child: Icon(
                            voiceState == 'listening'
                                ? Icons.graphic_eq
                                : Icons.mic_none,
                            size: 27))),
                const SizedBox(height: 2),
                Text(voiceLabel,
                    style: const TextStyle(fontSize: 14, color: AppTheme.ink),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ])),
              Expanded(
                  child: _BottomDestination(
                      icon: Icons.people_outline,
                      label: contactsLabel,
                      selected: contactsSelected,
                      onPressed: onContacts)),
            ]),
          ),
        ),
      );
}

class _BottomDestination extends StatelessWidget {
  const _BottomDestination(
      {required this.icon,
      required this.label,
      required this.selected,
      required this.onPressed});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Material(
          color: selected ? AppTheme.goldSoft : Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            hoverColor: AppTheme.goldHover,
            child: SizedBox.expand(
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 25),
                  const SizedBox(height: 2),
                  Text(label,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis)
                ]),
              ),
            ),
          ),
        ),
      );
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
          return Semantics(
            button: true,
            selected: selected,
            label: label,
            child: Material(
              color: selected ? AppTheme.bottomBarGold : Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                hoverColor: AppTheme.goldHover,
                child: SizedBox.expand(
                  child: Center(
                    child: compact
                        ? Tooltip(
                            message: label,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(icon, size: AppTheme.standardIconSize),
                              ],
                            ),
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
