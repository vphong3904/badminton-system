import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';

import 'package:badminton_app/features/payment/model/payment_model.dart';

/// Lưu ảnh mã QR chuyển khoản vào thư viện ảnh của máy (không mở trình duyệt).
class QrImageSaver {
  const QrImageSaver();

  static const ui.Color _black = ui.Color(0xFF000000);
  static const ui.Color _white = ui.Color(0xFFFFFFFF);

  /// Ưu tiên tự vẽ QR từ nội dung VietQR [payload]; không có thì tải ảnh dự phòng từ [url].
  Future<QrSaveStatus> save({String? payload, String? url, required String code}) async {
    try {
      Uint8List? bytes;
      if (payload != null) {
        bytes = await _renderQrPng(payload);
      } else if (url != null) {
        final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
        if (response.statusCode == 200) bytes = response.bodyBytes;
      }
      if (bytes == null || bytes.isEmpty) return QrSaveStatus.noImage;
      if (!await Gal.hasAccess(toAlbum: true)) {
        if (!await Gal.requestAccess(toAlbum: true)) return QrSaveStatus.noPermission;
      }
      await Gal.putImageBytes(bytes, album: 'Badminton Booking', name: 'QR_thanh_toan_$code');
      return QrSaveStatus.saved;
    } catch (error) {
      debugPrint('Tải QR lỗi: $error');
      return QrSaveStatus.failed;
    }
  }

  /// Vẽ mã QR VietQR thành ảnh PNG (nền trắng, viền trắng) để lưu về máy.
  Future<Uint8List?> _renderQrPng(String payload) async {
    const total = 1000.0;
    const margin = 100.0;
    final painter = QrPainter(
      data: payload,
      version: QrVersions.auto,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: _black),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: _black,
      ),
    );
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(const ui.Rect.fromLTWH(0, 0, total, total), ui.Paint()..color = _white);
    canvas.translate(margin, margin);
    painter.paint(canvas, const ui.Size(total - 2 * margin, total - 2 * margin));
    final image = await recorder.endRecording().toImage(total.toInt(), total.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }
}
