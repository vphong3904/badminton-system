import 'package:badminton_app/shared/square_buttons.dart';
import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/venue/viewmodel/review_form_viewmodel.dart';
import 'package:badminton_app/shared/network_error.dart';

/// Bảng viết đánh giá (1–5 sao + bình luận ≤ 1000 ký tự) cho 1 đơn đã hoàn thành.
/// Trả về true nếu gửi thành công (hoặc đơn đã được đánh giá từ trước) → nơi gọi
/// nên tải lại danh sách. Backend: BE-05a (`POST /khach/dat-san/:maDatSan/danh-gia`).
///
/// Sửa đánh giá: truyền [editing] = true cùng [initialStars]/[initialContent]; khi đó gọi
/// `PATCH /khach/dat-san/:maDatSan/danh-gia` với [bookingId] là buổi đang giữ đánh giá.
Future<bool> showReviewSheet(
  BuildContext context, {
  required int bookingId,
  required int venueId,
  required String venueName,
  bool editing = false,
  int initialStars = 0,
  String? initialContent,
}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    // Vuốt xuống đóng form bằng pop cứng, không chặn được khi đang gửi.
    enableDrag: false,
    backgroundColor: Colors.white,
    builder: (sheetContext) => squareButtons(sheetContext, _ReviewForm(
      bookingId: bookingId,
      venueId: venueId,
      venueName: venueName,
      editing: editing,
      initialStars: initialStars,
      initialContent: initialContent,
    )),
  );
  return ok == true;
}

class _ReviewForm extends StatefulWidget {
  final int bookingId;
  final int venueId;
  final String venueName;
  final bool editing;
  final int initialStars;
  final String? initialContent;

  const _ReviewForm({
    required this.bookingId,
    required this.venueId,
    required this.venueName,
    this.editing = false,
    this.initialStars = 0,
    this.initialContent,
  });

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialContent ?? '');

  /// Số sao, đang gửi, lỗi, đã bị khoá — xem `ReviewFormViewModel`.
  late final ReviewFormViewModel _vm = ReviewFormViewModel(
    bookingId: widget.bookingId,
    venueId: widget.venueId,
    editing: widget.editing,
    initialStars: widget.initialStars,
  );

  @override
  void dispose() {
    _vm.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final result = await _vm.submit(_controller.text);
    if (!mounted) return;
    switch (result.status) {
      case ReviewSubmitStatus.sent:
        Navigator.pop(context, true);
      case ReviewSubmitStatus.connectionError:
        // Giữ nguyên số sao + bình luận đang nhập; Thử lại gửi lại đúng nội dung.
        handleNetworkError(context, result.error!, onRetry: _send);
      case ReviewSubmitStatus.failed:
      case ReviewSubmitStatus.ignored:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _buildForm(),
    );
  }

  Widget _buildForm() {
    final sending = _vm.sending;
    // Đang gửi: chặn Back và chạm ra ngoài để không mất kết quả gửi.
    return PopScope(
      canPop: !sending,
      child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.editing ? 'Sửa đánh giá' : 'Đánh giá sân',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: sending ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              widget.venueName,
              style: const TextStyle(color: AppTheme.hintGrey),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    onPressed: sending ? null : () => _vm.setStars(i),
                    iconSize: 38,
                    icon: Icon(
                      i <= _vm.stars ? Icons.star_rounded : Icons.star_outline_rounded,
                      color: i <= _vm.stars ? AppTheme.star : AppTheme.mintLine,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              enabled: !sending,
              maxLines: 4,
              maxLength: 1000,
              decoration: InputDecoration(
                hintText: 'Chia sẻ trải nghiệm của bạn (không bắt buộc)',
                filled: true,
                fillColor: AppTheme.backgroundColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            if (_vm.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Text(
                  _vm.error!,
                  style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton(
                onPressed: sending
                    ? null
                    : (_vm.alreadyReviewed
                          ? () => Navigator.pop(context, true)
                          : _send),
                child: sending
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(_vm.alreadyReviewed ? 'Đóng' : (widget.editing ? 'Lưu thay đổi' : 'Gửi đánh giá')),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}
