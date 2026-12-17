import 'package:flutter/material.dart';

import 'package:badminton_app/features/booking/view/widgets/confirm_style.dart';

InputDecoration confirmInputDecoration(String hint, String? error) {
  return InputDecoration(
    hintText: hint,
    errorText: error,
    errorStyle: const TextStyle(color: Color(0xFFD64545), fontSize: 12),
    hintStyle: const TextStyle(fontSize: 14),
    isDense: true,
    filled: true,
    fillColor: Colors.white,
    counterStyle: const TextStyle(color: ConfirmStyle.muted, fontSize: 11),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: Color(0xFFD9DDE1)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: Color(0xFFD9DDE1)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: ConfirmStyle.green, width: 1.6),
    ),
  );
}

/// Nhãn in hoa phía trên ô nhập.
class ConfirmLabel extends StatelessWidget {
  final String text;

  const ConfirmLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: ConfirmStyle.ink,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// Ô nhập chữ của màn xác nhận (tên, ghi chú).
class ConfirmTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final String? error;
  final int minLines;
  final int maxLines;
  final int? maxLength;
  final TextCapitalization textCapitalization;

  /// false khi đang gửi đơn.
  final bool enabled;

  const ConfirmTextField({
    super.key,
    required this.controller,
    required this.hint,
    required this.enabled,
    this.error,
    this.minLines = 1,
    this.maxLines = 1,
    this.maxLength,
    this.textCapitalization = TextCapitalization.none,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      minLines: minLines,
      maxLines: maxLines,
      maxLength: maxLength,
      textCapitalization: textCapitalization,
      enabled: enabled,
      style: const TextStyle(fontSize: 14),
      decoration: confirmInputDecoration(hint, error),
    );
  }
}

/// Ô nhập số điện thoại có tiền tố cờ + "+84".
class ConfirmPhoneField extends StatelessWidget {
  final TextEditingController controller;
  final String? error;
  final bool enabled;

  const ConfirmPhoneField({
    super.key,
    required this.controller,
    required this.enabled,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.phone,
      style: const TextStyle(fontSize: 14),
      decoration: confirmInputDecoration('Nhập số điện thoại', error).copyWith(
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 12, right: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: Color(0xFFDA251D),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.star, size: 13, color: Color(0xFFDDF1E5)),
              ),
              const SizedBox(width: 6),
              const Text('+84', style: TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Container(width: 1, height: 18, color: Colors.black26),
            ],
          ),
        ),
      ),
    );
  }
}
