import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../../core/models/user_profile.dart';
import '../../core/services/profile_repository.dart';

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({
    super.key,
    required this.profile,
    required this.onComplete,
  });

  final UserProfile profile;
  final ValueChanged<UserProfile> onComplete;

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _name = TextEditingController();
  final _repository = ProfileRepository();
  String _language = 'en';
  DateTime? _birthday;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name.text = widget.profile.displayName;
    _language = widget.profile.preferredLanguage;
    _birthday = widget.profile.birthday;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _finish({bool skip = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final profile = await _repository.completeSetup(
        current: widget.profile,
        displayName: skip || _name.text.trim().isEmpty
            ? (widget.profile.displayName.isEmpty
                ? 'Friend'
                : widget.profile.displayName)
            : _name.text.trim(),
        language: skip ? widget.profile.preferredLanguage : _language,
        birthday: skip ? widget.profile.birthday : _birthday,
      );
      widget.onComplete(profile);
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Could not save the profile yet. Please check the connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(
                padding: const EdgeInsets.all(24),
                shrinkWrap: true,
                children: [
                  Text('A little about me',
                      style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  const Text(
                      'These details help Smriti feel familiar. Birthday is optional.'),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _name,
                    enabled: !_busy,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.name],
                    decoration: const InputDecoration(
                        labelText: 'Name I like to be called',
                        border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: AppStrings.supportedLocales
                            .any((item) => item.languageCode == _language)
                        ? _language
                        : 'en',
                    decoration: const InputDecoration(
                        labelText: 'Language', border: OutlineInputBorder()),
                    items: [
                      for (final item in AppStrings.supportedLocales)
                        DropdownMenuItem(
                            value: item.languageCode,
                            child: Text(item.languageCode.toUpperCase())),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _language = value ?? 'en'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _chooseBirthday,
                    icon: const Icon(Icons.cake_outlined),
                    label: Text(_birthday == null
                        ? 'Add birthday (optional)'
                        : 'Birthday: ${_birthday!.day}/${_birthday!.month}/${_birthday!.year}'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _busy ? null : () => _finish(),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Continue to Home'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : () => _finish(skip: true),
                    child: const Text('Skip for now'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Future<void> _chooseBirthday() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime(1970),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _birthday = picked);
  }
}
