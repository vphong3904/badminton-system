import 'package:badminton_app/core/network/api_client.dart' show ApiException;
import 'package:badminton_app/features/community/model/community_common_model.dart';

/// Kiểu dữ liệu + hàm thuần Dart của nhánh Chat (R11.3): dòng hiển thị, gom nhóm tin theo người gửi / ngày,
/// sự kiện ViewModel → View, kết quả hành động. Tin nhắn vẫn là `Map<String, dynamic>` đúng như API trả
/// (đổi sang model có kiểu ở R11.5). Không import Flutter.

/// Một dòng trong danh sách chat: dấu ngày hoặc một tin nhắn (kèm vị trí trong cụm).
class ChatRow {
  final DateTime? day;
  final Map<String, dynamic>? msg;
  final bool first;
  final bool last;

  const ChatRow.day(DateTime this.day)
      : msg = null,
        first = false,
        last = false;

  const ChatRow.msg(Map<String, dynamic> this.msg, {required this.first, required this.last}) : day = null;
}

DateTime? parseChatTime(dynamic raw) {
  final text = communityStr(raw).trim();
  if (text.isEmpty) return null;
  final parsed = DateTime.tryParse(text.contains('T') ? text : text.replaceFirst(' ', 'T'));
  if (parsed == null) return null;
  return parsed.isUtc ? parsed.toLocal() : parsed;
}

/// "HH:mm" (rỗng khi không có giờ).
String chatClock(DateTime? t) =>
    t == null ? '' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String chatDayLabel(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Hôm nay';
  if (diff == 1) return 'Hôm qua';
  return '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}/${day.year}';
}

/// Hai tin liền nhau cùng người gửi, cùng ngày, cách dưới 5 phút → cùng một cụm.
bool sameChatGroup(Map<String, dynamic> a, Map<String, dynamic> b) {
  if (communityInt(a['maNguoiGui']) != communityInt(b['maNguoiGui'])) return false;
  final ta = parseChatTime(a['ngayTao']);
  final tb = parseChatTime(b['ngayTao']);
  if (ta == null || tb == null) return true;
  if (ta.year != tb.year || ta.month != tb.month || ta.day != tb.day) return false;
  return tb.difference(ta).inMinutes.abs() < 5;
}

List<ChatRow> buildChatRows(List<Map<String, dynamic>> messages) {
  final rows = <ChatRow>[];
  DateTime? lastDay;
  for (var i = 0; i < messages.length; i++) {
    final m = messages[i];
    var dayAdded = false;
    final t = parseChatTime(m['ngayTao']);
    if (t != null) {
      final day = DateTime(t.year, t.month, t.day);
      if (lastDay == null || day != lastDay) {
        rows.add(ChatRow.day(day));
        lastDay = day;
        dayAdded = true;
      }
    }
    final prev = i > 0 ? messages[i - 1] : null;
    final next = i < messages.length - 1 ? messages[i + 1] : null;
    final first = prev == null || dayAdded || !sameChatGroup(prev, m);
    final last = next == null || !sameChatGroup(m, next);
    rows.add(ChatRow.msg(m, first: first, last: last));
  }
  return rows;
}

/// Giờ tin cuối ở danh sách phòng (nếu API có trả): hôm nay → HH:mm, hôm qua, còn lại → dd/MM.
String? chatRoomTimeLabel(Map<String, dynamic> room) {
  final raw = communityStr(room['thoiGianTinCuoi'] ?? room['ngayTinCuoi'] ?? room['tinNhanCuoiLuc']).trim();
  if (raw.isEmpty) return null;
  final parsed = DateTime.tryParse(raw.contains('T') ? raw : raw.replaceFirst(' ', 'T'));
  if (parsed == null) return null;
  final t = parsed.isUtc ? parsed.toLocal() : parsed;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(DateTime(t.year, t.month, t.day)).inDays;
  if (diff == 0) return chatClock(t);
  if (diff == 1) return 'Hôm qua';
  return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}';
}

// ---------------------------------------------------------------------------
// Sự kiện ViewModel → View (toast, cuộn, đóng màn) và kết quả hành động
// ---------------------------------------------------------------------------

/// Mức độ toast (View đổi sang `MessageKind`; ViewModel không import material).
enum ChatToastKind { warning, success, danger }

sealed class ChatEvent {
  const ChatEvent();
}

class ChatToast extends ChatEvent {
  final String text;
  final ChatToastKind kind;
  const ChatToast(this.text, this.kind);
}

/// Yêu cầu View cuộn xuống tin mới nhất ([jump] = nhảy ngay, không hoạt ảnh).
class ChatScroll extends ChatEvent {
  final bool jump;
  const ChatScroll({this.jump = false});
}

/// Phòng không còn truy cập được: View đóng màn.
class ChatClose extends ChatEvent {
  const ChatClose();
}

enum ChatSendStatus { ignored, invalid, sent, apiError, failed }

/// Kết quả bấm gửi. [content] là chữ đã gửi, View trả lại vào ô nhập khi lỗi để người dùng gửi lại.
class ChatSendResult {
  final ChatSendStatus status;
  final String content;
  final String? message;
  final ApiException? error;

  const ChatSendResult(this.status, {this.content = '', this.message, this.error});
}

enum ChatActionStatus { ok, ignored, apiError, failed }

/// Kết quả một hành động quản lý phòng (xóa thành viên, chuyển quyền, giải tán).
class ChatActionResult {
  final ChatActionStatus status;
  final ApiException? error;

  const ChatActionResult(this.status, {this.error});

  bool get ok => status == ChatActionStatus.ok;
}

/// Kết quả tải trang tin cũ: [started] false = không có gì để tải (View không cần bù vị trí cuộn).
class ChatLoadOlderResult {
  final bool started;
  final ApiException? error;

  const ChatLoadOlderResult({required this.started, this.error});
}

/// Danh sách thành viên để mở hộp "Thành viên phòng".
class ChatMembersResult {
  final List<Map<String, dynamic>> members;
  final bool viewerIsOwner;
  final bool canDisband;
  final ApiException? error;

  const ChatMembersResult({
    this.members = const [],
    this.viewerIsOwner = false,
    this.canDisband = false,
    this.error,
  });
}
