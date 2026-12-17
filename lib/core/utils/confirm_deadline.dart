/// G11.J8.6: hạn chủ sân duyệt thanh toán theo 3 mức (BE tính, app chỉ hiển thị).
///
/// `mucHanDuyet` do BE trả: `dai` (> 24 giờ tới giờ chơi → 2 giờ), `vua` (2–24 giờ → 30 phút),
/// `gap` (< 2 giờ → 15 phút). Số phút thật là `soPhutXacNhan`; có số phút thì ưu tiên số phút.
class ConfirmDeadline {
  ConfirmDeadline._();

  static const String dai = 'dai';
  static const String vua = 'vua';
  static const String gap = 'gap';

  /// Ngưỡng ranh giới theo bảng luật G11.J (chỉ dùng để ƯỚC LƯỢNG trước khi có hóa đơn, ví dụ màn xác nhận đặt sân;
  /// hạn thật luôn do BE tính lúc khách gửi ảnh).
  static const int urgentBelowMinutes = 120;
  static const int longAboveMinutes = 1440;

  /// Mức dự kiến theo số phút còn lại tới giờ chơi sớm nhất (âm = gấp).
  static String levelForMinutes(int minutesToPlay) {
    if (minutesToPlay > longAboveMinutes) return dai;
    if (minutesToPlay >= urgentBelowMinutes) return vua;
    return gap;
  }

  /// Số phút hạn duyệt của một mức theo luật mặc định (dùng khi BE chưa trả `soPhutXacNhan`).
  static int? defaultMinutes(String? level) => switch (level) {
        dai => 120,
        vua => 30,
        gap => 15,
        _ => null,
      };

  /// "2 giờ" / "30 phút" / "15 phút"; null nếu không biết.
  static String? durationLabel({String? mucHanDuyet, int? soPhutXacNhan}) {
    final minutes = (soPhutXacNhan != null && soPhutXacNhan > 0) ? soPhutXacNhan : defaultMinutes(mucHanDuyet);
    if (minutes == null) return null;
    if (minutes >= 60 && minutes % 60 == 0) return '${minutes ~/ 60} giờ';
    return '$minutes phút';
  }

  /// Câu mô tả chuẩn: "Chủ sân có <2 giờ|30 phút|15 phút> để duyệt. Quá hạn đơn sẽ tự hủy và bạn được hoàn 100%."
  static String notice({String? mucHanDuyet, int? soPhutXacNhan}) {
    final label = durationLabel(mucHanDuyet: mucHanDuyet, soPhutXacNhan: soPhutXacNhan);
    if (label == null) {
      return 'Chủ sân cần duyệt trước hạn hiển thị trên hóa đơn. Quá hạn đơn sẽ tự hủy và bạn được hoàn 100%.';
    }
    return 'Chủ sân có $label để duyệt. Quá hạn đơn sẽ tự hủy và bạn được hoàn 100%.';
  }

  /// Dạng ước lượng cho màn xác nhận đặt sân (chưa gửi ảnh nên chưa chốt hạn).
  static String estimatedNotice(String level) =>
      'Sau khi bạn gửi ảnh chuyển khoản, chủ sân sẽ có ${durationLabel(mucHanDuyet: level)} để duyệt (dự kiến). '
      'Quá hạn đơn sẽ tự hủy và bạn được hoàn 100%.';
}
