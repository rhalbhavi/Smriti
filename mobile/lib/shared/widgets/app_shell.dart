import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../features/auth/account_screen.dart';
import '../../features/calendar/calendar_screen.dart';
import '../../features/contacts/my_contacts_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/photos/photos_screen.dart';
import '../../features/reminders/reminders_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/talk/talk_screen.dart';
import 'global_voice_control.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.locale,
    required this.onLocaleChanged,
    this.userName = 'Friend',
    this.onUserNameChanged,
  });
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  final String userName;
  final ValueChanged<String>? onUserNameChanged;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selected = 0;
  String _voiceState = 'idle';
  String? _topPage;
  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.locale);
    final displayName =
        widget.userName.trim().isEmpty ? 'Friend' : widget.userName.trim();
    final labels = [
      strings.get('home'),
      strings.get('chat'),
      strings.get('contacts'),
    ];
    final pages = [
      HomeScreen(
        userName: displayName,
        onOpenChat: () => setState(() {
          _selected = 1;
          _topPage = null;
        }),
        onOpenPhotoAlbum: () => _openSecondary('Photos'),
      ),
      TalkScreen(userName: displayName),
      const MyContactsScreen(),
    ];
    final activePage = switch (_topPage) {
      'Photos' => const PhotosScreen(),
      'Settings' => SettingsScreen(
          locale: widget.locale,
          onLocaleChanged: widget.onLocaleChanged,
          onAccountTap: () => _openSecondary('Account'),
          userName: displayName,
          onUserNameChanged: widget.onUserNameChanged,
        ),
      'Account' => const AccountScreen(),
      'Calendar' => const CalendarScreen(),
      'Reminders' => const RemindersScreen(),
      final title? => _SecondaryScreen(title: title),
      null => pages[_selected],
    };
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: Row(children: [
          Semantics(
            label: 'Smriti home',
            child: Image.asset('assets/images/smriti_avatar.png',
                width: 42, height: 42, fit: BoxFit.contain),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _TopAction(
                        icon: Icons.calendar_month_outlined,
                        label: strings.get('calendar'),
                        onPressed: () => _openSecondary('Calendar')),
                    _TopAction(
                        icon: Icons.notifications_none,
                        label: strings.get('reminders'),
                        onPressed: () => _openSecondary('Reminders')),
                    _TopAction(
                        icon: Icons.photo_library_outlined,
                        label: strings.get('photos'),
                        onPressed: () => _openSecondary('Photos')),
                    _TopAction(
                        icon: Icons.settings_outlined,
                        label: strings.get('settings'),
                        onPressed: () => _openSecondary('Settings')),
                  ]),
            ),
          ),
        ]),
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: activePage,
              ),
            ),
          ),
          GlobalVoiceControl(
            state: _voiceState,
            onPressed: () => setState(
              () => _voiceState = _voiceState == 'idle' ? 'listening' : 'idle',
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppTheme.bottomBarGold,
        selectedIndex: _selected,
        onDestinationSelected: (value) => setState(() {
          _selected = value;
          _topPage = null;
        }),
        destinations: [
          NavigationDestination(
            icon: const Icon(
              Icons.home_outlined,
              size: AppTheme.standardIconSize,
            ),
            selectedIcon: const Icon(
              Icons.home,
              size: AppTheme.standardIconSize,
            ),
            label: labels[0],
          ),
          NavigationDestination(
            icon: const Icon(
              Icons.chat_bubble_outline,
              size: AppTheme.standardIconSize,
            ),
            selectedIcon: const Icon(
              Icons.chat_bubble,
              size: AppTheme.standardIconSize,
            ),
            label: labels[1],
          ),
          NavigationDestination(
            icon: const Icon(
              Icons.people_outline,
              size: AppTheme.standardIconSize,
            ),
            selectedIcon: const Icon(
              Icons.people,
              size: AppTheme.standardIconSize,
            ),
            label: labels[2],
          ),
        ],
      ),
    );
  }

  void _openSecondary(String title) => setState(() => _topPage = title);
}

class _TopAction extends StatelessWidget {
  const _TopAction(
      {required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 720;
    return Semantics(
      button: true,
      label: label,
      child: compact
          ? IconButton(
              tooltip: label,
              onPressed: onPressed,
              iconSize: AppTheme.standardIconSize,
              icon: Icon(icon, size: AppTheme.standardIconSize),
            )
          : TextButton.icon(
              onPressed: onPressed,
              icon: Icon(icon, size: AppTheme.standardIconSize),
              label: Text(label),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.ink,
                iconColor: AppTheme.ink,
                iconSize: AppTheme.standardIconSize,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                minimumSize: const Size(0, 44),
                textStyle: const TextStyle(
                  fontSize: AppTheme.navBarFontSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
    );
  }
}

class _SecondaryScreen extends StatelessWidget {
  const _SecondaryScreen({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '$title\n\nThis section is ready for its feature phase.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      );
}
