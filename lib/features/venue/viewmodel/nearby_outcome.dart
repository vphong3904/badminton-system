import 'package:badminton_app/core/utils/location_service.dart';

/// Kết quả một lần bấm định vị ("Sân gần tôi" / nút GPS): View hiện [message] bằng SnackBar;
/// khi [locationError] khác null thì thêm nút "Cài đặt" / "Bật GPS" theo cờ của lỗi.
class NearbyOutcome {
  final String message;
  final LocationException? locationError;

  const NearbyOutcome(this.message, {this.locationError});
}
