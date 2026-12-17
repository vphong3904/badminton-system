import 'package:flutter/material.dart';
import 'package:badminton_app/core/data/vn_locations.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/shared/model/community_filter_model.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/shared/center_dialog.dart';
import 'package:badminton_app/shared/date_picker_dialog.dart';
import 'package:badminton_app/shared/level_range_selector.dart';

/// Khung giờ chơi cho phép chọn nhiều: mã gửi lên server → nhãn hiển thị.
const List<({String id, String label})> kCommunityTimeSlots = [
  (id: 'sang', label: 'Sáng (trước 12h)'),
  (id: 'chieu', label: 'Chiều (12h–17h)'),
  (id: 'toi', label: 'Tối (từ 17h)'),
];

/// Loại ô lọc mà bảng "Bộ lọc" biết vẽ. Thêm loại mới = thêm 1 giá trị ở đây
/// + 1 nhánh trong [CommunityFilterField] và [_FilterSheetState._buildField].
/// Kiểu giá trị: level = `LevelRange`, date = `DateTime?`, area = [CommunityArea],
/// timeSlots = `Set<String>` (mã trong [kCommunityTimeSlots]).
enum CommunityFilterKind { level, date, area, timeSlots }

/// Mô tả MỘT trường lọc. Mỗi tab truyền vào danh sách trường của riêng mình:
/// bài đăng = trình độ + ngày chơi, đội nhóm = trình độ.
class CommunityFilterField {
  /// Khóa trong map giá trị (`values` / `onApply`).
  final String key;
  final CommunityFilterKind kind;
  final String title;

  const CommunityFilterField.level({this.key = 'level', this.title = 'Trình độ'})
      : kind = CommunityFilterKind.level;

  const CommunityFilterField.date({this.key = 'date', this.title = 'Ngày chơi'})
      : kind = CommunityFilterKind.date;

  const CommunityFilterField.area({this.key = 'area', this.title = 'Khu vực'})
      : kind = CommunityFilterKind.area;

  const CommunityFilterField.timeSlots({this.key = 'timeSlots', this.title = 'Khung giờ chơi'})
      : kind = CommunityFilterKind.timeSlots;

  /// Giá trị "không lọc" của trường.
  Object? get emptyValue {
    switch (kind) {
      case CommunityFilterKind.level:
        return kAllCommunityLevels;
      case CommunityFilterKind.date:
        return null;
      case CommunityFilterKind.area:
        return kNoCommunityArea;
      case CommunityFilterKind.timeSlots:
        return const <String>{};
    }
  }

  /// Trường đang có lọc không (dùng để đếm số hiện trên nút).
  bool isActive(Object? value) {
    switch (kind) {
      case CommunityFilterKind.level:
        return value is LevelRange && !isAllCommunityLevels(value);
      case CommunityFilterKind.date:
        return value is DateTime;
      case CommunityFilterKind.area:
        return value is CommunityArea && value.province != null;
      case CommunityFilterKind.timeSlots:
        return value is Set<String> && value.isNotEmpty;
    }
  }
}

/// Ô tìm kiếm + MỘT nút "Bộ lọc" (giống màn tìm kiếm sân), dùng chung cho
/// tab Tìm người chơi và tab Đội nhóm.
///
/// - [values]: giá trị lọc hiện tại, khóa theo [CommunityFilterField.key]
///   (trình độ là `LevelRange`, ngày là `DateTime?`).
/// - [onApply]: gọi MỘT lần khi bấm "Áp dụng", kèm map giá trị mới của mọi trường.
///   Đóng bảng bằng vuốt/chạm ngoài thì không gọi.
class CommunitySearchFilterBar extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final VoidCallback onSubmitted;
  final List<CommunityFilterField> fields;
  final Map<String, Object?> values;
  final ValueChanged<Map<String, Object?>> onApply;

  const CommunitySearchFilterBar({
    super.key,
    required this.controller,
    required this.onSubmitted,
    required this.fields,
    required this.values,
    required this.onApply,
    this.hint = 'Tìm kiếm...',
  });

  int get _activeCount =>
      fields.where((f) => f.isActive(values[f.key])).length;

  Future<void> _openSheet(BuildContext context) async {
    final result = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _FilterSheet(fields: fields, initial: values),
    );
    if (result != null) onApply(result);
  }

  @override
  Widget build(BuildContext context) {
    final count = _activeCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: kCardShadow,
              ),
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                // Không đọc value.text từ callback: Flutter Web đôi khi
                // trả value chưa khởi tạo trong frame đầu tiên.
                builder: (context, _, __) => TextField(
                  controller: controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => onSubmitted(),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 14),
                    prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.primaryColor),
                    suffixIcon: controller.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Xóa',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              controller.clear();
                              onSubmitted();
                            },
                          ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: 'Bộ lọc',
            child: Material(
              color: AppTheme.primaryColor,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _openSheet(context),
                child: SizedBox(
                  width: 50,
                  height: 50,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(Icons.tune_rounded, color: Colors.white, size: 22),
                      if (count > 0)
                        Positioned(
                          top: -5,
                          right: -5,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                            child: Text(
                              '$count',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  final List<CommunityFilterField> fields;
  final Map<String, Object?> initial;

  const _FilterSheet({required this.fields, required this.initial});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  /// Bản nháp: chỉ ghi ra ngoài khi bấm "Áp dụng".
  late final Map<String, Object?> _draft;

  /// Tăng mỗi lần "Đặt lại" để các ô có state riêng (chọn trình độ) dựng lại từ đầu.
  int _resetCount = 0;

  @override
  void initState() {
    super.initState();
    _draft = {
      for (final f in widget.fields) f.key: widget.initial[f.key] ?? f.emptyValue,
    };
  }

  void _reset() {
    setState(() {
      for (final f in widget.fields) {
        _draft[f.key] = f.emptyValue;
      }
      _resetCount++;
    });
  }

  Future<void> _pickDate(CommunityFilterField field) async {
    final today = DateTime.now();
    final current = _draft[field.key] as DateTime?;
    final picked = await showDatePickerDialog(
      context,
      initial: current ?? today,
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: today.add(const Duration(days: 365)),
      title: 'Chọn ${field.title.toLowerCase()}',
    );
    if (picked != null && mounted) setState(() => _draft[field.key] = picked);
  }

  Future<void> _pickProvince(CommunityFilterField field) async {
    final area = _draft[field.key] as CommunityArea;
    final value = await showOptionDialog(
      context,
      title: 'Tỉnh/Thành phố',
      options: vnLocations.keys.toList(),
      selected: area.province,
      allLabel: 'Tất cả',
    );
    if (value == null || !mounted) return;
    final next = value.isEmpty ? null : value;
    setState(() {
      // Đổi tỉnh thì bỏ quận cũ.
      _draft[field.key] = (
        province: next,
        district: next == area.province ? area.district : null,
      );
    });
  }

  Future<void> _pickDistrict(CommunityFilterField field) async {
    final area = _draft[field.key] as CommunityArea;
    final value = await showOptionDialog(
      context,
      title: 'Quận/Huyện',
      options: vnLocations[area.province] ?? const [],
      selected: area.district,
      allLabel: 'Tất cả',
    );
    if (value == null || !mounted) return;
    setState(() {
      _draft[field.key] = (province: area.province, district: value.isEmpty ? null : value);
    });
  }

  /// Ô chọn dạng hộp có mũi tên (giống màn tìm kiếm sân).
  Widget _selectBox(String placeholder, String value, VoidCallback? onTap) {
    final has = value.isNotEmpty;
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: has ? AppTheme.primaryColor : AppTheme.fieldBorder),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  has ? value : placeholder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: has ? AppTheme.ink : AppTheme.hintGrey,
                  ),
                ),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded, color: AppTheme.hintGrey),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField(CommunityFilterField field) {
    switch (field.kind) {
      case CommunityFilterKind.level:
        final level = _draft[field.key] as LevelRange;
        return LevelRangeSelector(
          key: ValueKey('${field.key}-$_resetCount'),
          initialMin: level.min,
          initialMax: level.max,
          onChanged: (value) => _draft[field.key] = value,
        );
      case CommunityFilterKind.area:
        final area = _draft[field.key] as CommunityArea;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _selectBox('Tỉnh/Thành phố', area.province ?? '', () => _pickProvince(field)),
            const SizedBox(height: 10),
            _selectBox(
              'Quận/Huyện',
              area.district ?? '',
              area.province == null ? null : () => _pickDistrict(field),
            ),
            if (area.province == null)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Chọn Tỉnh/Thành phố trước để chọn Quận/Huyện.',
                  style: TextStyle(fontSize: 12, color: AppTheme.hintGrey),
                ),
              ),
          ],
        );
      case CommunityFilterKind.timeSlots:
        final chosen = _draft[field.key] as Set<String>;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final slot in kCommunityTimeSlots)
              FilterChip(
                label: Text(slot.label),
                selected: chosen.contains(slot.id),
                showCheckmark: false,
                selectedColor: AppTheme.mintSoft,
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: chosen.contains(slot.id) ? AppTheme.primaryColor : AppTheme.fieldBorder,
                ),
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: chosen.contains(slot.id) ? AppTheme.primaryColor : AppTheme.ink,
                ),
                onSelected: (on) => setState(() {
                  final next = {...chosen};
                  on ? next.add(slot.id) : next.remove(slot.id);
                  _draft[field.key] = next;
                }),
              ),
          ],
        );
      case CommunityFilterKind.date:
        final date = _draft[field.key] as DateTime?;
        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _pickDate(field),
          child: Container(
            height: 46,
            padding: const EdgeInsets.only(left: 12, right: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: date == null ? AppTheme.fieldBorder : AppTheme.primaryColor,
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.event, size: 18, color: AppTheme.primaryColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    date == null
                        ? 'Chọn ${field.title.toLowerCase()}'
                        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}',
                    style: TextStyle(
                      fontSize: 14,
                      color: date == null ? AppTheme.hintGrey : AppTheme.ink,
                    ),
                  ),
                ),
                if (date != null)
                  IconButton(
                    tooltip: 'Bỏ ngày',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _draft[field.key] = null),
                  ),
              ],
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.fieldBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Row(
              children: [
                IconTile(icon: Icons.tune_rounded, size: 34),
                SizedBox(width: 10),
                Text(
                  'Bộ lọc',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.ink),
                ),
              ],
            ),
            for (final field in widget.fields) ...[
              const SizedBox(height: 18),
              Text(
                field.title,
                style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.ink),
              ),
              const SizedBox(height: 10),
              _buildField(field),
            ],
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  flex: 4,
                  child: CommunityButton(
                    label: 'Đặt lại',
                    style: CommunityButtonStyle.outline,
                    onPressed: _reset,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 6,
                  child: CommunityButton(
                    label: 'Áp dụng',
                    onPressed: () => Navigator.pop(context, Map<String, Object?>.of(_draft)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
