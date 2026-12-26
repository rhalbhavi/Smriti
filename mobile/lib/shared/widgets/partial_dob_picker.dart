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

class PartialDobPicker extends StatefulWidget {
  const PartialDobPicker({
    super.key,
    this.initial,
    this.showPreview = true,
    required this.onChanged,
  });

  final PartialDateOfBirth? initial;
  final bool showPreview;
  final ValueChanged<PartialDateOfBirth?> onChanged;

  @override
  State<PartialDobPicker> createState() => _PartialDobPickerState();
}

class _PartialDobPickerState extends State<PartialDobPicker> {
  int? _day;
  int? _month;
  int? _year;
  String? _dayOnlyError;

  static const _months = PartialDateOfBirth._months;

  @override
  void initState() {
    super.initState();
    _syncFromWidget();
  }

  @override
  void didUpdateWidget(covariant PartialDobPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initial != widget.initial) _syncFromWidget();
  }

  void _syncFromWidget() {
    _day = widget.initial?.day;
    _month = widget.initial?.month;
    _year = widget.initial?.year;
    _dayOnlyError = _hasOnlyDay ? 'Select a month or year with the day.' : null;
  }

  bool get _hasOnlyDay => _day != null && _month == null && _year == null;

  void _emit() {
    if (_hasOnlyDay) {
      _dayOnlyError = 'Select a month or year with the day.';
      return;
    }
    _dayOnlyError = null;
    widget.onChanged(PartialDateOfBirth(day: _day, month: _month, year: _year));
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

    final preview = PartialDateOfBirth(day: _day, month: _month, year: _year);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showPreview) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                          ? 'Select a month, day, year, or any combination'
                          : preview.format(),
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<int?>(
                  initialValue: _month,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Month'),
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
                  onChanged: (value) => setState(() {
                    _month = value;
                    if (_day != null && _day! > _maxDaysInMonth) {
                      _day = _maxDaysInMonth;
                    }
                    _emit();
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int?>(
                  initialValue: _year,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Year'),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Select'),
                    ),
                    for (final y in years)
                      DropdownMenuItem<int?>(value: y, child: Text('$y')),
                  ],
                  onChanged: (value) => setState(() {
                    _year = value;
                    if (_day != null && _day! > _maxDaysInMonth) {
                      _day = _maxDaysInMonth;
                    }
                    _emit();
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Day (tap to select or unselect)',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (_dayOnlyError != null) ...[
            const SizedBox(height: 3),
            Text(
              _dayOnlyError!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var d = 1; d <= maxDays; d++)
                ChoiceChip(
                  label: Text('$d', style: const TextStyle(fontSize: 16)),
                  selected: _day == d,
                  selectedColor: AppTheme.bottomBarGold,
                  backgroundColor: Colors.white,
                  side: BorderSide(
                    color: _day == d
                        ? AppTheme.bottomBarGold
                        : AppTheme.cardBorder,
                  ),
                  onSelected: (selected) {
                    setState(() {
                      _day = selected ? d : null;
                      _emit();
                    });
                  },
                ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                setState(() {
                  _day = null;
                  _month = null;
                  _year = null;
                  _emit();
                });
              },
              child: const Text('Clear'),
            ),
          ),
        ],
      ),
    );
  }
}
