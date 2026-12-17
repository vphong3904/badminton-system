import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'package:badminton_app/features/community/data/community_repository.dart';

/// Giữ ảnh bìa/ảnh đại diện đang chọn (R11.5: chuyển từ `view/widgets/cover_image_picker.dart` sang lớp ViewModel).
/// Ảnh chỉ nằm trên máy (bộ nhớ) cho tới khi bấm Lưu; lúc đó [resolve] mới tải lên server và trả đường dẫn để gửi
/// kèm. Ảnh là không bắt buộc: không chọn thì [resolve] trả null.
class CoverImageController extends ChangeNotifier {
  CoverImageController({CommunityRepository? repository}) : _repo = repository ?? const CommunityRepository();

  final CommunityRepository _repo;
  Uint8List? _bytes;
  String _filename = 'anh.jpg';
  String? _remotePath; // ảnh đã có trên server (khi sửa)
  String? _uploadedPath; // đã tải lên ở lần Lưu trước (nếu lần đó lỗi giữa chừng thì không tải lại)

  Uint8List? get localBytes => _bytes;
  String? get remotePath => _remotePath;
  bool get hasImage => _bytes != null || (_remotePath != null && _remotePath!.isNotEmpty);

  /// Nạp ảnh sẵn có từ server (màn sửa).
  void setRemote(String? path) {
    _remotePath = (path == null || path.trim().isEmpty) ? null : path.trim();
    notifyListeners();
  }

  void setLocal(Uint8List bytes, String filename) {
    _bytes = bytes;
    _filename = filename;
    _uploadedPath = null;
    notifyListeners();
  }

  void clear() {
    _bytes = null;
    _uploadedPath = null;
    _remotePath = null;
    notifyListeners();
  }

  /// Gọi lúc bấm Lưu: có ảnh mới trên máy → tải lên server, trả đường dẫn; không thì trả ảnh cũ/null.
  Future<String?> resolve() async {
    final bytes = _bytes;
    if (bytes == null) return _remotePath;
    if (_uploadedPath != null) return _uploadedPath;
    _uploadedPath = await _repo.uploadImage(bytes: bytes, filename: _filename);
    return _uploadedPath;
  }
}
