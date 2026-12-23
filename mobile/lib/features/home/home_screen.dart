import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/everyday_records.dart';
import '../../core/models/gentle_recall.dart';
import '../../core/services/missed_call_service.dart';
import '../../core/services/device_location_service.dart';
import '../../core/services/weather_service.dart';
import '../../core/services/gentle_recall_service.dart';
import '../../core/services/reminder_occurrences.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/chat_prompt_section.dart';
import '../../shared/widgets/gentle_recall_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.userName = 'Friend',
    this.onOpenPhotoAlbum,
    this.onOpenReminders,
    this.onSubmitChat,
    this.contacts = const [],
    this.reminders = const [],
    this.medications = const [],
    this.onRemindersChanged,
    this.onMedicationsChanged,
    this.lastPlayedTrack,
    this.isPlaylistPlaying = false,
    this.onTogglePlaylist,
    this.weatherClient,
    this.deviceLocationService,
    this.initialWeather,
    this.promptForLocationOnOpen = false,
    this.onLocationPromptHandled,
    this.missedCallService,
    this.pickDevicePhotos,
    this.recallService,
    this.recallStories = const [],
    this.recallSuggestionsEnabled = true,
    this.onRecallStorySaved,
    this.onOpenChatWithContext,
  });

  final String userName;
  final VoidCallback? onOpenPhotoAlbum;
  final VoidCallback? onOpenReminders;
  final void Function(String text, String mode)? onSubmitChat;
  final List<ContactRecord> contacts;
  final List<ReminderRecord> reminders;
  final List<MedicationRecord> medications;
  final ValueChanged<List<ReminderRecord>>? onRemindersChanged;
  final ValueChanged<List<MedicationRecord>>? onMedicationsChanged;
  final MusicTrackRecord? lastPlayedTrack;
  final bool isPlaylistPlaying;
  final VoidCallback? onTogglePlaylist;
  final WeatherClient? weatherClient;
  final DeviceLocationService? deviceLocationService;
  final WeatherSnapshot? initialWeather;
  final bool promptForLocationOnOpen;
  final VoidCallback? onLocationPromptHandled;
  final MissedCallService? missedCallService;
  final Future<List<Uint8List>> Function()? pickDevicePhotos;
  final GentleRecallService? recallService;
  final List<RecallStory> recallStories;
  final bool recallSuggestionsEnabled;
  final ValueChanged<RecallStory>? onRecallStorySaved;
  final ValueChanged<GentleRecallContext>? onOpenChatWithContext;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _uuid = Uuid();
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _smallMomentsController = PageController();
  bool _hasText = false;
  bool _hasFocus = false;
  String _selectedMode = 'Chat';

  late final WeatherClient _weatherClient;
  WeatherSnapshot? _weather;
  bool _weatherLoading = false;
  String? _weatherError;
  late final DeviceLocationService _deviceLocationService;
  String? _locationStatus;

  late final GentleRecallService _gentleRecallService;
  List<Uint8List> _smallMomentPhotos = const [];
  int _smallMomentIndex = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);
    _weatherClient = widget.weatherClient ?? OpenMeteoWeatherClient();
    _deviceLocationService =
        widget.deviceLocationService ?? const GeolocatorDeviceLocationService();
    _weather = widget.initialWeather;
    _gentleRecallService = widget.recallService ?? GentleRecallService();
    if (widget.initialWeather == null) {
      if (widget.promptForLocationOnOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showLocationPermissionPrompt();
        });
      } else {
        _loadDeviceLocation();
      }
    }
  }

  Future<void> _showLocationPermissionPrompt() async {
    widget.onLocationPromptHandled?.call();
    final allowLocation = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Use your location?'),
        content: const Text(
          'Allow Smriti to use your device location for local weather on Home.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (allowLocation == true) {
      await _loadDeviceLocation();
    } else {
      _locationFailed(_locationSettingsMessage);
    }
  }

  Future<void> _loadDeviceLocation() async {
    setState(() {
      _weatherLoading = true;
      _weatherError = null;
      _locationStatus = 'Requesting device location…';
    });
    try {
      final coordinates = await _deviceLocationService.currentCoordinates();
      final place = await _weatherClient.resolveCoordinates(
          latitude: coordinates.latitude, longitude: coordinates.longitude);
      final label = place?.name ?? 'Your location';
      final snapshot = await _weatherClient.fetchCurrentWeather(
          latitude: coordinates.latitude,
          longitude: coordinates.longitude,
          locationName: label);
      if (!mounted) return;
      setState(() {
        _weatherLoading = false;
        _weather = snapshot;
        _weatherError =
            snapshot == null ? 'Weather is unavailable right now' : null;
        _locationStatus = snapshot == null ? null : 'Using device location';
      });
    } on LocationPermissionDeniedException {
      _locationFailed(_locationSettingsMessage);
    } on LocationPermissionPermanentlyDeniedException {
      _locationFailed(_locationSettingsMessage);
    } on LocationServiceDisabledException {
      _locationFailed(_locationSettingsMessage);
    } catch (_) {
      _locationFailed(_locationSettingsMessage);
    }
  }

  String get _locationSettingsMessage => kIsWeb
      ? 'Allow location access in browser settings.'
      : 'Allow location access in device settings.';

  void _locationFailed(String message) {
    if (!mounted) return;
    setState(() {
      _weatherLoading = false;
      _weatherError = message;
      _locationStatus = null;
    });
  }

  Future<void> _chooseSmallMomentsPhotos() async {
    try {
      final photos = widget.pickDevicePhotos != null
          ? await widget.pickDevicePhotos!()
          : await _readPickedPhotos(await ImagePicker().pickMultiImage(
              maxWidth: 1280,
              maxHeight: 1280,
              imageQuality: 80,
            ));
      if (!mounted || photos.isEmpty) return;
      setState(() {
        _smallMomentPhotos = photos;
        _smallMomentIndex = 0;
      });
      if (_smallMomentsController.hasClients) {
        _smallMomentsController.jumpToPage(0);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open your photo gallery.')),
      );
    }
  }

  Future<List<Uint8List>> _readPickedPhotos(List<XFile> files) =>
      Future.wait(files.map((file) => file.readAsBytes()));

  void _onTextChanged() {
    final next = _controller.text.trim().isNotEmpty;
    if (next != _hasText && mounted) {
      setState(() => _hasText = next);
    }
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus != _hasFocus && mounted) {
      setState(() => _hasFocus = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    _smallMomentsController.dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    _focusNode.unfocus();
    widget.onSubmitChat?.call(text, _selectedMode);
  }

  void _fillStarter() {
    _controller.text = 'Help me find the words ';
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: _controller.text.length),
    );
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final name =
        widget.userName.trim().isEmpty ? 'Friend' : widget.userName.trim();

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (_focusNode.hasFocus) _focusNode.unfocus();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 600;

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Keep the date and weather together, with music alongside them.
                _buildTopDashboard(
                  context: context,
                  now: now,
                  name: name,
                  compact: compact,
                ),
                const SizedBox(height: 22),

                if (widget.recallSuggestionsEnabled &&
                    widget.recallStories.isNotEmpty) ...[
                  Builder(builder: _buildLittleMoment),
                  const SizedBox(height: 14),
                ],

                // Cards follow the requested left-to-right order.
                Text(
                  'Quick Access',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                _buildQuickAccessRow(context),
                const SizedBox(height: 22),

                // Embedded Chat Prompt Section
                Center(
                  child: ChatPromptSection(
                    displayName: name,
                    controller: _controller,
                    focusNode: _focusNode,
                    hasText: _hasText,
                    hasFocus: _hasFocus,
                    selectedMode: _selectedMode,
                    onModeChanged: (mode) =>
                        setState(() => _selectedMode = mode),
                    onFillStarter: _fillStarter,
                    onSubmitted: _submit,
                    showGreeting: false,
                  ),
                ),
                const SizedBox(height: 22),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildLittleMoment(BuildContext context) {
    final moment = _gentleRecallService.nextLittleMoment(widget.recallStories);
    if (moment == null) return const SizedBox.shrink();
    final contextData = GentleRecallContext(
      type: RecallContextType.story,
      subject: 'this saved story',
      contentId: moment.id,
      confirmedDetails: {'Saved story': moment.title},
      savedStories: [moment],
      languageCode: Localizations.localeOf(context).languageCode,
    );
    return GentleRecallCard(
      contextData: contextData,
      service: _gentleRecallService,
      contributor: widget.userName,
      onDismiss: () => _gentleRecallService.dismissLittleMoment(moment.id),
      onStorySaved: (story) {
        widget.onRecallStorySaved?.call(story);
        _gentleRecallService.dismissLittleMoment(moment.id);
      },
      onOpenChat: widget.onOpenChatWithContext,
    );
  }

  Widget _buildTopDashboard({
    required BuildContext context,
    required DateTime now,
    required String name,
    required bool compact,
  }) {
    final dateBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${_greeting(now.hour)}, $name!',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 5),
        Text(
          '${_weekday(now.weekday)}, ${now.day} ${_month(now.month)}',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 4),
        _buildCompactWeather(context, showLocation: !compact),
      ],
    );

    final recentPlaylist = _buildRecentPlaylist(context, compact: compact);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: dateBlock),
            const SizedBox(width: 12),
            Align(alignment: Alignment.topRight, child: recentPlaylist),
          ],
        ),
      ],
    );
  }

  Widget _buildRecentPlaylist(BuildContext context, {required bool compact}) {
    final track = widget.lastPlayedTrack;
    final canPlay = track != null && widget.onTogglePlaylist != null;
    final art = track?.artworkUrl;
    return Semantics(
      label: 'Recently played playlist',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: compact ? 210 : 258),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: SizedBox(
              width: 40,
              height: 40,
              child: art == null || art.isEmpty
                  ? const ColoredBox(
                      color: AppTheme.peach,
                      child: Icon(Icons.music_note_outlined,
                          size: 21, color: AppTheme.ink),
                    )
                  : Image.network(art,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const ColoredBox(
                            color: AppTheme.peach,
                            child: Icon(Icons.music_note_outlined,
                                size: 21, color: AppTheme.ink),
                          )),
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(track?.playlistName ?? 'Recently played',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
                Text(track?.title ?? 'No playlist yet',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14)),
                if (track != null)
                  Text(track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
          IconButton(
            tooltip:
                widget.isPlaylistPlaying ? 'Pause playlist' : 'Play playlist',
            visualDensity: VisualDensity.compact,
            onPressed: canPlay ? widget.onTogglePlaylist : null,
            icon: Icon(widget.isPlaylistPlaying
                ? Icons.pause_circle_outline
                : Icons.play_circle_outline),
          ),
        ]),
      ),
    );
  }

  Widget _buildCompactWeather(
    BuildContext context, {
    required bool showLocation,
  }) {
    final weather = _weather;
    final icon = weather == null
        ? Icons.wb_sunny_outlined
        : _weatherIcon(weather.weatherCode);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _loadDeviceLocation,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: AppTheme.ink),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: _weatherError != null || !showLocation
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_weatherLoading)
                    Text(
                      'Updating weather…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    )
                  else if (weather != null)
                    Text(
                      '${weather.temperatureCelsius}° · ${weather.condition}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    )
                  else
                    Text(
                      _weatherError ??
                          _locationStatus ??
                          'Tap to use device weather',
                      maxLines: _weatherError == null ? 1 : 4,
                      overflow: _weatherError == null
                          ? TextOverflow.ellipsis
                          : TextOverflow.clip,
                      textAlign: _weatherError != null || !showLocation
                          ? TextAlign.right
                          : TextAlign.left,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontSize: _weatherError != null &&
                                    _weatherError!.startsWith(
                                        'Could not access device location')
                                ? 16
                                : null,
                          ),
                    ),
                  if (weather != null)
                    Text(
                      showLocation ? weather.locationName : 'Local weather',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.ink.withValues(alpha: 0.7),
                          ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickAccessRow(BuildContext context) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _buildEventsAndRemindersCard(context)),
            const SizedBox(width: 10),
            Expanded(child: _buildSmallMomentsCard(context)),
          ],
        ),
      );

  Widget _buildEventsAndRemindersCard(BuildContext context) {
    final pending = ReminderOccurrenceService().upcoming(
      reminders: widget.reminders,
      medications: widget.medications,
      days: 30,
    )..sort((a, b) {
        if (a.priority != b.priority) return a.priority ? -1 : 1;
        return a.dueAt.compareTo(b.dueAt);
      });
    final visible = pending.take(3).toList();
    final undated = widget.reminders
        .where((item) => item.active && item.scheduledAt == null && !item.done)
        .take(3 - visible.length)
        .toList();
    final children = <Widget>[
      for (final item in visible) _homeUpcomingRow(context, item),
      for (final reminder in undated) _homeUndatedRow(reminder),
    ];
    return _QuickAccessCard(
        icon: Icons.event_note_outlined,
        tint: AppTheme.goldSoft,
        title: 'Events & Reminders',
        headline: children.isEmpty ? 'Nothing scheduled' : '',
        subtitle: children.isEmpty ? 'No reminders due' : '',
        content: children.isEmpty ? null : Column(children: children),
        onTap: widget.onOpenReminders);
  }

  Widget _homeUpcomingRow(BuildContext context, UpcomingReminderItem item) =>
      SizedBox(
        height: 48,
        child: Row(children: [
          Icon(
              item.isMedication || item.isRefill
                  ? Icons.medication_outlined
                  : Icons.notifications_none,
              size: 19),
          const SizedBox(width: 7),
          Expanded(
              child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
              Text(
                  '${TimeOfDay.fromDateTime(item.dueAt).format(context)} · ${item.isMedication ? 'Medication' : 'Reminder'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11)),
            ],
          )),
          if (!item.isMedication && !item.isRefill)
            IconButton(
              tooltip: 'Complete ${item.title}',
              visualDensity: VisualDensity.compact,
              onPressed: () => _completeHomeReminder(item),
              icon: const Icon(Icons.check_circle_outline, size: 21),
            )
          else if (item.isMedication)
            PopupMenuButton<String>(
              tooltip: 'Record medication status',
              padding: EdgeInsets.zero,
              onSelected: (status) => _recordHomeMedication(item, status),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'taken', child: Text('Confirm taken')),
                PopupMenuItem(value: 'skipped', child: Text('Mark skipped')),
                PopupMenuItem(
                    value: 'snoozed', child: Text('Snooze 10 minutes')),
              ],
            ),
        ]),
      );

  Widget _homeUndatedRow(ReminderRecord reminder) => SizedBox(
        height: 40,
        child: Row(children: [
          const Icon(Icons.notifications_none, size: 19),
          const SizedBox(width: 7),
          Expanded(
              child: Text(reminder.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600))),
          IconButton(
            tooltip: 'Complete ${reminder.text}',
            visualDensity: VisualDensity.compact,
            onPressed: () => _completeHomeUndatedReminder(reminder),
            icon: const Icon(Icons.check_circle_outline, size: 21),
          ),
        ]),
      );

  void _completeHomeReminder(UpcomingReminderItem item) {
    final reminder = widget.reminders
        .where((entry) => entry.id == item.reminderId)
        .firstOrNull;
    if (reminder == null) return;
    final date = item.scheduledAt;
    final key =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final updated = reminder.recurrence == ReminderRecurrence.none
        ? reminder.copyWith(done: true, updatedAt: DateTime.now())
        : reminder.copyWith(
            completedOccurrenceKeys: {...reminder.completedOccurrenceKeys, key},
            updatedAt: DateTime.now());
    widget.onRemindersChanged?.call(widget.reminders
        .map((entry) => entry.id == reminder.id ? updated : entry)
        .toList());
  }

  void _completeHomeUndatedReminder(ReminderRecord reminder) {
    widget.onRemindersChanged?.call(widget.reminders
        .map((entry) => entry.id == reminder.id
            ? entry.copyWith(done: true, updatedAt: DateTime.now())
            : entry)
        .toList());
  }

  void _recordHomeMedication(UpcomingReminderItem item, String status) {
    final medication = widget.medications
        .where((entry) => entry.id == item.medicationId)
        .firstOrNull;
    if (medication == null) return;
    final logStatus = switch (status) {
      'taken' => MedicationLogStatus.taken,
      'skipped' => MedicationLogStatus.skipped,
      _ => MedicationLogStatus.snoozed,
    };
    final now = DateTime.now();
    final updated = medication.copyWith(logs: [
      ...medication.logs,
      MedicationLog(
        id: _uuid.v4(),
        scheduledAt: item.scheduledAt,
        status: logStatus,
        confirmedAt: now,
        snoozedUntil: logStatus == MedicationLogStatus.snoozed
            ? now.add(const Duration(minutes: 10))
            : null,
      )
    ], updatedAt: now);
    widget.onMedicationsChanged?.call(widget.medications
        .map((entry) => entry.id == medication.id ? updated : entry)
        .toList());
  }

  Widget _buildSmallMomentsCard(BuildContext context) {
    return Card(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 230,
        child: Stack(
          children: [
            if (_smallMomentPhotos.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.photo_library_outlined, size: 28),
                      const SizedBox(height: 4),
                      Text('Small Moments',
                          style: Theme.of(context).textTheme.titleMedium),
                    ],
                  ),
                ),
              )
            else ...[
              PageView.builder(
                controller: _smallMomentsController,
                itemCount: _smallMomentPhotos.length,
                onPageChanged: (index) =>
                    setState(() => _smallMomentIndex = index),
                itemBuilder: (context, index) => Semantics(
                  label:
                      'Small Moments photo ${index + 1} of ${_smallMomentPhotos.length}',
                  child: Image.memory(
                    _smallMomentPhotos[index],
                    fit: BoxFit.cover,
                    width: double.infinity,
                    errorBuilder: (_, __, ___) => const Center(
                      child: Icon(Icons.broken_image_outlined, size: 36),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 10,
                left: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: Text('Small Moments',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
              if (_smallMomentPhotos.length > 1)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_smallMomentPhotos.length, (i) {
                      final active = i == _smallMomentIndex;
                      return Container(
                        width: active ? 18 : 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: active
                              ? AppTheme.bottomBarGold
                              : Colors.white.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                ),
              Positioned(
                right: 4,
                top: 4,
                child: IconButton.filledTonal(
                  tooltip: 'Choose more photos',
                  onPressed: _chooseSmallMomentsPhotos,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static IconData _weatherIcon(int code) {
    if (code == 0) return Icons.wb_sunny_outlined;
    if (code <= 3) return Icons.cloud_outlined;
    if (code == 45 || code == 48) return Icons.foggy;
    if (code >= 95) return Icons.thunderstorm_outlined;
    if (code >= 71 && code <= 86) return Icons.ac_unit_outlined;
    return Icons.grain_outlined;
  }

  static String _greeting(int hour) => hour < 12
      ? 'Good Morning'
      : hour < 17
          ? 'Good Afternoon'
          : 'Good Evening';
  static String _weekday(int day) => const [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday',
      ][day - 1];
  static String _month(int month) => const [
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
      ][month - 1];
}

class _QuickAccessCard extends StatelessWidget {
  const _QuickAccessCard({
    required this.icon,
    required this.tint,
    required this.title,
    required this.headline,
    required this.subtitle,
    this.content,
    this.onTap,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String headline;
  final String subtitle;
  final Widget? content;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final phonePortrait = _isPhonePortrait(context);
    return Card(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 230,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(phonePortrait ? 14 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, size: AppTheme.standardIconSize),
                    ),
                    SizedBox(width: phonePortrait ? 8 : 10),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (content != null)
                  Expanded(child: content!)
                else ...[
                  Text(
                    headline,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppTheme.ink.withValues(alpha: 0.78),
                        ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

bool _isPhonePortrait(BuildContext context) {
  final media = MediaQuery.of(context);
  return media.orientation == Orientation.portrait &&
      media.size.shortestSide < 600;
}
