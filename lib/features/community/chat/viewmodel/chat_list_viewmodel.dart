import 'dart:async';

import 'package:badminton_app/core/network/api_client.dart' show ApiException, NetworkErrorKind;
import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/community/chat/data/chat_repository.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';

/// State + logic của màn "Trò chuyện" (danh sách phòng): tải, badge chưa đọc cập nhật tức thì theo socket
/// (G18.E3 / G18.A4), tải ngầm có debounce 500ms. Không giữ context.
class ChatListViewModel extends SafeChangeNotifier {
  ChatListViewModel({ChatRepository? repository}) : _repo = repository ?? const ChatRepository() {
    final socket = SocketService.instance;
    _subscriptions.add(socket.on('chat:co-tin-moi').listen(_onNewChat));
    _subscriptions.add(socket.on('chat:da-doc').listen(_onRead));
    _subscriptions.add(socket.on('chat:phong-moi').listen((_) => _scheduleReload()));
    for (final event in const ['chat:bi-xoa', 'chat:tin-moi', 'chat:phong-doi']) {
      _subscriptions.add(socket.on(event).listen((_) => _scheduleReload()));
    }
    load();
  }

  final ChatRepository _repo;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Timer? _debounce;

  bool _loading = true;
  String? _error;

  /// Lỗi kết nối của lần tải gần nhất (G11.I11): thẻ lỗi + banner đỏ đáy (không lưu offline, Q14).
  NetworkErrorKind? _netKind;
  final List<Map<String, dynamic>> _rooms = [];

  /// Phòng đang mở (đang ở màn chat bên trên): tin mới của phòng này không tăng badge.
  int? _openRoomId;

  bool get loading => _loading;
  String? get error => _error;
  NetworkErrorKind? get netKind => _netKind;
  List<Map<String, dynamic>> get rooms => List.unmodifiable(_rooms);

  /// G18.E3: có tin mới ở một phòng → tăng badge ngay, đẩy phòng lên đầu, rồi đối chiếu số thật.
  void _onNewChat(dynamic raw) {
    if (raw is! Map || isDisposed) return;
    final roomId = communityInt(raw['maPhong']);
    final index = _rooms.indexWhere((r) => communityInt(r['maPhong']) == roomId);
    if (index < 0) {
      _scheduleReload(); // phòng chưa có trong danh sách
      return;
    }
    final room = Map<String, dynamic>.from(_rooms.removeAt(index));
    if (roomId != _openRoomId) {
      room['soTinChuaDoc'] = communityInt(room['soTinChuaDoc']) + 1;
    }
    final preview = communityStr(raw['noiDung']);
    if (preview.isNotEmpty) room['tinNhanCuoi'] = preview;
    _rooms.insert(0, room);
    safeNotify();
    _scheduleReload();
  }

  /// G18.A4: thiết bị khác (hoặc chính màn chat) đã đọc → đặt lại số của phòng.
  void _onRead(dynamic raw) {
    if (raw is! Map || isDisposed) return;
    final roomId = communityInt(raw['maPhong']);
    final index = _rooms.indexWhere((r) => communityInt(r['maPhong']) == roomId);
    if (index < 0) return;
    _rooms[index]['soTinChuaDoc'] = communityInt(raw['soTinChuaDoc']);
    safeNotify();
  }

  void _scheduleReload() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!isDisposed) load(silent: true);
    });
  }

  Future<void> load({bool silent = false}) async {
    if (!isDisposed && !silent) {
      _loading = true;
      _error = null;
      _netKind = null;
      safeNotify();
    }
    try {
      final rooms = await _repo.fetchMyChats();
      if (isDisposed) return;
      _rooms
        ..clear()
        ..addAll(rooms);
      _error = null;
      _netKind = null;
      safeNotify();
    } on ApiException catch (e) {
      if (!isDisposed && e.isConnectionError) {
        // Tải ngầm lỗi mà đang có danh sách thì bỏ qua.
        if (!(silent && _rooms.isNotEmpty)) {
          _netKind = e.networkKind;
          safeNotify();
        }
      } else if (!isDisposed && !silent) {
        _error = e.message;
        safeNotify();
      }
    } catch (_) {
      if (!isDisposed && !silent) {
        _error = 'Không thể tải danh sách trò chuyện.';
        safeNotify();
      }
    }
    if (!isDisposed) {
      _loading = false;
      safeNotify();
    }
  }

  /// Mở một phòng: nhớ phòng đang mở (không tăng badge) và đặt badge về 0 ngay.
  void openRoom(Map<String, dynamic> room) {
    _openRoomId = communityInt(room['maPhong']);
    room['soTinChuaDoc'] = 0;
    safeNotify();
  }

  /// Đã quay lại từ màn chat: bỏ nhớ phòng đang mở rồi tải ngầm để đối chiếu.
  void closeRoom() {
    _openRoomId = null;
    if (!isDisposed) load(silent: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    super.dispose();
  }
}
