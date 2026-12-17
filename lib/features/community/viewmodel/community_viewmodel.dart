import 'dart:async';

import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/community/chat/data/chat_repository.dart';
import 'package:badminton_app/features/community/data/community_repository.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';

/// State + logic của màn Cộng đồng (R11.5): tổng tin chưa đọc hiện trên icon "Trò chuyện" (G18.E5), cập nhật theo
/// socket (tải lại có debounce 500ms). Tab đang chọn / nút tạo là việc của View. Không giữ context.
class CommunityViewModel extends SafeChangeNotifier {
  CommunityViewModel({
    required bool isLoggedIn,
    ChatRepository? chatRepository,
    CommunityRepository? communityRepository,
  })  : _isLoggedIn = isLoggedIn,
        _chat = chatRepository ?? const ChatRepository(),
        _community = communityRepository ?? const CommunityRepository() {
    for (final event in const ['chat:co-tin-moi', 'chat:da-doc', 'chat:phong-moi', 'chat:bi-xoa']) {
      _subscriptions.add(SocketService.instance.on(event).listen((_) => _scheduleUnreadReload()));
    }
    if (_isLoggedIn) reloadUnread();
  }

  final ChatRepository _chat;
  final CommunityRepository _community;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Timer? _unreadDebounce;
  bool _isLoggedIn;
  int _totalUnread = 0;

  /// Tổng tin chưa đọc của mọi phòng.
  int get totalUnread => _totalUnread;

  /// Có token đăng nhập hay chưa (tạo bài / tạo nhóm cần tài khoản).
  bool get hasToken => _community.hasToken;

  /// View báo trạng thái đăng nhập đổi: vừa đăng nhập → tải số chưa đọc; đăng xuất → về 0.
  void setLoggedIn(bool value) {
    final was = _isLoggedIn;
    _isLoggedIn = value;
    if (value && !was) {
      reloadUnread();
    } else if (!value && _totalUnread != 0) {
      _totalUnread = 0;
      safeNotify();
    }
  }

  void _scheduleUnreadReload() {
    _unreadDebounce?.cancel();
    _unreadDebounce = Timer(const Duration(milliseconds: 500), reloadUnread);
  }

  /// Tải lại tổng tin chưa đọc (lỗi mạng bỏ qua, giữ số cũ).
  Future<void> reloadUnread() async {
    if (isDisposed || !_isLoggedIn || !_community.hasToken) return;
    try {
      final rooms = await _chat.fetchMyChats();
      if (isDisposed) return;
      _totalUnread = rooms.fold<int>(0, (sum, r) => sum + communityInt(r['soTinChuaDoc']));
      safeNotify();
    } catch (_) {}
  }

  @override
  void dispose() {
    _unreadDebounce?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    super.dispose();
  }
}
