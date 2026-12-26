import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/localization/app_strings.dart';
import '../../core/models/user_profile.dart';
import '../../core/services/profile_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/partial_dob_picker.dart';

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({
    super.key,
    required this.profile,
    required this.onComplete,
    this.initialLanguage,
    this.saveLocallyOnly = false,
  });

  final UserProfile profile;
  final ValueChanged<UserProfile> onComplete;
  final String? initialLanguage;
  final bool saveLocallyOnly;

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  static const _explicitNameWords = <String>{
    'asshole',
    'bastard',
    'bitch',
    'cock',
    'cunt',
    'dick',
    'fuck',
    'motherfucker',
    'porn',
    'pussy',
    'shit',
    'slut',
    'whore',
  };

  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _repository = ProfileRepository();
  late String _language;
  DateTime? _birthday;
  PartialDateOfBirth? _birthdayParts;
  bool _birthdayExpanded = false;
  bool _busy = false;
  String? _error;

  bool get _nameContainsExplicitWord {
    final words = _name.text.toLowerCase().split(RegExp(r'[^a-z0-9]+'));
    return words.any(_explicitNameWords.contains);
  }

  @override
  void initState() {
    super.initState();
    _name.text = _normalizeName(widget.profile.displayName);
    _nameFocus.addListener(_trimTrailingSpacesWhenUnfocused);
    _language = widget.initialLanguage ?? widget.profile.preferredLanguage;
    _birthday = widget.profile.birthday;
    _birthdayParts = _birthday == null
        ? null
        : PartialDateOfBirth(
            day: _birthday!.day,
            month: _birthday!.month,
            year: _birthday!.year,
          );
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _finish({bool skip = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final displayName = skip || _name.text.trim().isEmpty
          ? (widget.profile.displayName.isEmpty
                ? 'Friend'
                : widget.profile.displayName)
          : _name.text.trim();
      final language = skip ? widget.profile.preferredLanguage : _language;
      final birthday = skip ? widget.profile.birthday : _birthday;
      final profile = widget.saveLocallyOnly
          ? widget.profile.copyWith(
              displayName: displayName,
              birthday: birthday,
              clearBirthday: birthday == null,
              preferredLanguage: language,
              setupCompleted: true,
              updatedAt: DateTime.now().toUtc(),
            )
          : await _repository.completeSetup(
              current: widget.profile,
              displayName: displayName,
              language: language,
              birthday: birthday,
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
                      'These details help Smara feel familiar. Birthday is optional.'),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      SizedBox(
                        width: 104,
                        child: Text(
                          'Name:',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _name,
                          focusNode: _nameFocus,
                          enabled: !_busy,
                          textCapitalization: TextCapitalization.words,
                          inputFormatters: [
                            TextInputFormatter.withFunction((_, newValue) {
                              final updatedText =
                                  _normalizeName(newValue.text);
                              if (updatedText == newValue.text) {
                                return newValue;
                              }

                              int adjustedOffset(int offset) {
                                if (offset < 0) return offset;
                                final safeOffset =
                                    offset.clamp(0, newValue.text.length).toInt();
                                return _normalizeName(
                                  newValue.text.substring(0, safeOffset),
                                ).length;
                              }

                              return newValue.copyWith(
                                text: updatedText,
                                selection: TextSelection(
                                  baseOffset: adjustedOffset(
                                      newValue.selection.baseOffset),
                                  extentOffset: adjustedOffset(
                                      newValue.selection.extentOffset),
                                  affinity: newValue.selection.affinity,
                                  isDirectional:
                                      newValue.selection.isDirectional,
                                ),
                                composing: TextRange.empty,
                              );
                            }),
                          ],
                          onChanged: (_) => setState(() {}),
                          autofillHints: const [AutofillHints.name],
                          decoration: const InputDecoration(
                            hintText: 'What I like to be called',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_nameContainsExplicitWord)
                    Padding(
                      padding: const EdgeInsets.only(left: 104, top: 6),
                      child: Text(
                        'Please choose a different name.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      SizedBox(
                        width: 104,
                        child: Text(
                          'Language:',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Expanded(
                        child: DropdownMenu<String>(
                          initialSelection: AppStrings.supportedLocales
                                  .any((item) => item.languageCode == _language)
                              ? _language
                              : 'en',
                          enableFilter: true,
                          requestFocusOnTap: true,
                          hintText: 'Search or choose a language',
                          dropdownMenuEntries: [
                            for (final item in AppStrings.languageOptions)
                              DropdownMenuEntry(
                                value: item.locale.languageCode,
                                label: item.nativeName == item.englishName
                                    ? item.englishName
                                    : '${item.nativeName} (${item.englishName})',
                              ),
                          ],
                          enabled: !_busy,
                          onSelected: (value) =>
                              setState(() => _language = value ?? 'en'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 120,
                                child: Text(
                                  'Birthday (Optional):',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: _busy
                                      ? null
                                      : () => setState(
                                          () => _birthdayExpanded =
                                              !_birthdayExpanded,
                                        ),
                                  child: Container(
                                    constraints:
                                        const BoxConstraints(minHeight: 58),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: _birthdayExpanded
                                            ? AppTheme.bottomBarGold
                                            : AppTheme.cardBorder,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            _birthdayParts == null ||
                                                    _birthdayParts!.isEmpty
                                                ? 'Select birthday'
                                                : _birthdayParts!.format(),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Icon(
                                          _birthdayExpanded
                                              ? Icons.expand_less
                                              : Icons.expand_more,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_birthdayExpanded)
                          PartialDobPicker(
                            showPreview: false,
                            initial: _birthdayParts,
                            onChanged: (value) {
                              setState(() {
                                _birthdayParts =
                                    value == null || value.isEmpty ? null : value;
                                _birthday = value?.day != null &&
                                        value?.month != null &&
                                        value?.year != null
                                    ? DateTime(
                                        value!.year!,
                                        value.month!,
                                        value.day!,
                                      )
                                    : null;
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _busy ||
                            _name.text.trim().isEmpty ||
                            _nameContainsExplicitWord
                        ? null
                        : () => _finish(),
                    style: ButtonStyle(
                      backgroundColor: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.disabled)
                            ? Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.45)
                            : null,
                      ),
                      foregroundColor: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.disabled)
                            ? Theme.of(context)
                                .colorScheme
                                .onPrimary
                                .withValues(alpha: 0.65)
                            : null,
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Continue to Home'),
                  ),
                  const SizedBox(height: 4),
                  FilledButton(
                    onPressed: _busy ? null : () => _finish(skip: true),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.cancelButton,
                      foregroundColor: AppTheme.ink,
                      minimumSize: const Size(double.infinity, 56),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Skip for now'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  String _normalizeName(String value) {
    final lettersAndSpaces = value.replaceAll(
      RegExp(r'[^\p{L} ]', unicode: true),
      '',
    );
    final withoutLeadingSpaces = lettersAndSpaces.replaceFirst(
      RegExp(r'^ +'),
      '',
    );
    if (withoutLeadingSpaces.isEmpty) return withoutLeadingSpaces;
    final firstRune = withoutLeadingSpaces.runes.first;
    final first = String.fromCharCode(firstRune);
    return '${first.toUpperCase()}${withoutLeadingSpaces.substring(first.length)}';
  }

  void _trimTrailingSpacesWhenUnfocused() {
    if (_nameFocus.hasFocus) return;
    final trimmed = _name.text.replaceFirst(RegExp(r' +$'), '');
    if (trimmed == _name.text) return;
    _name.value = TextEditingValue(
      text: trimmed,
      selection: TextSelection.collapsed(offset: trimmed.length),
    );
    if (mounted) setState(() {});
  }
}
