import 'package:badminton_app/features/complaint/data/complaint_api.dart';
import 'package:badminton_app/features/complaint/model/complaint_model.dart';

/// Nguồn dữ liệu khiếu nại cho ViewModel. Hiện chưa có cache/offline: chỉ là lớp trung gian để
/// ViewModel không biết tới `ComplaintApi` (sau này thêm cache thì chỉ sửa ở đây).
class ComplaintRepository {
  const ComplaintRepository();

  Future<void> submit({
    required int bookingId,
    required ComplaintCategory category,
    String description = '',
    bool atCancel = false,
  }) =>
      ComplaintApi.submit(
        bookingId: bookingId,
        category: category,
        description: description,
        atCancel: atCancel,
      );

  Future<List<ComplaintItem>> fetchMine() => ComplaintApi.fetchMine();
}
