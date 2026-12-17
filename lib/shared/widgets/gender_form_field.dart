import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/validators.dart';

/// Nhãn hiển thị cho giới tính của BE ('male' | 'female' | null).
String genderLabel(String? gender) => switch (gender) {
      'male' => 'Nam',
      'female' => 'Nữ',
      _ => 'Chưa chọn',
    };

/// Ô chọn giới tính Nam / Nữ trong Form. Giá trị: 'male' | 'female'.
/// [required] = true (mặc định) thì Form.validate() báo lỗi khi chưa chọn.
class GenderFormField extends FormField<String> {
  GenderFormField({
    super.key,
    super.initialValue,
    ValueChanged<String?>? onChanged,
    bool required = true,
    String label = 'Giới tính',
  }) : super(
          validator: (value) => required ? Validators.gender(value) : null,
          builder: (state) {
            void pick(String value) {
              state.didChange(value);
              onChanged?.call(value);
            }

            Widget option(String value, String text, IconData icon) {
              final selected = state.value == value;
              return Expanded(
                child: ChoiceChip(
                  showCheckmark: false,
                  selected: selected,
                  onSelected: (_) => pick(value),
                  selectedColor: AppTheme.primaryColor,
                  label: SizedBox(
                    width: double.infinity,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 18, color: selected ? Colors.white : AppTheme.hintGrey),
                        const SizedBox(width: 6),
                        Text(
                          text,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : AppTheme.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(required ? '$label *' : label, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    option('male', 'Nam', Icons.male),
                    const SizedBox(width: 10),
                    option('female', 'Nữ', Icons.female),
                  ],
                ),
                if (state.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text(
                      state.errorText!,
                      style: TextStyle(color: Theme.of(state.context).colorScheme.error, fontSize: 12),
                    ),
                  ),
              ],
            );
          },
        );
}
