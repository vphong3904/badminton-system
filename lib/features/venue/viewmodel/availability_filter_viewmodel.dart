import 'package:flutter/foundation.dart';

import 'package:badminton_app/features/venue/model/availability_filter.dart';

/// Kết quả bấm "Áp dụng": [filter] khác null = hợp lệ (View đóng màn trả bộ lọc);
/// [warning] khác null = View hiện SnackBar; cả hai null = lỗi đã gắn dưới từng ô (viền đỏ).
class AvailabilityApplyResult {
  final AvailabilityFilter? filter;
  final String? warning;

  const AvailabilityApplyResult({this.filter, this.warning});
}

/// State + kiểm đầu vào của màn "Tìm kiếm lịch trống": ngày, giờ bắt đầu/kết thúc, khu vực, khoảng giá.
///
/// Văn bản hai ô giá do View giữ (`TextEditingController`) và truyền vào [apply]. Không dùng
/// context/giao diện: hộp chọn ngày/giờ, SnackBar, đóng màn do View lo.
class AvailabilityFilterViewModel extends ChangeNotifier {
  AvailabilityFilterViewModel(this.initial)
      : _date = initial.date,
        _start = initial.start,
        _end = initial.end,
        _province = initial.province,
        _district = initial.district;

  final AvailabilityFilter initial;

  DateTime? _date;
  TimeOfDay? _start;
  TimeOfDay? _end;
  String? _province;
  String? _district;

  /// Lỗi hiển thị ngay dưới từng ô (null = hợp lệ). Ô lỗi viền đỏ.
  String? _dateError;
  String? _startError;
  String? _endError;

  DateTime? get date => _date;
  TimeOfDay? get start => _start;
  TimeOfDay? get end => _end;
  String? get province => _province;
  String? get district => _district;
  String? get dateError => _dateError;
  String? get startError => _startError;
  String? get endError => _endError;

  /// Cộng 1 giờ vào [t]; qua nửa đêm thì chốt 23:59 (khung giờ nằm trong một ngày).
  TimeOfDay _plusOneHour(TimeOfDay t) {
    final total = t.hour * 60 + t.minute + 60;
    return total >= 24 * 60
        ? const TimeOfDay(hour: 23, minute: 59)
        : TimeOfDay(hour: total ~/ 60, minute: total % 60);
  }

  int _minutesOf(TimeOfDay t) => t.hour * 60 + t.minute;

  /// Giờ mở sẵn trong hộp chọn giờ bắt đầu: chưa chọn thì mặc định là giờ hiện tại.
  TimeOfDay get startPickerInitial => _start ?? TimeOfDay.now();

  /// Giờ mở sẵn trong hộp chọn giờ kết thúc: chưa chọn thì bằng giờ bắt đầu + 1 tiếng.
  TimeOfDay get endPickerInitial => _end ?? _plusOneHour(_start ?? TimeOfDay.now());

  void setDate(DateTime value) {
    _date = value;
    _dateError = null;
    notifyListeners();
  }

  void setStart(TimeOfDay value) {
    _start = value;
    _startError = null;
    // Giờ kết thúc mặc định = giờ bắt đầu + 1 tiếng (khi chưa có, hoặc không còn sau giờ bắt đầu).
    if (_end == null || _minutesOf(_end!) <= _minutesOf(value)) {
      _end = _plusOneHour(value);
    }
    _endError = null;
    notifyListeners();
  }

  void setEnd(TimeOfDay value) {
    _end = value;
    _endError = null;
    notifyListeners();
  }

  void setRegion(String? province, String? district) {
    _province = province;
    _district = district;
    notifyListeners();
  }

  /// "Xoá lọc": xoá hết giá trị + lỗi (View tự xoá hai ô giá).
  void clear() {
    _date = null;
    _start = null;
    _end = null;
    _province = null;
    _district = null;
    _dateError = null;
    _startError = null;
    _endError = null;
    notifyListeners();
  }

  /// Kiểm đầu vào rồi dựng bộ lọc. [minPriceText]/[maxPriceText] là nội dung hai ô giá.
  AvailabilityApplyResult apply(String minPriceText, String maxPriceText) {
    // Ngày + giờ bắt đầu + giờ kết thúc đi chung: chọn 1 thì phải chọn đủ 3.
    // Ô nào thiếu thì viền đỏ + báo ngay dưới ô đó (báo hết các ô thiếu một lượt).
    final picked = [_date != null, _start != null, _end != null];
    final partial = picked.any((p) => p) && !picked.every((p) => p);
    String? endOrderError;
    if (!partial && _start != null && _end != null) {
      if (_minutesOf(_end!) <= _minutesOf(_start!)) {
        endOrderError = 'Giờ kết thúc cần sau giờ bắt đầu';
      }
    }

    _dateError = partial && _date == null ? 'Vui lòng chọn ngày' : null;
    _startError = partial && _start == null ? 'Vui lòng chọn giờ bắt đầu' : null;
    _endError = partial && _end == null ? 'Vui lòng chọn giờ kết thúc' : endOrderError;
    notifyListeners();
    if (partial || endOrderError != null) return const AvailabilityApplyResult();

    // Khoảng giá: nhập đủ tối thiểu + tối đa, tối đa >= tối thiểu.
    final minText = minPriceText.trim();
    final maxText = maxPriceText.trim();
    int? minPrice;
    int? maxPrice;
    if (minText.isNotEmpty || maxText.isNotEmpty) {
      if (minText.isEmpty) {
        return const AvailabilityApplyResult(warning: 'Bạn nhập thêm giá tối thiểu nhé.');
      }
      if (maxText.isEmpty) {
        return const AvailabilityApplyResult(warning: 'Bạn nhập thêm giá tối đa nhé.');
      }
      minPrice = int.tryParse(minText);
      maxPrice = int.tryParse(maxText);
      if (minPrice == null || maxPrice == null) {
        return const AvailabilityApplyResult(warning: 'Giá chỉ gồm chữ số.');
      }
      if (maxPrice < minPrice) {
        return const AvailabilityApplyResult(
          warning: 'Giá tối đa cần lớn hơn hoặc bằng giá tối thiểu.',
        );
      }
    }

    return AvailabilityApplyResult(
      filter: AvailabilityFilter(
        date: _date,
        start: _start,
        end: _end,
        province: _province,
        district: _district,
        minPrice: minPrice,
        maxPrice: maxPrice,
      ),
    );
  }
}
