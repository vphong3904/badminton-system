import 'package:badminton_app/features/checkin/data/checkin_api.dart';
import 'package:badminton_app/features/checkin/model/checkin_model.dart';

/// Nguồn dữ liệu check-in cho ViewModel (chưa có cache/offline: check-in luôn cần máy chủ).
class CheckInRepository {
  const CheckInRepository();

  Future<CheckInResult> checkIn(int bookingId, CheckInQr qr) => CheckInApi.checkIn(bookingId, qr);
}
