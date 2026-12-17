import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';

/// Lý do báo cáo dùng chung FE/BE (NGHIEP_VU_G11 §10): gửi lên API bằng MÃ, không gửi nhãn tiếng Việt.
const List<({String code, String label})> kReportReasons = [
  (code: 'inappropriate', label: 'Nội dung không phù hợp'),
  (code: 'misleading', label: 'Thông tin sai lệch'),
  (code: 'spam', label: 'Spam hoặc quảng cáo'),
  (code: 'harassment', label: 'Quấy rối hoặc xúc phạm'),
  (code: 'fraud', label: 'Nội dung lừa đảo'),
  (code: 'other', label: 'Lý do khác'),
];

/// Số ký tự tối thiểu của ghi chú khi chọn "Lý do khác" (khớp backend G11.E2).
const int kReportOtherMinLength = 5;

typedef ReportInput = ({String reason, String note});

/// Bảng báo cáo vi phạm (G11.H1): KHÔNG chọn sẵn lý do; nút "Gửi báo cáo" tắt tới khi chọn;
/// "Lý do khác" bắt buộc ghi chú ≥ [kReportOtherMinLength] ký tự. Trả null nếu khách đóng.
Future<ReportInput?> showReportSheet(BuildContext context, {String title = 'Báo cáo nội dung'}) {
  return showModalBottomSheet<ReportInput>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _ReportSheet(title: title),
  );
}

class _ReportSheet extends StatefulWidget {
  final String title;
  const _ReportSheet({required this.title});

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  String? _reason;
  final TextEditingController _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Rebuild khi gõ ghi chú để nút Gửi bật/tắt đúng.
    _note.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _isOther => _reason == 'other';
  bool get _canSubmit => _reason != null && (!_isOther || _note.text.trim().length >= kReportOtherMinLength);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Hãy chọn lý do nội dung này có vấn đề.', style: TextStyle(color: AppTheme.hintGrey)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in kReportReasons)
                  ChoiceChip(
                    label: Text(item.label),
                    selected: _reason == item.code,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _reason = item.code),
                    selectedColor: AppTheme.mintSoft,
                    backgroundColor: Colors.white,
                    labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.ink),
                    side: BorderSide(color: _reason == item.code ? AppTheme.primaryColor : AppTheme.fieldBorder),
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: _isOther ? 'Mô tả lý do (bắt buộc, từ $kReportOtherMinLength ký tự)' : 'Ghi chú (không bắt buộc)',
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _canSubmit
                    ? () => Navigator.pop<ReportInput>(context, (reason: _reason!, note: _note.text.trim()))
                    : null,
                child: const Text('Gửi báo cáo'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
