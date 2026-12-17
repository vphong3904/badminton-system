import 'dart:async';

import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/api_client.dart' show ApiException;
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/location_service.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/features/community/posts/model/player_post_model.dart';

/// Hai bảng chọn dạng bottom sheet cho form tạo bài tìm người (Task 2):
///  - [showBookingPickerSheet]: chọn đơn đặt sân đã thanh toán + đã được duyệt;
///  - [showFacilityPickerSheet]: ô tìm chữ, chỉ chọn được cơ sở có trong hệ thống
///    (cùng kiểu chọn ngân hàng khi đăng ký chủ sân, đổi sang màu xanh mint của app).

String _ddmm(DateTime? d) => d == null
    ? ''
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

Widget _sheetFrame(BuildContext context, {required String title, required Widget child}) {
  final bottom = MediaQuery.of(context).viewInsets.bottom;
  return Padding(
    padding: EdgeInsets.only(bottom: bottom),
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFD1D5DB),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppTheme.hintGrey),
                  ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Chọn đơn đặt sân
// ---------------------------------------------------------------------------

Future<LinkableBooking?> showBookingPickerSheet(
  BuildContext context, {
  required List<LinkableBooking> bookings,
  int? selectedId,
}) {
  return showModalBottomSheet<LinkableBooking>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => _sheetFrame(
      sheetContext,
      title: 'Chọn đơn đặt sân',
      child: bookings.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'Bạn chưa có đơn nào đã thanh toán, đã được chủ sân duyệt và chưa qua giờ chơi.\n'
                  'Bạn vẫn có thể tạo bài và chọn cơ sở dự kiến.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.hintGrey, height: 1.4),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              itemCount: bookings.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final b = bookings[i];
                final picked = b.id == selectedId;
                final disabled = b.alreadyHasPost && !picked;
                return Opacity(
                  opacity: disabled ? 0.5 : 1,
                  child: CommunityCard(
                    color: picked ? AppTheme.mintSoft : Colors.white,
                    onTap: disabled ? null : () => Navigator.pop(sheetContext, b),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Mã đơn ${b.code}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  color: AppTheme.ink,
                                ),
                              ),
                            ),
                            if (disabled) const MiniTag('Đã có bài'),
                            if (picked) const MiniTag('Đang chọn', highlight: true),
                          ],
                        ),
                        const SizedBox(height: 8),
                        MetaLine(Icons.store_mall_directory_outlined, b.facilityName),
                        const SizedBox(height: 4),
                        MetaLine(
                          Icons.event_outlined,
                          '${_ddmm(b.date)} · ${b.startTime}–${b.endTime}',
                        ),
                        const SizedBox(height: 4),
                        MetaLine(Icons.sports_tennis_outlined, b.courtNames),
                        const SizedBox(height: 4),
                        MetaLine(Icons.payments_outlined, b.costText),
                      ],
                    ),
                  ),
                );
              },
            ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Tìm và chọn cơ sở
// ---------------------------------------------------------------------------

/// Hàm tìm cơ sở theo từ khóa + vị trí (ViewModel của form cung cấp, vd `PlayerPostFormViewModel.searchFacilities`).
typedef FacilitySearch = Future<List<CommunityFacility>> Function({
  String? query,
  double? latitude,
  double? longitude,
});

Future<CommunityFacility?> showFacilityPickerSheet(
  BuildContext context, {
  int? selectedId,
  required FacilitySearch search,
}) {
  return showModalBottomSheet<CommunityFacility>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => _sheetFrame(
      sheetContext,
      title: 'Chọn cơ sở',
      child: _FacilitySearchBody(selectedId: selectedId, search: search),
    ),
  );
}

class _FacilitySearchBody extends StatefulWidget {
  final int? selectedId;
  final FacilitySearch search;
  const _FacilitySearchBody({this.selectedId, required this.search});

  @override
  State<_FacilitySearchBody> createState() => _FacilitySearchBodyState();
}

class _FacilitySearchBodyState extends State<_FacilitySearchBody> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<CommunityFacility> _items = const [];
  bool _loading = true;
  String? _error;
  int _requestId = 0;
  UserLocation? _location;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    _init();
  }

  Future<void> _init() async {
    // Vị trí chỉ để xếp cơ sở gần bạn lên trước; không có cũng không sao.
    _location = await LocationService.tryGetLocation();
    if (mounted) _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search() async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.search(
        query: _controller.text,
        latitude: _location?.latitude,
        longitude: _location?.longitude,
      );
      if (!mounted || id != _requestId) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _loading = false;
        _error = 'Chưa tải được danh sách cơ sở. Vui lòng thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: communityInput('Nhập tên cơ sở, quận/huyện, địa chỉ...').copyWith(
              prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.hintGrey),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: _controller.clear,
                      icon: const Icon(Icons.close_rounded, size: 18, color: AppTheme.hintGrey),
                    ),
            ),
          ),
        ),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppTheme.primaryColor));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.hintGrey)),
              const SizedBox(height: 12),
              TextButton(onPressed: _search, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Không tìm thấy cơ sở phù hợp.\nChỉ chọn được cơ sở đã có trong ứng dụng.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.hintGrey, height: 1.4),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      itemCount: _items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final f = _items[i];
        final picked = f.id == widget.selectedId;
        final km = f.distanceKm;
        return CommunityCard(
          color: picked ? AppTheme.mintSoft : Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          onTap: () => Navigator.pop(context, f),
          child: Row(
            children: [
              const IconTile(icon: Icons.store_mall_directory_outlined, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: AppTheme.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      f.address.isEmpty ? f.areaText : '${f.address}, ${f.areaText}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: AppTheme.hintGrey),
                    ),
                  ],
                ),
              ),
              if (km != null) ...[
                const SizedBox(width: 8),
                MiniTag('${km.toStringAsFixed(1).replaceAll('.', ',')} km', highlight: true),
              ],
              if (picked) ...[
                const SizedBox(width: 6),
                const Icon(Icons.check_circle_rounded, color: AppTheme.primaryColor),
              ],
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Chọn lý do xóa bài / xóa nhóm
// ---------------------------------------------------------------------------

/// Trả về 'du_nguoi' (xóa vì đủ người) hoặc 'huy_bo' (xóa vì hủy bỏ); null nếu người dùng đóng bảng.
Future<String?> showCloseReasonSheet(BuildContext context, {required bool team}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              team ? 'Xóa nhóm vì lý do nào?' : 'Xóa bài vì lý do nào?',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.ink),
            ),
            const SizedBox(height: 4),
            Text(
              team
                  ? 'Nhóm sẽ biến mất khỏi danh sách và phòng chat chuyển sang chỉ xem.'
                  : 'Bài sẽ biến mất khỏi danh sách và phòng chat chuyển sang chỉ xem.',
              style: const TextStyle(fontSize: 12.5, color: AppTheme.hintGrey, height: 1.35),
            ),
            const SizedBox(height: 14),
            CommunityCard(
              onTap: () => Navigator.pop(sheetContext, 'du_nguoi'),
              child: const Row(
                children: [
                  IconTile(icon: Icons.groups_2_outlined),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Xóa vì đã đủ người',
                      style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.ink),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            CommunityCard(
              onTap: () => Navigator.pop(sheetContext, 'huy_bo'),
              child: const Row(
                children: [
                  IconTile(icon: Icons.cancel_outlined),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Xóa vì hủy bỏ',
                      style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.ink),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
