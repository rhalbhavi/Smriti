import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/localization/app_strings.dart';
import '../../core/models/personal_memory.dart';
import '../../shared/widgets/partial_dob_picker.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.locale,
    required this.onLocaleChanged,
    required this.onAccountTap,
    this.onCreateAccountTap,
    this.showCreateAccount = false,
    this.onDeleteAccountTap,
    this.onCalendarTap,
    this.onFamilyTap,
    this.onCaregiverTap,
    this.onGalleryTap,
    this.onAccessibilityTap,
    this.onVoiceTap,
    this.userName = 'Friend',
    this.onUserNameChanged,
    this.dob,
    this.onDobChanged,
    this.personalMemoryEnabled = true,
    this.personalMemories = const [],
    this.onPersonalMemoryChanged,
    this.onPersonalMemoryDeleted,
    this.locationEnabled = true,
    this.onLocationEnabledChanged,
  });
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  final VoidCallback onAccountTap;
  final VoidCallback? onCreateAccountTap;
  final bool showCreateAccount;
  final VoidCallback? onDeleteAccountTap;
  final VoidCallback? onCalendarTap;
  final VoidCallback? onFamilyTap;
  final VoidCallback? onCaregiverTap;
  final VoidCallback? onGalleryTap;
  final VoidCallback? onAccessibilityTap;
  final VoidCallback? onVoiceTap;
  final String userName;
  final ValueChanged<String>? onUserNameChanged;
  final PartialDateOfBirth? dob;
  final ValueChanged<PartialDateOfBirth?>? onDobChanged;
  final bool personalMemoryEnabled;
  final List<PersonalMemory> personalMemories;
  final ValueChanged<bool>? onPersonalMemoryChanged;
  final ValueChanged<PersonalMemory>? onPersonalMemoryDeleted;
  final bool locationEnabled;
  final ValueChanged<bool>? onLocationEnabledChanged;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
    children: [
      Text(
        AppStrings.of(context).get('settings'),
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 16),
      if (onUserNameChanged != null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('Your name'),
            subtitle: Text(userName),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _editName(context),
          ),
        ),
      if (onDobChanged != null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.cake_outlined),
            title: const Text('Date of birth'),
            subtitle: Text(
              (dob == null || dob!.isEmpty)
                  ? 'Not set (optional)'
                  : dob!.format(),
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _editDob(context),
          ),
        ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.language),
          title: const Text('Language'),
          subtitle: Text(_selectedLanguageLabel),
          trailing: const Icon(Icons.arrow_drop_down),
          onTap: () => _chooseLanguage(context),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.accessibility_new),
          title: const Text('Accessibility'),
          subtitle: const Text('Adjust text size across Simi'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onAccessibilityTap,
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.record_voice_over_outlined),
          title: const Text('Voice'),
          subtitle: const Text('Speaking speed and voice controls'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onVoiceTap,
        ),
      ),
      if (onLocationEnabledChanged != null)
        Card(
          child: SwitchListTile(
            secondary: const Icon(Icons.location_on_outlined),
            title: const Text('Location'),
            subtitle: const Text(
              'Allow or deny Simi access to your device’s location.',
            ),
            value: locationEnabled,
            onChanged: onLocationEnabledChanged,
          ),
        ),
      if (onPersonalMemoryChanged != null)
        Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.psychology_outlined),
                title: const Text('Personal memory'),
                subtitle: const Text(
                  'Use details you approve to personalise Simi. It asks before saving.',
                ),
                value: personalMemoryEnabled,
                onChanged: onPersonalMemoryChanged,
              ),
              if (personalMemories.isNotEmpty)
                ExpansionTile(
                  title: Text('${personalMemories.length} saved details'),
                  subtitle: const Text(
                    'Review, correct, or forget details in Chat.',
                  ),
                  children: [
                    for (final memory in personalMemories)
                      ListTile(
                        title: Text(memory.content),
                        subtitle: Text(memory.topic),
                        trailing: IconButton(
                          tooltip: 'Forget saved detail',
                          onPressed: onPersonalMemoryDeleted == null
                              ? null
                              : () => onPersonalMemoryDeleted!(memory),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.calendar_month_outlined),
          title: const Text('Calendar'),
          subtitle: const Text('Events and important dates'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onCalendarTap,
        ),
      ),
      if (onFamilyTap != null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.family_restroom_outlined),
            title: const Text('Family Circle'),
            subtitle: const Text(
              'Invite people to content you choose to share',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: onFamilyTap,
          ),
        ),
      if (onGalleryTap != null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Gallery'),
            subtitle: const Text('Choose media and manage your Albums'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onGalleryTap,
          ),
        ),
      if (onCaregiverTap != null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.volunteer_activism_outlined),
            title: const Text('Caregiver Dashboard'),
            subtitle: const Text('View information shared with you'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onCaregiverTap,
          ),
        ),
      if (!showCreateAccount)
        Card(
          child: ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: const Text('Account and sync'),
            subtitle: const Text('Sign in or continue with local session data'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onAccountTap,
          ),
        ),
      if (showCreateAccount && onCreateAccountTap != null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.cloud_upload_outlined),
            title: const Text('Create an account'),
            subtitle: const Text('Keep your progress and sync across devices'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onCreateAccountTap,
          ),
        ),
      if (onDeleteAccountTap != null)
        Card(
          child: ListTile(
            leading: Icon(
              Icons.delete_forever_outlined,
              color: Theme.of(context).colorScheme.error,
            ),
            title: const Text('Delete account'),
            subtitle: const Text(
              'Permanently delete your Simi account and cloud data.',
            ),
            onTap: onDeleteAccountTap,
          ),
        ),
    ],
  );

  String get _selectedLanguageLabel => AppStrings.languageOptions
      .firstWhere((item) => item.locale.languageCode == locale.languageCode)
      .englishName;

  Future<void> _chooseLanguage(BuildContext context) async {
    final selected = await showDialog<Locale>(
      context: context,
      builder: (context) => _LanguagePickerDialog(selectedLocale: locale),
    );
    if (selected != null) onLocaleChanged(selected);
  }

  Future<void> _editName(BuildContext context) async {
    final controller = TextEditingController(text: userName);
    final updated = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final valid = controller.text.trim().isNotEmpty;
          return AlertDialog(
            title: const Text('Change your name'),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.name,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  RegExp(r'[\p{L} ]', unicode: true),
                ),
              ],
              style: Theme.of(context).textTheme.bodyLarge,
              decoration: const InputDecoration(labelText: 'Your name'),
              onChanged: (_) => setDialogState(() {}),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: valid
                    ? () => Navigator.pop(context, controller.text.trim())
                    : null,
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    if (updated != null && updated.isNotEmpty) {
      onUserNameChanged?.call(updated);
    }
  }

  Future<void> _editDob(BuildContext context) async {
    final picked = await showPartialDobPicker(context, initial: dob);
    if (picked != null) {
      onDobChanged?.call(picked.isEmpty ? null : picked);
    }
  }
}

class _LanguagePickerDialog extends StatefulWidget {
  const _LanguagePickerDialog({required this.selectedLocale});

  final Locale selectedLocale;

  @override
  State<_LanguagePickerDialog> createState() => _LanguagePickerDialogState();
}

class _LanguagePickerDialogState extends State<_LanguagePickerDialog> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final options = AppStrings.languageOptions.where((option) {
      return option.nativeName.toLowerCase().contains(query) ||
          option.englishName.toLowerCase().contains(query) ||
          option.locale.languageCode.toLowerCase().contains(query);
    }).toList();

    return AlertDialog(
      title: const Text('Choose your language'),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Search language',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close),
                      ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: options.isEmpty
                  ? Center(child: Text('No languages match "$_query".'))
                  : ListView.builder(
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final option = options[index];
                        final selected =
                            option.locale.languageCode ==
                            widget.selectedLocale.languageCode;
                        return ListTile(
                          selected: selected,
                          title: Text(
                            '${option.nativeName} (${option.englishName})',
                          ),
                          trailing: selected ? const Icon(Icons.check) : null,
                          onTap: () => Navigator.pop(context, option.locale),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
