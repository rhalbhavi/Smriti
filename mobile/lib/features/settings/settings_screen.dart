import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/localization/app_strings.dart';
import '../../core/models/personal_memory.dart';
import '../../core/theme/app_theme.dart';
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headingStyle = theme.listTileTheme.titleTextStyle?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final subtitleStyle = theme.listTileTheme.subtitleTextStyle?.copyWith(
      fontSize: theme.listTileTheme.titleTextStyle?.fontSize ?? 18,
    );
    return Theme(
      data: theme.copyWith(
        listTileTheme: theme.listTileTheme.copyWith(
          titleTextStyle: headingStyle,
          subtitleTextStyle: subtitleStyle,
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
        children: [
          Text(
            AppStrings.of(context).get('settings'),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          if (onUserNameChanged != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.person_outline),
                      title: const Text('Your Name'),
                    ),
                    _InlineNameField(
                      initialValue: userName,
                      onChanged: onUserNameChanged!,
                    ),
                  ],
                ),
              ),
            ),
          if (onDobChanged != null)
            _DateOfBirthCard(dob: dob, onChanged: onDobChanged!),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.language),
                    title: const Text('Language'),
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) => DropdownMenu<Locale>(
                      width: constraints.maxWidth,
                      initialSelection: locale,
                      enableFilter: true,
                      requestFocusOnTap: true,
                      textStyle: theme.listTileTheme.titleTextStyle?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                      menuHeight: 360,
                      alignmentOffset: Offset.zero,
                      inputDecorationTheme: const InputDecorationTheme(
                        isDense: true,
                        constraints: BoxConstraints(
                          minHeight: 48,
                          maxHeight: 48,
                        ),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      hintText: 'Search or choose a language',
                      dropdownMenuEntries: [
                        for (final option in AppStrings.languageOptions)
                          DropdownMenuEntry(
                            value: option.locale,
                            label: option.nativeName == option.englishName
                                ? option.englishName
                                : '${option.nativeName} (${option.englishName})',
                          ),
                      ],
                      onSelected: (selected) {
                        if (selected != null) onLocaleChanged(selected);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.accessibility_new),
              title: const Text('Accessibility'),
              subtitle: const Text('Adjust text size across Smara'),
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
                  'Allow or deny Smara access to your device’s location.',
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
                    title: const Text('Personal Memory'),
                    subtitle: const Text(
                      'Use details you approve to personalise Smara. It asks before saving.',
                    ),
                    value: personalMemoryEnabled,
                    onChanged: onPersonalMemoryChanged,
                  ),
                  if (personalMemories.isNotEmpty)
                    ExpansionTile(
                      title: Text('${personalMemories.length} Saved Details'),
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
                title: const Text('Account and Sync'),
                subtitle: const Text(
                  'Sign in or continue with local session data',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: onAccountTap,
              ),
            ),
          if (showCreateAccount && onCreateAccountTap != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_upload_outlined),
                title: const Text('Create an Account'),
                subtitle: const Text(
                  'Keep your progress and sync across devices',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: onCreateAccountTap,
              ),
            ),
          if (!showCreateAccount && onDeleteAccountTap != null)
            Card(
              child: ListTile(
                leading: Icon(
                  Icons.delete_forever_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: const Text('Delete Account'),
                subtitle: const Text(
                  'Permanently delete your Smara account and cloud data.',
                ),
                onTap: onDeleteAccountTap,
              ),
            ),
        ],
      ),
    );
  }
}

class _DateOfBirthCard extends StatefulWidget {
  const _DateOfBirthCard({required this.dob, required this.onChanged});

  final PartialDateOfBirth? dob;
  final ValueChanged<PartialDateOfBirth?> onChanged;

  @override
  State<_DateOfBirthCard> createState() => _DateOfBirthCardState();
}

class _DateOfBirthCardState extends State<_DateOfBirthCard> {
  bool _expanded = false;
  PartialDateOfBirth? _valueBeforeExpansion;

  void _toggleExpanded() {
    if (_expanded) {
      setState(() => _expanded = false);
      return;
    }
    _valueBeforeExpansion = widget.dob;
    setState(() => _expanded = true);
  }

  void _cancelExpandedEdit() {
    final previousValue = _valueBeforeExpansion;
    if (previousValue != widget.dob) widget.onChanged(previousValue);
    setState(() => _expanded = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headingStyle = theme.listTileTheme.titleTextStyle?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final selectedStyle = theme.listTileTheme.titleTextStyle?.copyWith(
      fontWeight: FontWeight.w500,
    );
    final value = widget.dob == null || widget.dob!.isEmpty
        ? 'Not set (optional)'
        : widget.dob!.format();

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: _toggleExpanded,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  const SizedBox(width: 40, child: Icon(Icons.cake_outlined)),
                  const SizedBox(width: 16),
                  Expanded(child: Text('Date of Birth', style: headingStyle)),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    color: _expanded ? const Color(0xFFF2C94C) : AppTheme.ink,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: InkWell(
              onTap: _expanded ? _cancelExpandedEdit : _toggleExpanded,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _expanded ? AppTheme.goldSoft : Colors.white,
                  border: Border.all(
                    color: _expanded
                        ? AppTheme.bottomBarGold
                        : AppTheme.cardBorder,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: _expanded
                    ? Row(
                        children: [
                          const Icon(
                            Icons.calendar_month_outlined,
                            size: AppTheme.standardIconSize,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Select a month, day, year, or any combination',
                              style: selectedStyle,
                            ),
                          ),
                        ],
                      )
                    : Text(value, style: selectedStyle),
              ),
            ),
          ),
          if (_expanded)
            PartialDobPicker(
              initial: widget.dob,
              showPreview: false,
              onChanged: (value) => widget.onChanged(
                value == null || value.isEmpty ? null : value,
              ),
            ),
        ],
      ),
    );
  }
}

class _InlineNameField extends StatefulWidget {
  const _InlineNameField({required this.initialValue, required this.onChanged});

  final String initialValue;
  final ValueChanged<String> onChanged;

  @override
  State<_InlineNameField> createState() => _InlineNameFieldState();
}

class _InlineNameFieldState extends State<_InlineNameField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  late String _lastCommitted;

  @override
  void initState() {
    super.initState();
    _lastCommitted = widget.initialValue.trim();
    _controller = TextEditingController(text: widget.initialValue);
    _focusNode = FocusNode()..addListener(_commitOnBlur);
  }

  @override
  void didUpdateWidget(covariant _InlineNameField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && oldWidget.initialValue != widget.initialValue) {
      _lastCommitted = widget.initialValue.trim();
      _controller.text = widget.initialValue;
    }
  }

  void _commitOnBlur() {
    if (!_focusNode.hasFocus) _commit();
  }

  void _commit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      _controller.text = _lastCommitted;
      return;
    }
    if (value == _lastCommitted) return;
    _lastCommitted = value;
    widget.onChanged(value);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_commitOnBlur);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    focusNode: _focusNode,
    keyboardType: TextInputType.name,
    textCapitalization: TextCapitalization.words,
    textInputAction: TextInputAction.done,
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp(r'[\p{L} ]', unicode: true)),
    ],
    style: Theme.of(
      context,
    ).listTileTheme.titleTextStyle?.copyWith(fontWeight: FontWeight.w500),
    decoration: const InputDecoration(
      isDense: true,
      constraints: BoxConstraints(minHeight: 48, maxHeight: 48),
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    onSubmitted: (_) {
      _commit();
      _focusNode.unfocus();
    },
  );
}
