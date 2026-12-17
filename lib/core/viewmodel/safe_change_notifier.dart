import 'package:flutter/foundation.dart';

/// `ChangeNotifier` an toàn cho ViewModel có tải bất đồng bộ: sau `dispose()` mọi lần
/// [safeNotify] bị bỏ qua (thay cho kiểm `mounted` của `State`).
abstract class SafeChangeNotifier extends ChangeNotifier {
  bool _disposed = false;

  /// ViewModel đã bị huỷ (màn đã đóng): kết quả tải về muộn phải bỏ.
  bool get isDisposed => _disposed;

  void safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
