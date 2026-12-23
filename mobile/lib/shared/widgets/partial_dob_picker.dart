import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

@immutable
class PartialDateOfBirth {
  const PartialDateOfBirth({this.day, this.month, this.year});

  final int? day;
  final int? month;
  final int? year;

  bool get isEmpty => day == null && month == null && year == null;

  static const _months = [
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
  ];

  String format() {
    if (isEmpty) return 'Not set (optional)';
    final parts = <String>[];
    if (day != null) {
      parts.add(month != null ? '$day' : 'Day $day');
    }
    if (month != null) {
      parts.add(_months[month! - 1]);
    }
    if (year != null) {
      parts.add('$year');
    }
    return parts.join(' ');
  }

  @override
  bool operator ==(Object other) =>
      other is PartialDateOfBirth &&
      other.day == day &&
      other.month == month &&
      other.year == year;

  @override
  int get hashCode => Object.hash(day, month, year);
}

Future<PartialDateOfBirth?> showPartialDobPicker(
  BuildContext context, {
  PartialDateOfBirth? initial,
}) {
  return showDialog<PartialDateOfBirth>(
    context: context,
    builder: (context) => _PartialDobDialog(initial: initial),
  );
}

class _PartialDobDialog extends StatefulWidget {
  const _PartialDobDialog({this.initial});

  final PartialDateOfBirth? initial;

  @override
  State<_PartialDobDialog> createState() => _PartialDobDialogState();
}

class _PartialDobDialogState extends State<_PartialDobDialog> {
  int? _day;
  int? _month;
  int? _year;

  static const _months = PartialDateOfBirth._months;

  @override
  void initState() {
    super.initState();
    _day = widget.initial?.day;
    _month = widget.initial?.month;
    _year = widget.initial?.year;
  }

  int get _maxDaysInMonth {
    if (_month == null) return 31;
    final y = _year ?? 2024; // Allow Feb 29 when year is not specified.
    return DateUtils.getDaysInMonth(y, _month!);
  }

  @override
  Widget build(BuildContext context) {
    final currentYear = DateTime.now().year;
    final years = [for (var y = currentYear; y >= 1900; y--) y];
    final maxDays = _maxDaysInMonth;
    if (_day != null && _day! > maxDays) {
      _day = maxDays;
    }

    final preview = PartialDateOfBirth(
      day: _day,
      month: _month,
      year: _year,
    );
    final canSave = _day == null || _month != null;

    return AlertDialog(
      title: const Text('Choose your Date of Birth'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.goldSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.bottomBarGold),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.calendar_month_outlined,
                      size: AppTheme.standardIconSize,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        preview.isEmpty
                            ? 'Select month, day, year, or any combination'
                            : preview.format(),
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<int?>(
                      initialValue: _month,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Month',
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Select'),
                        ),
                        for (var i = 0; i < _months.length; i++)
                          DropdownMenuItem<int?>(
                            value: i + 1,
                            child: Text(_months[i]),
                          ),
                      ],
                      onChanged: (value) => setState(() => _month = value),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int?>(
                      initialValue: _year,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Year',
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Select'),
                        ),
                        for (final y in years)
                          DropdownMenuItem<int?>(
                            value: y,
                            child: Text('$y'),
                          ),
                      ],
                      onChanged: (value) => setState(() => _year = value),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Day (tap to select or unselect)',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 1; d <= maxDays; d++)
                    ChoiceChip(
                      label: Text(
                        '$d',
                        style: const TextStyle(fontSize: 16),
                      ),
                      selected: _day == d,
                      selectedColor: AppTheme.bottomBarGold,
                      backgroundColor: Colors.white,
                      side: BorderSide(
                        color: _day == d
                            ? AppTheme.bottomBarGold
                            : AppTheme.cardBorder,
                      ),
                      onSelected: (selected) {
                        setState(() => _day = selected ? d : null);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, const PartialDateOfBirth()),
          child: const Text('Clear'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: canSave ? () => Navigator.pop(context, preview) : null,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
