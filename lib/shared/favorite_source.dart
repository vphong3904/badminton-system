import 'package:flutter/foundation.dart';

/// Nguồn trạng thái "sân yêu thích" dùng chung cho nhiều màn (trang chủ, tìm kiếm, chi tiết sân,
/// tài khoản). Là giao diện thuần: feature `favorites` cài đặt ([FavoritesViewModel]) và đăng ký ở
/// `main()`, các feature khác chỉ biết giao diện này nên không phải import feature `favorites`.
abstract class FavoriteSource implements Listenable {
  static FavoriteSource? _current;

  /// Nguồn đang dùng. Gọi [register] trong `main()` trước `runApp`.
  static FavoriteSource get current =>
      _current ??
      (throw StateError('FavoriteSource chưa được đăng ký. Gọi FavoritesViewModel.setup() trong main().'));

  static void register(FavoriteSource source) => _current = source;

  bool isFavorite(String id);

  /// Số sân đang yêu thích.
  int get count;

  /// Bật/tắt yêu thích. [onError] nhận lỗi (thường là `ApiException`) khi lưu thất bại.
  Future<void> toggle(String id, [ValueChanged<Object>? onError]);
}
