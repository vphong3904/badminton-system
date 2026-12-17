import 'package:flutter/material.dart';
import 'package:badminton_app/core/data/vn_locations.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/shared/center_dialog.dart';

/// Ô chọn giá trị (hiển thị placeholder khi chưa chọn) kèm mũi tên xổ xuống.
/// Có [errorText] thì viền đỏ và hiện dòng báo lỗi ngay dưới ô.
class SelectField extends StatelessWidget {
  final String placeholder;
  final String value;
  final VoidCallback onTap;
  final bool enabled;
  final String? errorText;

  const SelectField({
    required this.placeholder,
    required this.value,
    required this.onTap,
    this.enabled = true,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = value.isNotEmpty;
    final hasError = errorText != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: enabled ? 1 : 0.5,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: enabled ? onTap : null,
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: hasError ? AppTheme.dangerSoft : null,
                border: Border.all(
                  color: hasError ? AppTheme.danger : AppTheme.fieldBorder,
                  width: hasError ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      hasValue ? value : placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: hasValue ? AppTheme.ink : AppTheme.hintGrey,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down,
                    size: 22,
                    color: hasError ? AppTheme.danger : AppTheme.hintGrey,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 3, left: 4),
            child: Text(
              errorText!,
              style: const TextStyle(
                color: AppTheme.danger,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
  }
}

/// Chọn khu vực 2 cấp: Tỉnh/Thành phố → Quận/Huyện (danh mục [vnLocations]).
/// Đổi tỉnh thì xóa quận cũ; chưa chọn tỉnh thì ô quận bị khóa.
/// [allLabel] != null → hộp chọn có dòng "tất cả" để bỏ chọn (dùng ở bộ lọc);
/// null → bắt buộc chọn (dùng ở form). Kết quả trả qua [onChanged] (null = chưa chọn).
class RegionPicker extends StatelessWidget {
  final String? province;
  final String? district;
  final void Function(String? province, String? district) onChanged;
  final String? allLabel;
  final String? provinceError;
  final String? districtError;

  const RegionPicker({
    super.key,
    required this.province,
    required this.district,
    required this.onChanged,
    this.allLabel,
    this.provinceError,
    this.districtError,
  });

  Future<void> _pickProvince(BuildContext context) async {
    final value = await showOptionDialog(
      context,
      title: 'Tỉnh/Thành phố',
      options: vnLocations.keys.toList(),
      selected: province,
      allLabel: allLabel,
    );
    if (value == null) return;
    final next = value.isEmpty ? null : value;
    onChanged(next, next == province ? district : null); // đổi tỉnh thì bỏ quận cũ
  }

  Future<void> _pickDistrict(BuildContext context) async {
    final value = await showOptionDialog(
      context,
      title: 'Quận/Huyện',
      options: vnLocations[province] ?? const [],
      selected: district,
      allLabel: allLabel,
    );
    if (value == null) return;
    onChanged(province, value.isEmpty ? null : value);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectField(
          placeholder: 'Tỉnh/Thành phố',
          value: province ?? '',
          errorText: provinceError,
          onTap: () => _pickProvince(context),
        ),
        const SizedBox(height: 10),
        SelectField(
          placeholder: 'Quận/Huyện',
          value: district ?? '',
          enabled: province != null,
          errorText: districtError,
          onTap: () => _pickDistrict(context),
        ),
      ],
    );
  }
}
