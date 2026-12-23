import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/localization/app_strings.dart';
import '../../shared/widgets/partial_dob_picker.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.locale,
    required this.onLocaleChanged,
    required this.onAccountTap,
    this.onCalendarTap,
    this.onFamilyTap,
    this.userName = 'Friend',
    this.onUserNameChanged,
    this.dob,
    this.onDobChanged,
    this.recallSuggestionsEnabled = true,
    this.onRecallSuggestionsChanged,
  });
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  final VoidCallback onAccountTap;
  final VoidCallback? onCalendarTap;
  final VoidCallback? onFamilyTap;
  final String userName;
  final ValueChanged<String>? onUserNameChanged;
  final PartialDateOfBirth? dob;
  final ValueChanged<PartialDateOfBirth?>? onDobChanged;
  final bool recallSuggestionsEnabled;
  final ValueChanged<bool>? onRecallSuggestionsChanged;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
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
              subtitle: Text(locale.languageCode.toUpperCase()),
              trailing: DropdownButton<Locale>(
                value: locale,
                underline: const SizedBox.shrink(),
                style: Theme.of(context).textTheme.bodyLarge,
                items: [
                  for (final item in AppStrings.supportedLocales)
                    DropdownMenuItem(
                      value: item,
                      child: Text(item.languageCode.toUpperCase()),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) onLocaleChanged(value);
                },
              ),
            ),
          ),
          const Card(
            child: ListTile(
              leading: Icon(Icons.accessibility_new),
              title: Text('Accessibility'),
              subtitle: Text('Text size and display options'),
            ),
          ),
          if (onRecallSuggestionsChanged != null)
            Card(
              child: SwitchListTile(
                secondary: const Icon(Icons.auto_awesome_outlined),
                title: const Text('Little Moments suggestions'),
                subtitle: const Text(
                    'Show optional story and memory prompts on Home and Chat'),
                value: recallSuggestionsEnabled,
                onChanged: onRecallSuggestionsChanged,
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
          Card(
            child: ListTile(
              leading: const Icon(Icons.family_restroom_outlined),
              title: const Text('Family Circle'),
              subtitle:
                  const Text('Invite people to content you choose to share'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onFamilyTap,
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: const Text('Account and sync'),
              subtitle:
                  const Text('Sign in or continue with local session data'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onAccountTap,
            ),
          ),
          const Card(
            child: ListTile(
              leading: Icon(Icons.mic_none),
              title: Text('Voice'),
              subtitle: Text('Voice controls are available on every screen'),
            ),
          ),
        ],
      );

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
