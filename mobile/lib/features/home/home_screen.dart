import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    this.userName = 'Friend',
    this.onOpenChat,
    this.onOpenPhotoAlbum,
  });

  final String userName;
  final VoidCallback? onOpenChat;
  final VoidCallback? onOpenPhotoAlbum;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final now = DateTime.now();
    final name = userName.trim().isEmpty ? 'Friend' : userName.trim();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '${_greeting(now.hour)}, $name! 👋',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 6),
        Text(
          '${_weekday(now.weekday)}, ${now.day} ${_month(now.month)}',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        Text(
          strings.get('today'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Card(
          color: AppTheme.goldSoft,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                const Icon(
                  Icons.event_available_outlined,
                  size: AppTheme.standardIconSize,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'A little space in your day',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Your appointments and reminders will appear here when you add them.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'A gentle place to begin',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _Shortcut(
              icon: Icons.chat_bubble_outline,
              label: 'Talk to Smriti',
              color: AppTheme.peach,
              onTap: onOpenChat,
            ),
            _Shortcut(
              icon: Icons.photo_library_outlined,
              label: 'Open Photo Album',
              color: AppTheme.green,
              onTap: onOpenPhotoAlbum,
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Your day will fill in as you add events, reminders, and memories.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }

  static String _greeting(int hour) => hour < 12
      ? 'Good morning'
      : hour < 17
          ? 'Good afternoon'
          : 'Good evening';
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

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
        color: color,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: AppTheme.standardIconSize),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: AppTheme.buttonFontSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
