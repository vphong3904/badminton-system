import 'dart:async';

import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/shared/app_snack.dart';

/// Banner đỏ **cố định đáy** chỉ có tiêu đề lỗi kết nối (G11.I8, NGHIEP_VU_G11 §13), cùng kiểu với
/// [StatusBanner]: nền đỏ, chữ trắng đậm, **không bấm được**.
///
/// Theo Q13 banner đi cùng thẻ thông báo và mất khi thẻ mất (tải lại thành công hoặc rời màn) —
/// không có chế độ "tự ẩn sau vài giây". Đặt làm `bottomNavigationBar` hoặc ngay trên thanh đáy của màn.
class NetworkErrorBanner extends StatelessWidget {
  /// Tiêu đề lỗi: [NetworkErrorMessages.offlineTitle] hoặc [NetworkErrorMessages.serverTitle].
  final String title;

  /// Chừa vùng an toàn của hệ thống phía dưới (tắt khi banner nằm trên một thanh đáy khác đã chừa rồi).
  final bool safeArea;

  const NetworkErrorBanner({super.key, required this.title, this.safeArea = true});

  factory NetworkErrorBanner.fromError(ApiException error, {bool safeArea = true}) =>
      NetworkErrorBanner(
        title: error.networkTitle ?? error.message,
        safeArea: safeArea,
      );

  @override
  Widget build(BuildContext context) {
    final row = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.cancel_outlined, color: Colors.white, size: 22),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
    return Material(
      color: AppTheme.danger,
      child: IgnorePointer(
        child: safeArea ? SafeArea(top: false, child: row) : row,
      ),
    );
  }
}

/// Thẻ thông báo lỗi kết nối gọn trong danh sách (G11.I8): icon + tiêu đề + mô tả, kèm nút **Thử lại**
/// bên dưới khi [showRetry] (Q15: Lịch đặt có cả hai loại; Trang chủ/Cộng đồng chỉ lỗi máy chủ — lỗi mất
/// internet thì kéo xuống để thử lại).
class NetworkErrorNotice extends StatelessWidget {
  final NetworkErrorKind kind;
  final bool showRetry;
  final VoidCallback? onRetry;

  /// Bỏ khung/nền (dùng khi thẻ nằm sẵn trong một khung khác như hộp thoại).
  final bool plain;

  const NetworkErrorNotice({
    super.key,
    required this.kind,
    this.showRetry = false,
    this.onRetry,
    this.plain = false,
  });

  /// Lấy loại lỗi từ [ApiException]; null nếu đó không phải lỗi kết nối.
  static NetworkErrorNotice? fromError(
    ApiException? error, {
    bool? showRetry,
    VoidCallback? onRetry,
  }) {
    final kind = error?.networkKind;
    if (kind == null) return null;
    return NetworkErrorNotice(
      kind: kind,
      // Mặc định theo Q15: lỗi máy chủ luôn có Thử lại; mất internet thì không.
      showRetry: showRetry ?? kind == NetworkErrorKind.server,
      onRetry: onRetry,
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          kind == NetworkErrorKind.offline ? Icons.wifi_off_rounded : Icons.cloud_off_rounded,
          size: 40,
          color: AppTheme.hintGrey,
        ),
        const SizedBox(height: 10),
        Text(
          NetworkErrorMessages.title(kind),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          NetworkErrorMessages.description(kind),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13.5, height: 1.4, color: AppTheme.hintGrey),
        ),
        if (showRetry && onRetry != null) ...[
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Thử lại'),
          ),
        ],
      ],
    );
    if (plain) return content;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.mintLine),
      ),
      child: content,
    );
  }
}

/// Khung màn danh sách: khi [kind] khác null thì gắn banner đỏ **cố định đáy** dưới [child]
/// (G11.I11, Q13: banner đi cùng thẻ thông báo, không tự ẩn; mất khi tải lại thành công hoặc rời màn).
/// Phải đặt ở chỗ có chiều cao xác định (vd trong `Expanded`).
class NetworkErrorFrame extends StatelessWidget {
  final NetworkErrorKind? kind;
  final Widget child;

  const NetworkErrorFrame({super.key, required this.kind, required this.child});

  @override
  Widget build(BuildContext context) {
    final current = kind;
    if (current == null) return child;
    return Column(
      children: [
        Expanded(child: child),
        NetworkErrorBanner(title: NetworkErrorMessages.title(current), safeArea: false),
      ],
    );
  }
}

/// Màn lỗi kết nối khi danh sách **chưa có dữ liệu**: thẻ thông báo nằm trong danh sách kéo xuống được
/// (`RefreshIndicator`). Thử lại chỉ hiện với lỗi máy chủ (Q15) — mất internet thì kéo xuống để thử lại.
class NetworkErrorScroll extends StatelessWidget {
  final NetworkErrorKind kind;
  final Future<void> Function() onRefresh;

  const NetworkErrorScroll({super.key, required this.kind, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 40),
        children: [
          NetworkErrorNotice(
            kind: kind,
            showRetry: kind == NetworkErrorKind.server,
            onRetry: () => onRefresh(),
          ),
        ],
      ),
    );
  }
}

/// Dòng nhỏ "Dữ liệu lưu lúc HH:mm dd/MM" ở màn đang dùng bản lưu (NGHIEP_VU_G11 §12).
class SavedAtNote extends StatelessWidget {
  final String label;
  const SavedAtNote(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.history_toggle_off, size: 14, color: AppTheme.hintGrey),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: AppTheme.hintGrey),
            ),
          ),
        ],
      ),
    );
  }
}

OverlayEntry? _actionErrorEntry;
NetworkErrorKind? _actionErrorKind;
Timer? _actionErrorTimer;

/// Gỡ thẻ + banner lỗi của nút hành động đang hiện (nếu có).
void dismissNetworkError() {
  _actionErrorTimer?.cancel();
  _actionErrorTimer = null;
  _actionErrorEntry?.remove();
  _actionErrorEntry = null;
  _actionErrorKind = null;
}

/// Gắn `entry` làm banner duy nhất đang hiện, tự gỡ sau [kBannerDuration] (3 giây) hoặc khi rời màn.
/// Luôn chỉ có **một** banner lỗi kết nối trên màn hình: gọi lại khi cùng loại lỗi đang hiện thì giữ
/// nguyên banner cũ (không chồng thêm, không kéo dài thời gian); khác loại thì thay bằng banner mới.
void _showSingleErrorEntry(
  BuildContext context,
  NetworkErrorKind kind,
  Duration duration,
  OverlayEntry Function() build,
) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  if (_actionErrorEntry != null && _actionErrorKind == kind) return;
  dismissNetworkError();

  final entry = build();
  _actionErrorEntry = entry;
  _actionErrorKind = kind;
  overlay.insert(entry);

  void remove() {
    if (identical(_actionErrorEntry, entry)) dismissNetworkError();
  }

  _actionErrorTimer = Timer(duration, remove);
  // Rời màn (Back/pop) thì banner mất theo.
  ModalRoute.of(context)?.popped.then((_) => remove());
}

/// Xử lý lỗi của **nút hành động** cần mạng (Đặt lịch, Tham gia, Yêu thích, Gửi ảnh...) — G11.I8(c), I12.
///
/// - Lỗi kết nối (`offline`/`server`): hiện thẻ thông báo (tiêu đề + mô tả, nút **Thử lại** nếu có [onRetry],
///   nút Đóng) kèm banner đỏ đáy; không chặn thao tác khác; dữ liệu đang nhập của màn gọi giữ nguyên.
///   Chỉ có 1 banner tại một thời điểm và tự ẩn sau [kBannerDuration] (3 giây) — bấm spam không chồng banner.
/// - Lỗi nghiệp vụ: giữ nguyên cách cũ, hiện SnackBar (3 giây, chỉ 1 cái) với [ApiException.message].
///
/// Trả về `true` nếu là lỗi kết nối (đã xử lý bằng thẻ + banner).
bool handleNetworkError(
  BuildContext context,
  Object error, {
  VoidCallback? onRetry,
}) {
  if (error is! ApiException || !error.isConnectionError) {
    final text = error is ApiException ? error.message : 'Có lỗi xảy ra. Vui lòng thử lại.';
    ScaffoldMessenger.maybeOf(context)?.showSingleSnackBar(
      SnackBar(duration: kBannerDuration, content: Text(text)),
    );
    return false;
  }

  final kind = error.networkKind!;
  _showSingleErrorEntry(
    context,
    kind,
    kBannerDuration,
    () => OverlayEntry(
      builder: (context) => Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Material(
          color: Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NetworkErrorNotice(
                      kind: kind,
                      plain: true,
                      showRetry: onRetry != null,
                      onRetry: () {
                        dismissNetworkError();
                        onRetry?.call();
                      },
                    ),
                    TextButton(
                      onPressed: dismissNetworkError,
                      child: const Text('Đóng'),
                    ),
                  ],
                ),
              ),
              NetworkErrorBanner(title: NetworkErrorMessages.title(kind)),
            ],
          ),
        ),
      ),
    ),
  );
  return true;
}

/// Lỗi kết nối của nút hành động ở màn **Thanh toán / Xác nhận đặt sân**: CHỈ hiện banner đỏ đáy với
/// tiêu đề lỗi (không thẻ thông báo, không nút Thử lại). Thao tác không được gửi đi và không được giữ lại;
/// khi có mạng khách tự làm lại từ đầu. Banner tự ẩn sau [duration] (mặc định 3 giây) hoặc khi rời màn;
/// chỉ 1 banner tại một thời điểm (bấm spam không chồng banner).
///
/// Trả về `true` nếu là lỗi kết nối (đã hiện banner); lỗi nghiệp vụ trả `false` để màn tự xử lý.
bool showNetworkErrorBanner(
  BuildContext context,
  Object error, {
  Duration duration = kBannerDuration,
}) {
  if (error is! ApiException || !error.isConnectionError) return false;

  final kind = error.networkKind!;
  final title = NetworkErrorMessages.title(kind);
  _showSingleErrorEntry(
    context,
    kind,
    duration,
    () => OverlayEntry(
      builder: (context) => Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: NetworkErrorBanner(title: title),
      ),
    ),
  );
  return true;
}
