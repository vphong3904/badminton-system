import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/features/complaint/model/complaint_model.dart';

/// Gọi API khiếu nại (`/khach/dat-san/:maDatSan/khieu-nai`, `/khach/khieu-nai`) — chỉ gọi mạng và parse JSON.
/// Cổng duy nhất cho mọi loại khiếu nại.
class ComplaintApi {
  ComplaintApi._();

  /// Gửi khiếu nại cho 1 đơn. [category] BẮT BUỘC (lý do khách chọn, backend dùng để phân loại);
  /// [description] là mô tả thêm, không bắt buộc.
  /// [atCancel] = true khi bấm ngay sau lúc huỷ (để admin biết bối cảnh).
  static Future<void> submit({
    required int bookingId,
    required ComplaintCategory category,
    String description = '',
    bool atCancel = false,
  }) async {
    final detail = description.trim();
    await ApiClient.post(
      '/khach/dat-san/$bookingId/khieu-nai',
      body: {
        'phanLoai': category.code,
        if (detail.isNotEmpty) 'moTa': detail,
        if (atCancel) 'giaiDoan': 'at_cancel',
      },
    );
  }

  /// Danh sách khiếu nại của tôi kèm kết quả xử lý (`GET /khach/khieu-nai`, mới nhất trước).
  static Future<List<ComplaintItem>> fetchMine() async {
    final data = await ApiClient.get('/khach/khieu-nai');
    return (data is List ? data : const [])
        .whereType<Map>()
        .map((m) => ComplaintItem.fromJson(m.cast<String, dynamic>()))
        .toList();
  }
}
