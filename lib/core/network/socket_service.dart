import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import 'package:badminton_app/core/config/app_config.dart';
import 'package:badminton_app/core/network/api_client.dart';

/// Trạng thái kết nối realtime, dùng cho chỉ báo "đang kết nối lại" (G8.10).
enum SocketStatus { disconnected, connecting, connected, reconnecting }

/// Dịch vụ Socket.IO duy nhất của app (G8.7).
///
/// - Kết nối sau khi đăng nhập ([connect]), ngắt khi đăng xuất/hết phiên ([disconnect]).
/// - Mất mạng thì thư viện tự nối lại; mỗi lần nối được ([_onConnected]) service tự vào lại
///   các phòng chat và phòng lịch sân đang mở.
/// - Socket chỉ là tín hiệu: nguồn sự thật vẫn là REST. Mất socket thì app vẫn đúng, chỉ chậm hơn.
///
/// Màn hình nghe sự kiện bằng [on] (Stream broadcast, không bị mất khi socket tạo lại).
class SocketService {
  SocketService._();
  static final SocketService instance = SocketService._();

  /// Các sự kiện server → client mà app quan tâm (xem `features/community/README.md` §5A).
  static const List<String> serverEvents = <String>[
    'ket-noi:san-sang',
    'thong-bao:moi',
    'dat-san:cap-nhat',
    'lich-san:doi',
    'du-lieu:doi',
    'chat:tin-moi',
    'chat:co-tin-moi',
    'chat:da-doc',
    'chat:phong-moi',
    'chat:thanh-vien-doi',
    'chat:phong-doi',
    'chat:bi-xoa',
    'community:noi-dung-doi',
    'loi',
  ];

  /// Sự kiện nội bộ: vào lại phòng chat sau khi nối lại bị server từ chối
  /// (vd đã bị xóa khỏi phòng). Payload `{maPhong, loi}`.
  static const String eventRoomRejected = 'local:phong-bi-tu-choi';

  /// Sự kiện nội bộ: socket vừa nối lại sau khi mất kết nối. Màn hình nghe để bù dữ liệu
  /// bằng REST (vd chat: `sauMaTin`). Payload `null`.
  static const String eventReconnected = 'local:da-noi-lai';

  static const Duration _ackTimeout = Duration(seconds: 10);

  final ValueNotifier<SocketStatus> status =
      ValueNotifier<SocketStatus>(SocketStatus.disconnected);

  /// Gọi khi server báo token không còn hợp lệ (`UNAUTHORIZED`, tài khoản bị khóa, hết hạn).
  /// Service đã ngừng nối lại; AppShell kiểm tra phiên (REST 401 → đăng xuất) hoặc nối lại.
  Future<void> Function()? onAuthLost;

  io.Socket? _socket;
  String? _token;
  bool _wantConnected = false;
  bool _everConnected = false;

  final Map<String, StreamController<dynamic>> _controllers =
      <String, StreamController<dynamic>>{};

  final Set<int> _chatRooms = <int>{};
  ({int maCoSo, String ngay})? _scheduleRoom;

  bool get isConnected => status.value == SocketStatus.connected;

  /// Luồng sự kiện [event] (server → client hoặc [eventRoomRejected]).
  Stream<dynamic> on(String event) => _controller(event).stream;

  StreamController<dynamic> _controller(String event) => _controllers.putIfAbsent(
        event,
        () => StreamController<dynamic>.broadcast(),
      );

  void _dispatch(String event, dynamic data) {
    final controller = _controllers[event];
    if (controller != null && controller.hasListener) controller.add(data);
  }

  // ── Kết nối ──────────────────────────────────────────────────────────────

  /// Kết nối bằng token hiện tại của [ApiClient]. Gọi nhiều lần an toàn.
  void connect() {
    final token = ApiClient.token;
    if (token == null || token.isEmpty) return;
    _wantConnected = true;

    // Đã có socket cùng token (đang nối hoặc đã nối): không tạo lại.
    if (_socket != null && _token == token) {
      if (_socket!.disconnected) _socket!.connect();
      return;
    }

    _teardownSocket();
    _token = token;
    _everConnected = false;
    status.value = SocketStatus.connecting;

    final socket = io.io(
      AppConfig.socketUrl,
      io.OptionBuilder()
          .setTransports(<String>['websocket', 'polling'])
          .setAuth(<String, dynamic>{'token': token})
          // Bắt buộc: không dùng lại Manager/kết nối cũ trong cache của thư viện (cache theo host).
          // Thiếu dòng này, đổi sang tài khoản khác vẫn nhận lại kết nối đã xác thực bằng token
          // tài khoản trước → server gán tin nhắn cho người cũ.
          .enableForceNew()
          .enableReconnection()
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(10000)
          .disableAutoConnect()
          .build(),
    );
    _socket = socket;

    socket.onConnect((_) => _onConnected());
    socket.onDisconnect((reason) => _onDisconnected(reason));
    socket.onConnectError((error) => _onConnectError(error));
    socket.on('reconnect_attempt', (_) {
      if (_wantConnected && !isConnected) status.value = SocketStatus.reconnecting;
    });

    for (final event in serverEvents) {
      socket.on(event, (data) {
        if (event == 'loi') _onServerError(data);
        _dispatch(event, data);
      });
    }

    socket.connect();
  }

  /// Ngắt hẳn (đăng xuất, hết phiên, đóng app). Quên toàn bộ phòng đang theo dõi.
  void disconnect() {
    _wantConnected = false;
    _chatRooms.clear();
    _scheduleRoom = null;
    _token = null;
    _teardownSocket();
    status.value = SocketStatus.disconnected;
  }

  void _teardownSocket() {
    final socket = _socket;
    _socket = null;
    if (socket == null) return;
    try {
      socket.clearListeners();
      socket.dispose();
    } catch (_) {
      // Socket đã đóng: bỏ qua.
    }
  }

  void _onConnected() {
    final reconnected = _everConnected;
    _everConnected = true;
    status.value = SocketStatus.connected;
    unawaited(_rejoinRooms());
    if (reconnected) {
      // Báo cho màn hình biết đã nối lại để bù dữ liệu bằng REST (vd chat: `sauMaTin`).
      _dispatch(eventReconnected, null);
    }
  }

  void _onDisconnected(dynamic reason) {
    if (!_wantConnected || _socket == null) {
      status.value = SocketStatus.disconnected;
      return;
    }
    // Server chủ động ngắt (khóa tài khoản, token hết hạn) thì thư viện không tự nối lại.
    final serverClosed = reason == 'io server disconnect';
    if (serverClosed) {
      status.value = SocketStatus.disconnected;
      _authLost();
      return;
    }
    status.value = SocketStatus.reconnecting;
  }

  void _onConnectError(dynamic error) {
    if (_isUnauthorized(error)) {
      _socket?.disconnect();
      status.value = SocketStatus.disconnected;
      _authLost();
      return;
    }
    if (_wantConnected) {
      status.value =
          _everConnected ? SocketStatus.reconnecting : SocketStatus.connecting;
    }
  }

  void _onServerError(dynamic data) {
    if (_isUnauthorized(data)) {
      status.value = SocketStatus.disconnected;
      _authLost();
    }
  }

  bool _isUnauthorized(dynamic error) {
    dynamic data = error;
    if (error is Map && error['data'] != null) data = error['data'];
    if (data is Map) return data['ma'] == 'UNAUTHORIZED';
    return error.toString().contains('UNAUTHORIZED');
  }

  bool _handlingAuthLost = false;

  void _authLost() {
    if (_handlingAuthLost || !_wantConnected) return;
    _handlingAuthLost = true;
    _socket?.disconnect();
    final handler = onAuthLost;
    if (handler == null) {
      _handlingAuthLost = false;
      return;
    }
    Future<void>(() async {
      try {
        await handler();
      } finally {
        _handlingAuthLost = false;
      }
    });
  }

  // ── Gửi và nhận ack ──────────────────────────────────────────────────────

  /// Gửi [event] kèm [payload] và chờ ack `{ok, ...}`. Không kết nối / quá hạn thì trả
  /// `{ok:false, loi:{ma:'OFFLINE'|'TIMEOUT', thongBao}}` thay vì ném lỗi.
  Future<Map<String, dynamic>> emitWithAck(
    String event,
    Map<String, dynamic> payload, {
    Duration timeout = _ackTimeout,
  }) {
    final socket = _socket;
    if (socket == null || !isConnected) {
      return Future<Map<String, dynamic>>.value(_loi(
        'OFFLINE',
        'Đang mất kết nối realtime. Vui lòng thử lại sau.',
      ));
    }
    final completer = Completer<Map<String, dynamic>>();
    socket.emitWithAck(event, payload, ack: (dynamic data) {
      if (completer.isCompleted) return;
      if (data is Map) {
        completer.complete(data.cast<String, dynamic>());
      } else {
        completer.complete(_loi('BAD_ACK', 'Phản hồi từ máy chủ không hợp lệ.'));
      }
    });
    return completer.future.timeout(
      timeout,
      onTimeout: () => _loi('TIMEOUT', 'Máy chủ phản hồi quá chậm.'),
    );
  }

  Map<String, dynamic> _loi(String ma, String thongBao) => <String, dynamic>{
        'ok': false,
        'loi': <String, dynamic>{'ma': ma, 'thongBao': thongBao},
      };

  // ── Phòng chat ───────────────────────────────────────────────────────────

  /// Vào phòng chat `phong:{maPhong}`. Được nhớ lại để tự vào lại sau khi nối lại socket.
  /// Trả ack của server; mất kết nối thì phòng vẫn được nhớ và sẽ vào khi nối được.
  Future<Map<String, dynamic>> joinChat(int maPhong) async {
    _chatRooms.add(maPhong);
    final ack = await emitWithAck('chat:vao', <String, dynamic>{'maPhong': maPhong});
    final offline = ack['loi'] is Map &&
        <String>{'OFFLINE', 'TIMEOUT'}.contains((ack['loi'] as Map)['ma']);
    if (ack['ok'] != true && !offline) _chatRooms.remove(maPhong);
    return ack;
  }

  /// Rời phòng chat (đóng màn chat). Không đổi trạng thái thành viên trong DB.
  Future<void> leaveChat(int maPhong) async {
    _chatRooms.remove(maPhong);
    if (isConnected) {
      await emitWithAck('chat:roi', <String, dynamic>{'maPhong': maPhong});
    }
  }

  // ── Phòng lịch sân (dùng ở G8.11) ────────────────────────────────────────

  /// Theo dõi lịch một cơ sở/ngày (`yyyy-MM-dd`). Mỗi lần chỉ theo dõi một phòng lịch.
  Future<Map<String, dynamic>> watchSchedule(int maCoSo, String ngay) async {
    _scheduleRoom = (maCoSo: maCoSo, ngay: ngay);
    return emitWithAck(
      'lich:theo-doi',
      <String, dynamic>{'maCoSo': maCoSo, 'ngay': ngay},
    );
  }

  Future<void> unwatchSchedule() async {
    final room = _scheduleRoom;
    _scheduleRoom = null;
    if (room != null && isConnected) {
      await emitWithAck(
        'lich:bo-theo-doi',
        <String, dynamic>{'maCoSo': room.maCoSo, 'ngay': room.ngay},
      );
    }
  }

  // ── Vào lại phòng sau khi nối lại ────────────────────────────────────────

  Future<void> _rejoinRooms() async {
    final scheduleRoom = _scheduleRoom;
    if (scheduleRoom != null) {
      await emitWithAck(
        'lich:theo-doi',
        <String, dynamic>{'maCoSo': scheduleRoom.maCoSo, 'ngay': scheduleRoom.ngay},
      );
    }
    for (final maPhong in _chatRooms.toList()) {
      final ack = await emitWithAck('chat:vao', <String, dynamic>{'maPhong': maPhong});
      if (ack['ok'] != true) {
        final code = ack['loi'] is Map ? (ack['loi'] as Map)['ma'] : null;
        // Mất mạng giữa chừng thì giữ phòng, lần nối sau thử lại; server từ chối thì bỏ.
        if (code == 'OFFLINE' || code == 'TIMEOUT') continue;
        _chatRooms.remove(maPhong);
        _dispatch(eventRoomRejected, <String, dynamic>{
          'maPhong': maPhong,
          'loi': ack['loi'],
        });
      }
    }
  }
}
