import 'dart:async';
import 'dart:collection';

import 'package:badminton_app/core/network/api_client.dart' show ApiException, NetworkErrorKind;
import 'package:badminton_app/core/network/socket_service.dart';
import 'package:badminton_app/core/router/app_navigation.dart';
import 'package:badminton_app/core/session/current_session.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/features/community/chat/data/chat_repository.dart';
import 'package:badminton_app/features/community/chat/model/chat_message_model.dart';
import 'package:badminton_app/features/community/model/community_common_model.dart';

/// State + logic của màn Phòng chat (G8.10, G18): vào phòng socket, tải tin (đầu / cũ / bù khi nối lại), nhận tin
/// realtime, gửi tin (socket có ack, dự phòng REST, tin "đang gửi" tạm), đánh dấu đã đọc, trạng thái phòng
/// (chỉ xem / bị gỡ / mất quyền), thành viên + quản lý phòng (xóa thành viên, chuyển quyền, giải tán).
///
/// Không giữ context. Ô nhập, `ScrollController` và mọi toast / điều hướng / hộp xác nhận do View làm: ViewModel
/// phát [events] (toast, yêu cầu cuộn xuống, đóng màn) và trả kết quả có kiểu cho từng hành động.
class ChatViewModel extends SafeChangeNotifier {
  ChatViewModel({
    required this.roomId,
    required this.kind,
    required this.contentId,
    ChatRepository? repository,
  }) : _repo = repository ?? const ChatRepository() {
    final socket = SocketService.instance;
    _subscriptions.add(socket.on('chat:tin-moi').listen(_onMessage));
    _subscriptions.add(socket.on('chat:phong-doi').listen(_onRoomChanged));
    _subscriptions.add(socket.on('chat:thanh-vien-doi').listen((raw) {
      if (raw is Map && communityInt(raw['maPhong']) == roomId) loadRoomState();
    }));
    _subscriptions.add(socket.on('chat:bi-xoa').listen(_onRemoved));
    _subscriptions.add(socket.on('community:noi-dung-doi').listen(_onContentChanged));
    _subscriptions.add(socket.on(SocketService.eventReconnected).listen((_) => _catchUp()));
    _subscriptions.add(socket.on(SocketService.eventRoomRejected).listen((data) {
      if (data is Map && communityInt(data['maPhong']) == roomId) _handleRemoved();
    }));
    // G18.D1: dự phòng khi CurrentSession.current chưa sẵn — lấy mã người dùng từ sự kiện socket.
    _subscriptions.add(socket.on('ket-noi:san-sang').listen((raw) {
      if (_myId == null && raw is Map && !isDisposed) {
        final id = communityInt(raw['maNguoiDung']);
        if (id > 0) {
          _myId = id;
          safeNotify();
          loadRoomState(); // có mã người dùng rồi mới biết mình có phải chủ phòng
        }
      }
    }));
    AppNavigation.openChatRoomId = roomId; // G18.F1: đang mở phòng này → không hiện banner tin mới
    _init();
  }

  final int roomId;
  final String kind; // player_post | team
  final int contentId;
  final ChatRepository _repo;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final StreamController<ChatEvent> _events = StreamController<ChatEvent>.broadcast();
  Timer? _readTimer; // G18.E4: debounce đánh dấu đã đọc

  final List<Map<String, dynamic>> _messages = [];
  int? _myId;
  bool _loading = true;
  bool _sending = false;
  bool _loadingOlder = false;
  bool _readOnly = false;
  bool _removed = false;
  bool _isOwner = false;
  bool _disbanding = false;
  bool _showJump = false;
  int _memberCount = 0;
  String? _readOnlyReason;
  int _lastId = 0;

  /// Tin có mã lớn hơn mốc này là tin đến sau khi mở màn → được chạy hiệu ứng xuất hiện.
  int _animateAfterId = 0;
  String? _error;
  NetworkErrorKind? _netKind; // lỗi kết nối khi mở phòng (G11.I12)

  /// Sự kiện cho View: toast, cuộn xuống, đóng màn. Chỉ phát khi đang có người nghe (View đang mở).
  Stream<ChatEvent> get events => _events.stream;

  bool get isTeam => kind == 'team';
  UnmodifiableListView<Map<String, dynamic>> get messages => UnmodifiableListView(_messages);
  List<ChatRow> get rows => buildChatRows(_messages);
  int? get myId => _myId;
  bool get loading => _loading;
  bool get sending => _sending;
  bool get loadingOlder => _loadingOlder;
  bool get readOnly => _readOnly;
  bool get removed => _removed;
  bool get isOwner => _isOwner;
  bool get disbanding => _disbanding;
  bool get showJump => _showJump;
  int get memberCount => _memberCount;
  String? get readOnlyReason => _readOnlyReason;
  int get animateAfterId => _animateAfterId;
  String? get error => _error;
  NetworkErrorKind? get netKind => _netKind;

  /// Chủ phòng được hiện nút giải tán (phòng còn mở, chưa bị gỡ).
  bool get canDisband => _isOwner && !_readOnly && !_removed;

  /// Cuộn lên gần đầu thì tải thêm tin cũ.
  bool get canLoadOlder => !_loadingOlder && !_loading && _messages.isNotEmpty;

  void _emit(ChatEvent event) {
    if (!isDisposed && !_events.isClosed) _events.add(event);
  }

  void _toast(String text, ChatToastKind level) => _emit(ChatToast(text, level));

  // TẢI DỮ LIỆU

  Future<void> _init() async {
    // G18.D1: lấy từ phiên của CHÍNH tab/app này (SharedPreferences dùng chung nên không tin được).
    _myId = CurrentSession.current?.userId;
    final ack = await SocketService.instance.joinChat(roomId);
    if (ack['ok'] != true && !{'OFFLINE', 'TIMEOUT'}.contains(_ackCode(ack))) {
      _error = _ackMessage(ack);
    }
    await loadInitial();
    await loadRoomState();
  }

  String? _ackCode(Map<String, dynamic> ack) => ack['loi'] is Map ? communityStr((ack['loi'] as Map)['ma']) : null;

  String _ackMessage(Map<String, dynamic> ack) =>
      ack['loi'] is Map ? communityStr((ack['loi'] as Map)['thongBao']) : 'Không thể vào phòng chat.';

  /// Tải trang tin mới nhất (lần đầu, và nút Thử lại).
  Future<void> loadInitial() async {
    try {
      final items = await _repo.fetchMessages(roomId);
      if (isDisposed) return;
      _messages
        ..clear()
        ..addAll(items);
      _lastId = _messages.fold<int>(0, (m, e) => communityInt(e['maTin']) > m ? communityInt(e['maTin']) : m);
      _animateAfterId = _lastId;
      _loading = false;
      _error = null;
      _netKind = null;
      safeNotify();
      _markRead();
      _emit(const ChatScroll(jump: true));
    } on ApiException catch (e) {
      if (!isDisposed) {
        _netKind = e.isConnectionError ? e.networkKind : null;
        _error = e.message;
      }
    }
    if (!isDisposed) {
      _loading = false;
      safeNotify();
    }
  }

  /// Tải trang tin cũ hơn tin đầu danh sách. View đo vị trí cuộn trước khi gọi rồi bù lại khi [ChatLoadOlderResult.started]
  /// và không lỗi.
  Future<ChatLoadOlderResult> loadOlder() async {
    int? first; // mã tin nhỏ nhất đang có (bỏ tin tạm mã 0); không dùng `1 << 62` vì Flutter Web chỉ dịch bit 32-bit
    for (final m in _messages) {
      final id = communityInt(m['maTin']);
      if (id > 0 && (first == null || id < first)) first = id;
    }
    if (first == null || first <= 1) return const ChatLoadOlderResult(started: false);
    _loadingOlder = true;
    safeNotify();
    ApiException? error;
    try {
      final older = await _repo.fetchMessages(roomId, beforeId: first);
      if (isDisposed) return const ChatLoadOlderResult(started: true);
      for (final item in older) {
        if (!_messages.any((m) => communityInt(m['maTin']) == communityInt(item['maTin']))) {
          _messages.insert(0, item);
        }
      }
      safeNotify();
    } on ApiException catch (e) {
      error = e;
    }
    if (!isDisposed) {
      _loadingOlder = false;
      safeNotify();
    }
    return ChatLoadOlderResult(started: true, error: error);
  }

  /// Nối lại socket: bù các tin đã lỡ (hoặc tải lại từ đầu nếu chưa có tin / phòng đã bị gỡ).
  Future<void> _catchUp() async {
    if (_removed || _lastId <= 0) {
      await loadInitial();
      return;
    }
    try {
      final items = await _repo.fetchMessages(roomId, afterId: _lastId);
      if (isDisposed) return;
      for (final item in items) {
        _insert(item);
      }
      safeNotify();
      _emit(const ChatScroll());
    } on ApiException catch (e) {
      if (e.isForbidden || e.isNotFound) _handleRemoved();
    }
  }

  /// Tải danh sách thành viên để biết mình có phải chủ phòng, phòng còn mở không, số thành viên.
  Future<void> loadRoomState() async {
    try {
      final data = await _repo.fetchMembers(roomId);
      if (isDisposed) return;
      final memberList = (data['thanhVien'] as List? ?? const []).whereType<Map>().toList();
      _isOwner = memberList.any(
        (m) => communityInt(m['maNguoiDung']) == _myId && communityStr(m['vaiTro']) == 'owner',
      );
      _readOnly = communityStr(data['trangThaiPhong']) != 'open';
      _readOnlyReason = _readOnly ? 'Phòng chat đã chuyển sang chế độ chỉ xem.' : null;
      _memberCount = memberList.length;
      safeNotify();
    } on ApiException catch (e) {
      if (e.isForbidden || e.isNotFound) _handleRemoved();
    }
  }

  /// View báo đã cuộn xa đáy (hiện nút "xuống cuối") hay chưa.
  void setShowJump(bool value) {
    if (value == _showJump) return;
    _showJump = value;
    safeNotify();
  }

  // SỰ KIỆN REALTIME

  void _insert(Map<String, dynamic> item) {
    final id = communityInt(item['maTin']);
    if (id <= 0 || _messages.any((m) => communityInt(m['maTin']) == id)) return;
    // Socket broadcast không mang idTam; đối chiếu người gửi + nội dung để
    // loại placeholder nếu broadcast đến trước ack.
    final pendingIndex = _messages.indexWhere(
      (m) =>
          m['dangGui'] == true &&
          communityInt(m['maNguoiGui']) == communityInt(item['maNguoiGui']) &&
          communityStr(m['noiDung']) == communityStr(item['noiDung']),
    );
    if (pendingIndex >= 0) _messages.removeAt(pendingIndex);
    _messages.add(item);
    _messages.sort((a, b) => communityInt(a['maTin']).compareTo(communityInt(b['maTin'])));
    if (id > _lastId) _lastId = id;
  }

  /// G18.E4: báo server đã đọc đến tin mới nhất đang hiện (lỗi mạng bỏ qua, lần sau sẽ bù).
  Future<void> _markRead() async {
    if (_removed || isDisposed) return;
    try {
      await _repo.markChatRead(roomId, maTin: _lastId);
    } catch (_) {}
  }

  void _scheduleMarkRead() {
    _readTimer?.cancel();
    _readTimer = Timer(const Duration(milliseconds: 500), _markRead);
  }

  void _onMessage(dynamic raw) {
    if (raw is! Map) return;
    final item = raw.cast<String, dynamic>();
    if (communityInt(item['maPhong']) != roomId) return;
    if (isDisposed) return;
    // Đang đọc tin cũ thì không kéo người dùng xuống đáy; tin của mình luôn cuộn xuống.
    final follow = !_showJump || communityInt(item['maNguoiGui']) == _myId;
    _insert(item);
    safeNotify();
    _scheduleMarkRead();
    if (follow) _emit(const ChatScroll());
  }

  void _onRoomChanged(dynamic raw) {
    if (raw is! Map || communityInt(raw['maPhong']) != roomId || isDisposed || _removed) return;
    final status = communityStr(raw['trangThai']);
    if (raw['daGo'] == true || status == 'removed') {
      _toast('Nội dung đã bị gỡ.', ChatToastKind.warning);
      _handleRemoved();
      return;
    }
    if (status == 'readonly' && !isDisposed) {
      _readOnly = true;
      _readOnlyReason = communityStr(raw['lyDo']).isNotEmpty
          ? communityStr(raw['lyDo'])
          : 'Nội dung đã đóng. Phòng chat chỉ còn quyền xem.';
      safeNotify();
    }
    if (status == 'open' && !isDisposed) {
      _readOnly = false;
      _readOnlyReason = null;
      safeNotify();
    }
    loadRoomState();
  }

  void _onContentChanged(dynamic raw) {
    if (raw is! Map || isDisposed || _removed) return;
    final expected = isTeam ? 'team' : 'player_post';
    if (communityStr(raw['loaiDoiTuong']) == expected &&
        communityInt(raw['maDoiTuong']) == contentId &&
        communityStr(raw['trangThai']) == 'removed') {
      _toast('Nội dung đã bị gỡ.', ChatToastKind.warning);
      _handleRemoved();
    }
  }

  void _onRemoved(dynamic raw) {
    if (raw is Map && communityInt(raw['maPhong']) == roomId) _handleRemoved();
  }

  /// Mất quyền vào phòng (bị xóa khỏi nhóm, nhóm bị gỡ...): khóa ô nhập, báo rồi yêu cầu View đóng màn sau 0,5s.
  void _handleRemoved() {
    if (isDisposed || _removed) return;
    _removed = true;
    safeNotify();
    _toast('Bạn không còn quyền truy cập phòng chat này.', ChatToastKind.warning);
    Future<void>.delayed(const Duration(milliseconds: 500), () => _emit(const ChatClose()));
  }

  // GỬI TIN

  /// Gửi tin: kiểm đầu vào → thêm tin "đang gửi" tạm → [onAccepted] (View xóa ô nhập) → gửi qua socket có ack,
  /// dự phòng REST khi socket mất / ack timeout. Lỗi: bỏ tin tạm, View trả [ChatSendResult.content] vào ô nhập.
  Future<ChatSendResult> send(String text, {required void Function() onAccepted}) async {
    final content = text.trim();
    if (content.isEmpty || _sending || _readOnly || _removed) {
      return const ChatSendResult(ChatSendStatus.ignored);
    }
    if (content.length > 1000) {
      return const ChatSendResult(ChatSendStatus.invalid, message: 'Tin nhắn tối đa 1000 ký tự.');
    }
    final idTam = '${_myId ?? 0}-${DateTime.now().microsecondsSinceEpoch}';
    _sending = true;
    _messages.add({
      'maTin': 0,
      'maPhong': roomId,
      'maNguoiGui': _myId,
      'tenNguoiGui': CurrentSession.current?.fullName,
      'anhDaiDien': CurrentSession.current?.avatarUrl,
      'noiDung': content,
      'ngayTao': DateTime.now().toIso8601String(),
      'idTam': idTam,
      'dangGui': true,
    });
    safeNotify();
    onAccepted();
    _emit(const ChatScroll());
    ChatSendResult result;
    try {
      Map<String, dynamic>? sent;
      if (SocketService.instance.isConnected) {
        final ack = await SocketService.instance.emitWithAck('chat:gui', {
          'maPhong': roomId,
          'noiDung': content,
          'idTam': idTam,
        });
        if (ack['ok'] == true && ack['tinNhan'] is Map) {
          sent = (ack['tinNhan'] as Map).cast<String, dynamic>();
        } else if (_ackCode(ack) == 'RATE_LIMITED') {
          throw ApiException(_ackMessage(ack), code: 'RATE_LIMITED', statusCode: 429);
        }
      }
      // REST là dự phòng khi socket mất hoặc ack timeout/offline.
      sent ??= await _repo.sendMessageRest(roomId, content);
      if (!isDisposed) {
        _messages.removeWhere((m) => m['idTam'] == idTam);
        _insert(sent);
        safeNotify();
        _emit(const ChatScroll());
      }
      result = const ChatSendResult(ChatSendStatus.sent);
    } on ApiException catch (e) {
      if (!isDisposed) _messages.removeWhere((m) => m['idTam'] == idTam);
      result = ChatSendResult(ChatSendStatus.apiError, content: content, error: e);
    } catch (_) {
      if (!isDisposed) _messages.removeWhere((m) => m['idTam'] == idTam);
      result = ChatSendResult(ChatSendStatus.failed, content: content);
    }
    if (!isDisposed) {
      _sending = false;
      safeNotify();
    }
    return result;
  }

  // THÀNH VIÊN + GIẢI TÁN

  /// Tải danh sách thành viên cho hộp "Thành viên phòng".
  Future<ChatMembersResult> loadMembers() async {
    try {
      final data = await _repo.fetchMembers(roomId);
      final members = (data['thanhVien'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
      final me = members.where((m) => communityInt(m['maNguoiDung']) == _myId).firstOrNull;
      final viewerIsOwner = communityStr(me?['vaiTro']) == 'owner';
      return ChatMembersResult(
        members: members,
        viewerIsOwner: viewerIsOwner,
        canDisband: viewerIsOwner && !_readOnly && !_removed,
      );
    } on ApiException catch (e) {
      return ChatMembersResult(error: e);
    }
  }

  /// Chủ phòng xóa thành viên hoặc ([transfer] + đội nhóm) chuyển quyền trưởng nhóm. [onSuccess] (View hiện toast)
  /// chạy trước lúc tải lại trạng thái phòng.
  Future<ChatActionResult> manageMember(int userId, {required bool transfer, void Function()? onSuccess}) async {
    try {
      if (transfer && isTeam) {
        await _repo.transferTeam(contentId, userId);
      } else if (isTeam) {
        await _repo.removeTeamMember(contentId, userId);
      } else {
        await _repo.removePostMember(contentId, userId);
      }
      onSuccess?.call();
      await loadRoomState();
      return const ChatActionResult(ChatActionStatus.ok);
    } on ApiException catch (e) {
      return ChatActionResult(ChatActionStatus.apiError, error: e);
    }
  }

  /// Chủ phòng giải tán. Nhóm (team) → `POST /khach/doi-nhom/:id/giai-tan` (xóa vĩnh viễn tin nhắn); bài tìm người →
  /// `POST /khach/tim-nguoi/:id/huy` (phòng chuyển chỉ xem). Thành công: đánh dấu bị gỡ để chặn các sự kiện socket
  /// `chat:phong-doi` đến sau hiện thêm thông báo, gọi [onSuccess] (toast); View tự đóng màn.
  Future<ChatActionResult> disband({void Function()? onSuccess}) async {
    if (_disbanding || _removed || !_isOwner) return const ChatActionResult(ChatActionStatus.ignored);
    _disbanding = true;
    safeNotify();
    ChatActionResult result;
    try {
      if (isTeam) {
        await _repo.disbandTeam(contentId);
      } else {
        await _repo.cancelPost(contentId);
      }
      if (!isDisposed) {
        _removed = true;
        onSuccess?.call();
      }
      result = const ChatActionResult(ChatActionStatus.ok);
    } on ApiException catch (e) {
      result = ChatActionResult(ChatActionStatus.apiError, error: e);
    } catch (_) {
      result = const ChatActionResult(ChatActionStatus.failed);
    }
    if (!isDisposed) {
      _disbanding = false;
      safeNotify();
    }
    return result;
  }

  @override
  void dispose() {
    if (AppNavigation.openChatRoomId == roomId) AppNavigation.openChatRoomId = null;
    _readTimer?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    SocketService.instance.leaveChat(roomId);
    _events.close();
    super.dispose();
  }
}
