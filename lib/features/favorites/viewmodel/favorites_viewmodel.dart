import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/realtime_reloader.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/features/favorites/data/favorites_repository.dart';
import 'package:badminton_app/shared/favorite_source.dart';

/// Danh sách sân yêu thích. Dùng chung cho trang chủ, danh sách tìm kiếm, chi tiết sân và
/// màn hình "Sân yêu thích" (các feature khác truy cập qua [FavoriteSource]).
///
/// **Chưa đăng nhập**: vẫn thả tim được, danh sách lưu ngay trên máy (Repository).
/// **Đăng nhập xong**: [load] tự gộp sân yêu thích cũ (trên tài khoản) và mới (đã thả lúc chưa
/// đăng nhập) — sân mới được gửi lên tài khoản bằng `POST /khach/yeu-thich` (idempotent).
/// Sân nào chưa gửi được (mất mạng...) vẫn giữ trên máy và thử lại ở lần [load] sau.
///
/// G11.I6: mỗi lần tải thành công ghi bản lưu (id + tải ngầm chi tiết tối đa
/// `VenueOfflineStore.maxFavorites` sân); lỗi mạng thì nạp bản lưu thay vì giữ nguyên.
///
/// ViewModel không dùng `BuildContext`: hộp thoại/SnackBar do View hiện
/// (xem `toggleFavoriteWithFeedback` trong `shared/favorite_feedback.dart`).
class FavoritesViewModel extends ChangeNotifier implements FavoriteSource {
  FavoritesViewModel(this._repo);

  final FavoritesRepository _repo;

  static FavoritesViewModel? _instance;

  /// Instance dùng chung. Gọi [setup] trong `main()` trước `runApp`.
  static FavoritesViewModel get instance =>
      _instance ?? (throw StateError('Chưa gọi FavoritesViewModel.setup() trong main().'));

  /// Tạo instance dùng chung và đăng ký làm [FavoriteSource] cho các feature khác.
  static void setup(FavoritesRepository repository) {
    final viewModel = FavoritesViewModel(repository);
    _instance = viewModel;
    FavoriteSource.register(viewModel);
  }

  final Set<String> _ids = <String>{};

  /// Có giá trị khi danh sách đang hiển thị là **bản lưu trên máy** ("Dữ liệu lưu lúc …").
  String? _savedAtLabel;

  /// Lỗi kết nối của lần tải gần nhất (null nếu lần đó thành công).
  NetworkErrorKind? _loadErrorKind;

  bool _prefetching = false;

  /// Lần [load] đang chạy (gọi chồng nhau thì dùng chung, tránh gộp/gửi trùng).
  Future<void>? _loading;

  Set<String> get ids => Set.unmodifiable(_ids);

  @override
  int get count => _ids.length;

  @override
  bool isFavorite(String id) => _ids.contains(id);

  String? get savedAtLabel => _savedAtLabel;
  NetworkErrorKind? get loadErrorKind => _loadErrorKind;

  /// Gọi 1 lần trước `runApp` (sau khi khôi phục phiên): chưa đăng nhập thì nạp sân yêu thích đã lưu trên máy.
  Future<void> init() async {
    if (_repo.isSignedIn) return;
    await _showGuestIds();
  }

  Future<void> _showGuestIds() async {
    final saved = await _repo.readGuestIds();
    // Trong lúc đọc đã đăng nhập thì không ghi đè danh sách của tài khoản.
    if (_repo.isSignedIn) return;
    _ids
      ..clear()
      ..addAll(saved);
    notifyListeners();
  }

  /// Tải danh sách yêu thích từ máy chủ (sau khi đăng nhập) và gộp với sân đã thả tim lúc chưa đăng nhập.
  Future<void> load() {
    if (!_repo.isSignedIn) return Future<void>.value();
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    final userId = _repo.currentUserId;
    final savedBefore = userId == null ? const <String>[] : await _repo.loadSavedIds(userId);
    final guestIds = await _repo.readGuestIds();
    try {
      final serverIds = await _repo.fetchServerIds(hasSaved: savedBefore.isNotEmpty);
      // Đăng xuất / đổi tài khoản trong lúc tải: bỏ kết quả, không ghi đè danh sách.
      if (!_repo.isSameSession(userId)) return;

      final result = await _repo.syncGuestIds(userId, guestIds, serverIds);
      // Bản lưu của khách chỉ còn phần chưa gửi được.
      await _repo.writeGuestIds(result.pending);
      if (!_repo.isSameSession(userId)) return;

      final merged = <String>{...serverIds, ...result.synced};
      _ids
        ..clear()
        ..addAll(merged)
        ..addAll(result.pending);
      _savedAtLabel = null;
      _loadErrorKind = null;
      notifyListeners();
      if (userId != null) {
        await _repo.saveIds(userId, merged);
        _prefetchDetails(userId);
      }
    } on ApiException catch (error) {
      if (!error.isConnectionError) return; // lỗi khác: giữ nguyên danh sách hiện có
      _loadErrorKind = error.networkKind;
      // Lỗi mạng: nạp bản lưu (chỉ khi chưa có danh sách mới hơn trong bộ nhớ).
      if (_ids.isEmpty && userId != null && savedBefore.isNotEmpty) {
        _ids.addAll(savedBefore);
        _savedAtLabel = await _repo.savedAtLabel(userId);
      }
      // Sân đã thả lúc chưa đăng nhập vẫn hiện, sẽ gửi lên tài khoản ở lần tải sau.
      _ids.addAll(guestIds);
      notifyListeners();
    } catch (_) {
      // Giữ nguyên danh sách hiện có nếu tải lỗi.
    }
  }

  /// Tải ngầm chi tiết từng sân yêu thích để xem offline.
  Future<void> _prefetchDetails(int userId) async {
    if (_prefetching) return;
    _prefetching = true;
    try {
      await _repo.prefetchDetails(userId, _ids.toList());
    } finally {
      _prefetching = false;
    }
  }

  /// Xóa dữ liệu của tài khoản (khi đăng xuất / hết phiên). Bản lưu của tài khoản do `AuthRepository.signOut` xóa.
  /// Sau đó về chế độ khách: chỉ hiện sân yêu thích lưu riêng trên máy (nếu còn phần chưa gửi được).
  RealtimeReloader? _reloader;

  /// Bật nghe realtime (gọi một lần khi `AppShell` dựng): tim đổi ở thiết bị khác / chủ sân đổi cơ sở
  /// (`du-lieu:doi`: `yeu-thich`, `co-so`) → tải lại khi đang đăng nhập.
  void startRealtime() {
    _reloader ??= RealtimeReloader(
      loai: const ['yeu-thich', 'co-so'],
      onChange: () {
        if (CurrentSession.isLoggedIn) load();
      },
    );
  }

  void stopRealtime() {
    _reloader?.dispose();
    _reloader = null;
  }

  void clear() {
    _ids.clear();
    _savedAtLabel = null;
    _loadErrorKind = null;
    notifyListeners();
    unawaited(_showGuestIds());
  }

  /// Bật/tắt yêu thích và lưu lên máy chủ. [onError] nhận lỗi (thường là [ApiException]).
  ///
  /// Chưa đăng nhập: chỉ lưu trên máy (không cần đăng nhập); đăng nhập xong [load] tự đồng bộ lên tài khoản.
  @override
  Future<void> toggle(String id, [ValueChanged<Object>? onError]) async {
    final nowFavorite = !_ids.contains(id);
    if (nowFavorite) {
      _ids.add(id);
    } else {
      _ids.remove(id);
    }
    notifyListeners();

    if (!_repo.isSignedIn) {
      await _repo.writeGuestIds(_ids);
      return;
    }

    final venueId = int.tryParse(id);
    if (venueId == null) return; // sân mẫu, không có trên máy chủ

    try {
      await _repo.setRemote(venueId, add: nowFavorite);
      // Thành công: cập nhật bản lưu yêu thích (id + tải ngầm chi tiết sân mới thêm).
      final userId = _repo.currentUserId;
      if (userId != null) {
        await _repo.saveIds(userId, _ids);
        if (nowFavorite) _prefetchDetails(userId);
      }
    } catch (error) {
      // Lưu thất bại: hoàn tác trên giao diện.
      if (nowFavorite) {
        _ids.remove(id);
      } else {
        _ids.add(id);
      }
      notifyListeners();
      onError?.call(error);
    }
  }
}
