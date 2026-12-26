import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/seasonal_assets.dart';

class LanguageSelectionScreen extends StatefulWidget {
  const LanguageSelectionScreen({
    super.key,
    required this.locale,
    required this.onLocaleChanged,
    required this.onContinue,
  });
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  final VoidCallback onContinue;

  @override
  State<LanguageSelectionScreen> createState() =>
      _LanguageSelectionScreenState();
}

class _LanguageSelectionScreenState extends State<LanguageSelectionScreen> {
  static const _options = AppStrings.languageOptions;

  final _searchController = TextEditingController();
  String _query = '';
  bool _hasSelected = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<({Locale locale, String nativeName, String englishName})>
  get _filteredOptions {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _options;
    return _options.where((option) {
      return option.nativeName.toLowerCase().contains(q) ||
          option.englishName.toLowerCase().contains(q) ||
          option.locale.languageCode.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    assert(_options.length == AppStrings.supportedLocales.length);
    final filtered = _filteredOptions;
    final selectedCode = _hasSelected ? widget.locale.languageCode : null;

    return Scaffold(
      backgroundColor: AppTheme.onboardingBlue,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  Center(
                    child: Image.asset(
                      SeasonalAssets.setup,
                      width: 112,
                      height: 112,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Choose your language',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search language',
                      prefixIcon: const Icon(
                        Icons.search,
                        size: AppTheme.standardIconSize,
                      ),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(
                                Icons.close,
                                size: AppTheme.standardIconSize,
                              ),
                            ),
                    ),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              'No languages match "$_query".',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          )
                        : RadioGroup<String>(
                            groupValue: selectedCode,
                            onChanged: (value) {
                              if (value != null) {
                                setState(() => _hasSelected = true);
                                widget.onLocaleChanged(Locale(value));
                              }
                            },
                            child: ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final item = filtered[index];
                                final selected =
                                    _hasSelected &&
                                    item.locale.languageCode ==
                                        widget.locale.languageCode;
                                return Card(
                                  color: selected
                                      ? AppTheme.goldSoft
                                      : Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                    side: BorderSide(
                                      color: selected
                                          ? AppTheme.bottomBarGold
                                          : AppTheme.cardBorder,
                                      width: selected ? 2 : 1,
                                    ),
                                  ),
                                  child: RadioListTile<String>(
                                    value: item.locale.languageCode,
                                    activeColor: AppTheme.ink,
                                    title: Text(
                                      item.nativeName == item.englishName
                                          ? item.englishName
                                          : '${item.nativeName} (${item.englishName})',
                                      style: const TextStyle(fontSize: 20),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _hasSelected ? widget.onContinue : null,
                    child: const Text(
                      'Continue',
                      style: TextStyle(
                        fontSize: 20,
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
}
