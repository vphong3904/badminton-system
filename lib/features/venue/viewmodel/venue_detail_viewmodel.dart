import 'package:flutter/foundation.dart' show Listenable;

import 'package:badminton_app/core/network/api_client.dart';
import 'package:badminton_app/core/network/realtime_reloader.dart';
import 'package:badminton_app/features/venue/data/venue_repository.dart';
import 'package:badminton_app/features/venue/model/venue_detail_model.dart';
import 'package:badminton_app/core/viewmodel/safe_change_notifier.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/favorite_source.dart';

/// State + logic của màn Chi tiết cơ sở: tải chi tiết (kèm bản lưu offline khi mất mạng), bảng giá,
/// đánh giá (trang đầu + "Xem thêm"), trạng thái yêu thích, tải lại ngầm khi realtime báo đổi.
///
/// Không dùng context/giao diện: hộp thoại "Sân này tạm ngưng hoạt động" (đọc [unavailable]),
/// SnackBar, cuộn tới mục, mở ảnh toàn màn hình do View lo. Gọi [init] một lần trong `initState`.
class VenueDetailViewModel extends SafeChangeNotifier {
  VenueDetailViewModel({required this.court, VenueRepository? repository})
      : _repo = repository ?? VenueRepository.instance;

  final Court court;
  final VenueRepository _repo;
  RealtimeReloader? _realtime;

  // ---------------------------------------------------------------- chi tiết

  VenueDetail? _detail;
  bool _loading = true;
  bool _failed = false;

  /// Lỗi kết nối của lần tải chi tiết gần nhất (G11.I4): View hiện thẻ thông báo + banner đỏ đáy.
  ApiException? _networkError;

  /// "Dữ liệu lưu lúc …" khi đang xem **bản lưu** của cơ sở (mất mạng).
  String? _savedAtLabel;

  /// Máy chủ báo 404: cơ sở ngừng hoạt động → View báo rồi đóng màn.
  bool _unavailable = false;

  bool _descExpanded = false;

  VenueDetail? get detail => _detail;
  bool get loading => _loading;
  bool get failed => _failed;
  ApiException? get networkError => _networkError;
  String? get savedAtLabel => _savedAtLabel;
  bool get unavailable => _unavailable;
  bool get descExpanded => _descExpanded;

  void toggleDescExpanded() {
    _descExpanded = !_descExpanded;
    safeNotify();
  }

  // ---------------------------------------------------------------- bảng giá

  List<PriceRow>? _prices;
  bool _pricesLoading = false;
  bool _pricesFailed = false;

  // Thứ đang xem trong bảng giá: 1 = T2 … 7 = CN (mặc định hôm nay). Mỗi thứ có bảng giá riêng.
  int _priceDay = DateTime.now().weekday;

  List<PriceRow>? get prices => _prices;
  bool get pricesLoading => _pricesLoading;
  bool get pricesFailed => _pricesFailed;
  int get priceDay => _priceDay;

  void setPriceDay(int day) {
    _priceDay = day;
    safeNotify();
  }

  // ---------------------------------------------------------------- đánh giá

  List<VenueReview>? _reviews;
  bool _reviewsLoading = false;
  bool _reviewsFailed = false;
  bool _showAllReviews = false;
  bool _loadingMore = false;
  int _reviewPage = 1;
  int _reviewTotal = 0; // tongSo từ máy chủ

  List<VenueReview>? get reviews => _reviews;
  bool get reviewsLoading => _reviewsLoading;
  bool get reviewsFailed => _reviewsFailed;
  bool get showAllReviews => _showAllReviews;
  bool get loadingMore => _loadingMore;
  int get reviewTotal => _reviewTotal;

  void toggleShowAllReviews() {
    _showAllReviews = !_showAllReviews;
    safeNotify();
  }

  // ---------------------------------------------------------------- yêu thích

  /// Đổi khi khách thả/bỏ tim ở bất kỳ màn nào (nguồn dùng chung `FavoriteSource`).
  Listenable get favoriteChanges => FavoriteSource.current;

  bool get isFavorite => FavoriteSource.current.isFavorite(court.id);

  // ---------------------------------------------------------------- vòng đời

  void init() {
    load();
    loadReviews(); // độc lập với chi tiết → chạy song song
    // Chủ sân đổi thông tin/giá/sân, hoặc có đánh giá mới/phản hồi → cập nhật liền, không nháy màn hình.
    _realtime = RealtimeReloader(
      loai: const ['co-so', 'danh-gia'],
      khop: (d) => sameId(d['maCoSo'], court.venueId),
      onChange: () {
        if (isDisposed) return;
        load(force: true, silent: true);
        loadReviews(force: true, silent: true);
      },
    );
  }

  @override
  void dispose() {
    _realtime?.dispose();
    super.dispose();
  }

  /// Kéo để làm mới / "Thử lại": tải lại chi tiết rồi đánh giá (bỏ cache).
  Future<void> refreshAll() async {
    await load(force: true);
    await loadReviews(force: true);
  }

  // ---------------------------------------------------------------- tải dữ liệu

  /// [silent]: làm mới ngầm khi realtime báo đổi — không bật vòng xoay, lỗi mạng thì giữ dữ liệu đang có.
  Future<void> load({bool force = false, bool silent = false}) async {
    final id = court.venueId;
    if (id == null) {
      _loading = false;
      safeNotify();
      return;
    }
    if (!silent) {
      _loading = true;
      _failed = false;
      _networkError = null;
      safeNotify();
    }
    try {
      final detail = await _repo.fetchDetail(id, force: force);
      if (isDisposed) return;
      _detail = detail;
      _loading = false;
      _networkError = null;
      _savedAtLabel = null;
      safeNotify();
      loadPrices(silent: silent); // bảng giá cần mã sân → sau khi có chi tiết
    } on ApiException catch (error) {
      if (isDisposed) return;
      if (error.isNotFound) {
        _unavailable = true;
        safeNotify();
        return;
      }
      if (silent && _detail != null) return; // làm mới ngầm lỗi mạng: giữ dữ liệu đang hiển thị
      if (error.isConnectionError) {
        // Mất mạng: mở từ bản lưu (nếu có) kèm dòng "Dữ liệu lưu lúc …" (G11.I4).
        final saved = _detail == null ? await _repo.loadOfflineDetail(id) : null;
        if (isDisposed) return;
        _loading = false;
        _networkError = error;
        if (saved != null) {
          _detail = saved.detail;
          _savedAtLabel = saved.savedAtLabel;
          if (saved.prices != null) {
            _prices = saved.prices;
            _pricesLoading = false;
            _pricesFailed = false;
          }
        } else if (_detail == null) {
          _failed = true;
        }
        safeNotify();
        return;
      }
      _loading = false;
      _failed = true;
      safeNotify();
    } catch (_) {
      if (isDisposed) return;
      if (silent && _detail != null) return;
      _loading = false;
      _failed = true;
      safeNotify();
    }
  }

  Future<void> loadPrices({bool silent = false}) async {
    final courts = _detail?.courts ?? const <VenueCourt>[];
    if (_pricesLoading || courts.isEmpty) return;
    if (!silent) {
      _pricesLoading = true;
      _pricesFailed = false;
      safeNotify();
    }
    try {
      final rows = await _repo.fetchPrices(
        courts.first.id,
        venueId: court.venueId,
        force: silent, // realtime báo đổi → bỏ cache giá 2 phút
      );
      if (isDisposed) return;
      _prices = rows;
      _pricesLoading = false;
      // Hôm nay chưa có giá mà nhóm ngày kia có thì mở sẵn thứ đầu tiên của nhóm có giá.
      if (!rows.any((r) => r.appliesTo(_priceDay))) {
        for (var d = 1; d <= 7; d++) {
          if (rows.any((r) => r.appliesTo(d))) {
            _priceDay = d;
            break;
          }
        }
      }
      safeNotify();
    } catch (_) {
      if (isDisposed) return;
      if (silent && (_prices?.isNotEmpty ?? false)) return;
      _pricesLoading = false;
      _pricesFailed = true;
      safeNotify();
    }
  }

  Future<void> loadReviews({bool force = false, bool silent = false}) async {
    final id = court.venueId;
    if (id == null || _reviewsLoading) return;
    if (!silent) {
      _reviewsLoading = true;
      _reviewsFailed = false;
      safeNotify();
    }
    try {
      final res = await _repo.fetchReviews(id, force: force);
      if (isDisposed) return;
      _reviews = res.items;
      _reviewPage = res.page;
      _reviewTotal = res.total;
      _reviewsLoading = false;
      safeNotify();
    } catch (_) {
      if (isDisposed) return;
      if (silent && (_reviews?.isNotEmpty ?? false)) return;
      _reviewsLoading = false;
      _reviewsFailed = true;
      safeNotify();
    }
  }

  /// Tải trang kế tiếp của danh sách bình luận (nút "Xem thêm").
  /// Trả false khi lỗi để View báo "Chưa tải thêm được bình luận…".
  Future<bool> loadMoreReviews() async {
    final id = court.venueId;
    final current = _reviews;
    if (id == null || current == null || _loadingMore) return true;
    _loadingMore = true;
    safeNotify();
    try {
      final res = await _repo.fetchReviews(id, page: _reviewPage + 1);
      if (isDisposed) return true;
      _reviews = [...current, ...res.items];
      _reviewPage = res.page;
      // Trang rỗng → dừng, tránh bấm mãi không có gì thêm.
      _reviewTotal = res.items.isEmpty ? current.length : res.total;
      _loadingMore = false;
      safeNotify();
      return true;
    } catch (_) {
      if (isDisposed) return true;
      _loadingMore = false;
      safeNotify();
      return false;
    }
  }

  // ---------------------------------------------------------------- dữ liệu dẫn xuất

  String? get phone => _detail?.phone ?? court.contactPhone;

  /// G17 YC-3: SĐT phụ của chủ sân; ẩn khi rỗng hoặc trùng số chính.
  String? get phone2 {
    final p2 = _detail?.phone2;
    if (p2 == null || p2.trim().isEmpty) return null;
    String digits(String v) => v.replaceAll(RegExp(r'[^0-9]'), '');
    final p1 = phone;
    if (p1 != null && digits(p1) == digits(p2)) return null;
    return p2;
  }

  String? get mapLink => _detail?.mapLink ?? court.mapLink;
  int get reviewCount => _detail?.reviewCount ?? 0;

  /// Điểm TB mới nhất từ chi tiết cơ sở; chưa tải xong thì dùng từ danh sách.
  double get rating => _detail?.rating ?? court.rating;

  /// Ảnh đầu trang = chỉ ảnh bìa (tính riêng); ảnh sân nằm ở mục "Ảnh sân".
  List<String> get images {
    final detailCover = _detail?.coverUrl;
    if (detailCover != null) return [detailCover];
    final cover = court.imageUrl;
    return cover == null ? const [] : [ApiClient.resolveFileUrl(cover)];
  }
}
