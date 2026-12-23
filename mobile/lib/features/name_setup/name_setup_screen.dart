import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets/partial_dob_picker.dart';

class NameSetupScreen extends StatefulWidget {
  const NameSetupScreen({
    super.key,
    required this.onContinue,
    this.initialName = '',
    this.initialDob,
  });

  final void Function(String name, PartialDateOfBirth? dob) onContinue;
  final String initialName;
  final PartialDateOfBirth? initialDob;

  @override
  State<NameSetupScreen> createState() => _NameSetupScreenState();
}

class _NameSetupScreenState extends State<NameSetupScreen> {
  late final TextEditingController _controller;
  PartialDateOfBirth? _dob;
  bool _hasName = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
    _dob = widget.initialDob;
    _hasName = _controller.text.trim().isNotEmpty;
    _controller.addListener(_onChanged);
  }

  void _onChanged() {
    final next = _controller.text.trim().isNotEmpty;
    if (next != _hasName && mounted) {
      setState(() => _hasName = next);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    widget.onContinue(name, _dob);
  }

  Future<void> _pickDob() async {
    final picked = await showPartialDobPicker(context, initial: _dob);
    if (picked != null && mounted) {
      setState(() => _dob = picked.isEmpty ? null : picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dobLabel = (_dob == null || _dob!.isEmpty)
        ? 'Choose your Date of Birth (optional)'
        : 'Date of Birth: ${_dob!.format()}';

    return Scaffold(
      backgroundColor: AppTheme.onboardingBlue,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Image.asset(
                      'assets/images/smriti_logo.png',
                      width: 96,
                      height: 96,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Welcome!',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Enter your name:',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _controller,
                    autofocus: true,
                    keyboardType: TextInputType.name,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[\p{L} ]', unicode: true),
                      ),
                      TextInputFormatter.withFunction(
                        (oldValue, newValue) =>
                            _capitalizeFirstLetter(newValue),
                      ),
                    ],
                    style: const TextStyle(fontSize: 20, color: AppTheme.ink),
                    decoration: const InputDecoration(
                      hintText: 'Your name',
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Your name can be changed later at any time if you wish.',
                    style: TextStyle(
                      fontSize: 18,
                      fontStyle: FontStyle.italic,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          const TextSpan(
                            children: [
                              TextSpan(text: 'Choose your Date of Birth '),
                              TextSpan(
                                text: '(Optional)',
                                style: TextStyle(
                                    fontStyle: FontStyle.italic),
                              ),
                            ],
                          ),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: dobLabel,
                        onPressed: _pickDob,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppTheme.ink,
                        ),
                        icon: const Icon(
                          Icons.calendar_month_outlined,
                          size: AppTheme.standardIconSize,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  FilledButton(
                    onPressed: _hasName ? _submit : null,
                    child: const Text(
                      'Continue',
                      style: TextStyle(
                        fontSize: AppTheme.buttonFontSize,
                        fontWeight: FontWeight.w600,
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
  }

  TextEditingValue _capitalizeFirstLetter(TextEditingValue value) {
    final match = RegExp(r'\p{L}', unicode: true).firstMatch(value.text);
    if (match == null) return value;

    final original = value.text.substring(match.start, match.end);
    final capitalized = original.toUpperCase();
    if (original == capitalized) return value;

    final text = value.text.replaceRange(match.start, match.end, capitalized);
    final lengthDelta = capitalized.length - (match.end - match.start);
    int adjustOffset(int offset) {
      if (offset < 0 || offset < match.end) return offset;
      return offset + lengthDelta;
    }

    return value.copyWith(
      text: text,
      selection: TextSelection(
        baseOffset: adjustOffset(value.selection.baseOffset),
        extentOffset: adjustOffset(value.selection.extentOffset),
        affinity: value.selection.affinity,
        isDirectional: value.selection.isDirectional,
      ),
      composing: TextRange(
        start: adjustOffset(value.composing.start),
        end: adjustOffset(value.composing.end),
      ),
    );
  }
}
