class SeasonalAssets {
  SeasonalAssets._();

  static String get topbar => _path('topbar/');
  static String get chatProfile => _path('chat/pfp_');
  static String get chatLanding => _path('chat/landing_');
  static String get splash => _path('splash/');
  static String get setup => _path('splash/setup_');

  static String _path(String prefix, {DateTime? date}) {
    final today = date ?? DateTime.now();
    final suffix = switch (today.month) {
      12 when today.day >= 21 && today.day <= 27 => 'christmas',
      10 when today.day >= 25 && today.day <= 31 => 'halloween',
      _ => 'default',
    };
    return 'assets/images/$prefix$suffix.png';
  }
}
