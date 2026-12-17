import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';

/// Bộ chọn khoảng trình độ dùng chung cho các luồng cần chọn từ mức đến mức.
/// Người dùng chạm hai ô; nếu chọn đầu sau cao hơn đầu cuối, widget tự sắp xếp lại.
class LevelRangeSelector extends StatefulWidget {
  final int initialMin;
  final int initialMax;
  final ValueChanged<({int min, int max})>? onChanged;
  final bool enabled;
  final bool showDescription;

  const LevelRangeSelector({
    super.key,
    this.initialMin = 1,
    this.initialMax = 8,
    this.onChanged,
    this.enabled = true,
    this.showDescription = true,
  });

  @override
  State<LevelRangeSelector> createState() => _LevelRangeSelectorState();
}

class _LevelRangeSelectorState extends State<LevelRangeSelector> {
  static const List<String> _labels = ['Y', 'TBY', 'TB-', 'TB', 'TB+', 'K', 'BC', 'CN'];
  static const List<String> _descriptions = [
    'Yếu',
    'Trung bình yếu',
    'Trung bình trừ',
    'Trung bình',
    'Trung bình cộng',
    'Khá',
    'Bán chuyên',
    'Chuyên nghiệp',
  ];

  late int _min;
  late int _max;
  int? _firstTap;
  bool _hasRange = true;

  @override
  void initState() {
    super.initState();
    _min = widget.initialMin.clamp(1, 8).toInt();
    _max = widget.initialMax.clamp(1, 8).toInt();
    if (_min > _max) {
      final oldMin = _min;
      _min = _max;
      _max = oldMin;
    }
  }

  @override
  void didUpdateWidget(covariant LevelRangeSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMin != widget.initialMin || oldWidget.initialMax != widget.initialMax) {
      _min = widget.initialMin.clamp(1, 8).toInt();
      _max = widget.initialMax.clamp(1, 8).toInt();
      if (_min > _max) {
        final oldMin = _min;
        _min = _max;
        _max = oldMin;
      }
      _firstTap = null;
      _hasRange = true;
    }
  }

  void _select(int value) {
    if (!widget.enabled) return;
    setState(() {
      if (_firstTap == null) {
        _firstTap = value;
        _min = value;
        _max = value;
        _hasRange = false;
      } else {
        final first = _firstTap!;
        _min = first < value ? first : value;
        _max = first > value ? first : value;
        _firstTap = null;
        _hasRange = true;
      }
    });
    widget.onChanged?.call((min: _min, max: _max));
  }

  String get _description {
    if (!_hasRange) return 'Chọn ô thứ hai để hoàn tất khoảng trình độ.';
    if (_min == 1 && _max == 8) return 'Mọi trình độ';
    if (_min == _max) return 'Chỉ trình độ ${_descriptions[_min - 1]}';
    return 'Từ ${_descriptions[_min - 1]} đến ${_descriptions[_max - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: List.generate(_labels.length, (index) {
            final value = index + 1;
            final selected = _hasRange
                ? value >= _min && value <= _max
                : value == _firstTap;
            final endpoint = _hasRange && (value == _min || value == _max);
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: index == _labels.length - 1 ? 0 : 2),
                child: Tooltip(
                  message: _descriptions[index],
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => _select(value),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: endpoint || (!_hasRange && selected)
                            ? AppTheme.primaryColor
                            : selected
                                ? AppTheme.mintSoft
                                : Colors.white,
                        border: Border.all(
                          color: endpoint || (!_hasRange && selected)
                              ? AppTheme.primaryColor
                              : selected
                                  ? AppTheme.mintLine
                                  : AppTheme.fieldBorder,
                          width: selected ? 1.6 : 1,
                        ),
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _labels[index],
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: endpoint || (!_hasRange && selected)
                                  ? Colors.white
                                  : AppTheme.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        if (widget.showDescription) ...[
          const SizedBox(height: 8),
          Text(
            _description,
            style: const TextStyle(
              color: AppTheme.hintGrey,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}
