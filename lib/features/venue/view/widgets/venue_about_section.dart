import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/venue/model/venue_detail_model.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_common.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_gallery.dart';
import 'package:badminton_app/features/venue/viewmodel/venue_detail_viewmodel.dart';

/// Mục "Giới thiệu" + "Các sân" + "Ảnh sân".
class VenueAboutSection extends StatelessWidget {
  final VenueDetailViewModel vm;

  const VenueAboutSection({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final desc = vm.detail?.description;
    final courts = vm.detail?.courts ?? const <VenueCourt>[];
    if (vm.loading && desc == null) {
      return const VenueSectionCard(child: VenueSkeleton(3));
    }
    final courtImages = vm.detail?.courtImageUrls ?? const <String>[];
    if (desc == null && courts.isEmpty && courtImages.isEmpty) {
      return const SizedBox.shrink();
    }
    return VenueSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (desc != null) ...[
            const VenueSectionTitle('Giới thiệu'),
            Text(
              desc,
              maxLines: vm.descExpanded ? null : 3,
              overflow: vm.descExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, height: 1.4, color: AppTheme.ink),
            ),
            if (desc.length > 120)
              GestureDetector(
                onTap: vm.toggleDescExpanded,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    vm.descExpanded ? 'Thu gọn' : 'Xem thêm',
                    style: const TextStyle(
                      color: AppTheme.primaryColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 14),
          ],
          if (courts.isNotEmpty) ...[
            VenueSectionTitle('Các sân (${courts.length})'),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [for (final c in courts) VenueChip(c.name)],
            ),
          ],
          // Chủ sân không thêm ảnh sân → không hiện mục này.
          if (courtImages.isNotEmpty) ...[
            SizedBox(height: courts.isNotEmpty ? 14 : 0),
            VenueSectionTitle('Ảnh sân (${courtImages.length})'),
            _CourtImageStrip(courtImages),
          ],
        ],
      ),
    );
  }
}

/// Dải ảnh chi tiết sân (vuốt ngang); chạm để xem toàn màn hình.
class _CourtImageStrip extends StatelessWidget {
  final List<String> urls;

  const _CourtImageStrip(this.urls);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          return GestureDetector(
            // Chỉ vuốt giữa các ảnh sân; ảnh bìa tính riêng ở đầu trang.
            onTap: () => openVenueFullscreen(context, urls, i),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 128,
                child: Image.network(
                  urls[i],
                  fit: BoxFit.cover,
                  cacheWidth: 400,
                  loadingBuilder: (_, child, p) =>
                      p == null ? child : Container(color: AppTheme.mintSoft),
                  errorBuilder: (_, _, _) => Container(
                    color: AppTheme.mintSoft,
                    child: const Icon(Icons.broken_image, color: AppTheme.hintGrey),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Mục "Tiện ích" (gắn cứng: áp dụng cho mọi cơ sở, chưa lấy từ API).
class VenueAmenitiesSection extends StatelessWidget {
  const VenueAmenitiesSection({super.key});

  static const List<({IconData icon, String label})> _amenities = [
    (icon: Icons.wifi, label: 'Wifi miễn phí'),
    (icon: Icons.local_parking, label: 'Bãi giữ xe'),
    (icon: Icons.ac_unit, label: 'Điều hòa'),
    (icon: Icons.water_drop_outlined, label: 'Nước uống'),
    (icon: Icons.shower_outlined, label: 'Phòng tắm'),
    (icon: Icons.wc, label: 'Nhà vệ sinh'),
    (icon: Icons.checkroom, label: 'Phòng thay đồ'),
    (icon: Icons.storefront_outlined, label: 'Cho thuê vợt, bán cầu'),
  ];

  @override
  Widget build(BuildContext context) {
    return VenueSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const VenueSectionTitle('Tiện ích'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in _amenities) VenueChip(a.label, icon: a.icon),
            ],
          ),
        ],
      ),
    );
  }
}
