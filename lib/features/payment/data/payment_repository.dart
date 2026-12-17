import 'package:badminton_app/features/payment/data/payment_api.dart';
import 'package:badminton_app/features/payment/data/proof_image_picker.dart';
import 'package:badminton_app/features/payment/data/qr_image_saver.dart';
import 'package:badminton_app/features/payment/model/invoice_model.dart';
import 'package:badminton_app/features/payment/model/payment_model.dart';

/// Nguồn dữ liệu cho màn thanh toán: hóa đơn, gửi ảnh chuyển khoản, hủy đơn chưa thanh toán,
/// chọn ảnh từ thư viện và lưu ảnh QR về máy.
///
/// Hóa đơn phải luôn mới (đếm ngược theo giờ máy chủ) nên không cache, không lưu offline.
/// ViewModel không phụ thuộc trực tiếp vào [PaymentApi] / plugin ảnh.
class PaymentRepository {
  const PaymentRepository({
    ProofImagePicker picker = const ProofImagePicker(),
    QrImageSaver qrSaver = const QrImageSaver(),
  })  : _picker = picker,
        _qrSaver = qrSaver;

  final ProofImagePicker _picker;
  final QrImageSaver _qrSaver;

  /// Hóa đơn của đơn [bookingId] (đồng bộ giờ máy chủ cho `ServerClock`).
  Future<Invoice> fetchInvoice(int bookingId) => PaymentApi.fetchInvoice(bookingId);

  /// Gửi một ảnh chuyển khoản cho đơn [bookingId].
  Future<void> uploadProof(int bookingId, ProofImage image) =>
      PaymentApi.uploadTransferProof(bookingId, image.bytes, image.name);

  /// Hủy cả nhóm đặt khi chưa gửi ảnh chuyển khoản.
  Future<void> cancelUnpaidBooking(int bookingId) => PaymentApi.cancelUnpaidBooking(bookingId);

  Future<ProofPickResult> pickProofImage() => _picker.pick();

  Future<QrSaveStatus> saveQr({String? payload, String? url, required String code}) =>
      _qrSaver.save(payload: payload, url: url, code: code);
}
