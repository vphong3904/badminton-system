import 'package:flutter/widgets.dart';

import 'package:badminton_app/shared/favorite_source.dart';
import 'package:badminton_app/shared/network_error.dart';

/// Bật/tắt yêu thích và tự hiện phản hồi: lỗi kết nối → thẻ thông báo + banner đỏ đáy
/// (Q16: không thực hiện, giao diện đã hoàn tác); lỗi khác → SnackBar.
Future<void> toggleFavoriteWithFeedback(BuildContext context, String id) {
  return FavoriteSource.current.toggle(id, (error) {
    if (!context.mounted) return;
    handleNetworkError(
      context,
      error,
      onRetry: () => toggleFavoriteWithFeedback(context, id),
    );
  });
}
