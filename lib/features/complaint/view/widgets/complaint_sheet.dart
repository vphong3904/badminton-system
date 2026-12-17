import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/complaint/model/complaint_model.dart';
import 'package:badminton_app/features/complaint/viewmodel/complaint_viewmodel.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/network_error.dart';
import 'package:badminton_app/shared/square_buttons.dart';

/// Form khiếu nại DUY NHẤT của cả app (thanh toán, lịch đặt, đơn đã hủy, khoản hoàn...).
/// Khách BẮT BUỘC chọn một lý do ([ComplaintCategory]) — lý do cũng là phân loại khiếu nại; ô mô tả bên dưới chỉ BẮT BUỘC (≥ 5 ký tự) khi chọn "Lý do khác".
/// Trả về true nếu gửi thành công (hoặc đơn đã khiếu nại từ trước) để nơi gọi tải lại danh sách đơn.
/// Gửi xong sẽ tự hiện thông báo thành công. Admin là người đọc và xử lý khiếu nại.
Future<bool> showComplaintSheet(
  BuildContext context, {
  required int bookingId,
  required String venueName,
  bool atCancel = false,
}) async {
  final result = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Vuốt xuống đóng form bằng pop cứng, không chặn được khi đang gửi.
    enableDrag: false,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => squareButtons(sheetContext, _ComplaintForm(
      bookingId: bookingId,
      venueName: venueName,
      atCancel: atCancel,
    )),
  );
  if (result == null) return false;
  if (result == _sentOk && context.mounted) {
    await showSuccessBox(
      context,
      title: 'Đã gửi khiếu nại',
      message: 'Quản trị viên sẽ xem xét và phản hồi bạn trong mục Thông báo. '
          'Bạn không cần gửi thêm, mỗi đơn chỉ có một khiếu nại cho mỗi vấn đề.',
    );
  }
  return true;
}

const String _sentOk = 'ok';
const String _sentBefore = 'before';

class _ComplaintForm extends StatefulWidget {
  final int bookingId;
  final String venueName;
  final bool atCancel;

  const _ComplaintForm({
    required this.bookingId,
    required this.venueName,
    required this.atCancel,
  });

  @override
  State<_ComplaintForm> createState() => _ComplaintFormState();
}

class _ComplaintFormState extends State<_ComplaintForm> {
  final _controller = TextEditingController();
  late final ComplaintViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = ComplaintViewModel();
  }

  @override
  void dispose() {
    _vm.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final result = await _vm.submit(
      bookingId: widget.bookingId,
      description: _controller.text,
      atCancel: widget.atCancel,
    );
    if (!mounted) return;
    switch (result.status) {
      case ComplaintSubmitStatus.sent:
        Navigator.pop(context, _sentOk);
      case ComplaintSubmitStatus.connectionError:
        handleNetworkError(context, result.error!, onRetry: _send);
      case ComplaintSubmitStatus.invalid:
      case ComplaintSubmitStatus.failed:
        break; // lỗi đã nằm trong ViewModel, form tự hiện
    }
  }

  Widget _reasonTile(ComplaintCategory category) {
    final selected = _vm.selected == category;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _vm.locked ? null : () => _vm.select(category),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? AppTheme.warningSoft : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? AppTheme.warning
                  : (_vm.reasonError != null ? AppTheme.danger.withValues(alpha: 0.6) : AppTheme.mintLine),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                size: 20,
                color: selected ? AppTheme.warning : AppTheme.hintGrey,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  category.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: AppTheme.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorLine(String text, {EdgeInsets padding = const EdgeInsets.only(bottom: 6)}) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, size: 16, color: AppTheme.danger),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: const TextStyle(color: AppTheme.danger, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(color: AppTheme.warningSoft, shape: BoxShape.circle),
          child: const Icon(Icons.report_problem_outlined, color: AppTheme.warning, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Khiếu nại',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.ink),
              ),
              Text(
                widget.venueName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppTheme.hintGrey, fontSize: 13),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Đóng',
          onPressed: _vm.sending ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }

  Widget _notice() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppTheme.mintSoft, borderRadius: BorderRadius.circular(12)),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, size: 18, color: AppTheme.primaryColor),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Quản trị viên sẽ xem xét và báo kết quả cho bạn trong mục Thông báo. '
              'Mỗi đơn chỉ gửi được một khiếu nại cho mỗi vấn đề.',
              style: TextStyle(fontSize: 12.5, height: 1.4, color: AppTheme.ink),
            ),
          ),
        ],
      ),
    );
  }

  Widget _submitButton() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton(
        onPressed: _vm.sending
            ? null
            : (_vm.alreadySent ? () => Navigator.pop(context, _sentBefore) : _send),
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: _vm.sending
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
              )
            : Text(
                _vm.alreadySent ? 'Đóng' : 'Gửi khiếu nại',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        // Đang gửi: chặn Back và chạm ra ngoài để không mất kết quả gửi.
        return PopScope(
          canPop: !_vm.sending,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 10, 20, MediaQuery.of(context).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: AppTheme.mintLine, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _header(),
                  const SizedBox(height: 12),
                  _notice(),
                  const SizedBox(height: 14),
                  const Text.rich(
                    TextSpan(
                      text: 'Chọn lý do khiếu nại ',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.ink),
                      children: [TextSpan(text: '*', style: TextStyle(color: AppTheme.danger))],
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final category in ComplaintCategory.values) _reasonTile(category),
                  if (_vm.reasonError != null) _errorLine(_vm.reasonError!),
                  const SizedBox(height: 6),
                  Text.rich(
                    TextSpan(
                      text: 'Mô tả vấn đề',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.ink),
                      children: [
                        if (_vm.selected == ComplaintCategory.other)
                          const TextSpan(text: ' *', style: TextStyle(color: AppTheme.danger)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _controller,
                    enabled: !_vm.locked,
                    onChanged: (_) => _vm.clearDescriptionError(),
                    maxLines: 4,
                    maxLength: ComplaintViewModel.maxLength,
                    decoration: InputDecoration(
                      hintText: 'Mô tả vài dòng về vấn đề bạn gặp phải để quản trị viên hỗ trợ nhanh hơn...',
                      hintStyle: const TextStyle(fontSize: 13.5, color: AppTheme.hintGrey),
                      errorText: _vm.descError,
                      filled: true,
                      fillColor: AppTheme.backgroundColor,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  if (_vm.error != null) _errorLine(_vm.error!, padding: const EdgeInsets.only(top: 2, bottom: 6)),
                  const SizedBox(height: 8),
                  _submitButton(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
