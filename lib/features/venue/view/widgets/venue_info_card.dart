import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/shared/map_launcher.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_common.dart';
import 'package:badminton_app/features/venue/viewmodel/venue_detail_viewmodel.dart';

/// Thẻ thông tin đầu trang: tên, chip (điểm, môn, số sân, giá từ), địa chỉ, giờ mở cửa, điện thoại.
class VenueInfoCard extends StatelessWidget {
  final VenueDetailViewModel vm;
  final Court court;
  final VoidCallback onOpenMap;
  final VoidCallback onScrollToReviews;

  const VenueInfoCard({
    super.key,
    required this.vm,
    required this.court,
    required this.onOpenMap,
    required this.onScrollToReviews,
  });

  static final RegExp _phonePattern = RegExp(r'^0\d{9,10}$');
  static bool _isDialable(String phone) =>
      _phonePattern.hasMatch(phone.replaceAll(RegExp(r'[^0-9]'), ''));

  @override
  Widget build(BuildContext context) {
    final phone = vm.phone;
    final phone2 = vm.phone2;
    final rating = vm.detail?.rating ?? court.rating;
    return VenueSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            court.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              VenueChip(
                rating > 0
                    ? '${rating.toStringAsFixed(1)} · ${vm.reviewCount} đánh giá'
                    : 'Chưa có đánh giá',
                icon: Icons.star_rounded,
                onTap: onScrollToReviews,
              ),
              VenueChip(court.sport, icon: Icons.sports_tennis),
              VenueChip('${court.numberOfCourts} sân', icon: Icons.grid_view_rounded),
              if (court.pricePerHour > 0)
                VenueChip('Từ ${formatMoney(court.pricePerHour)}/giờ'),
            ],
          ),
          const Divider(height: 22, color: AppTheme.mintLine),
          _InfoRow(Icons.place_outlined, court.address, onTap: onOpenMap, action: 'Chỉ đường'),
          _InfoRow(Icons.access_time, 'Mở cửa ${court.hoursLabel}'),
          if (phone != null)
            _InfoRow(
              Icons.phone_outlined,
              phone2 != null ? 'Điện thoại: $phone' : phone,
              onTap: _isDialable(phone) ? () => MapLauncher.call(context, phone) : null,
              action: _isDialable(phone) ? 'Gọi' : null,
            ),
          if (phone2 != null)
            _InfoRow(
              Icons.phone_outlined,
              'Điện thoại phụ: $phone2',
              onTap: _isDialable(phone2) ? () => MapLauncher.call(context, phone2) : null,
              action: _isDialable(phone2) ? 'Gọi' : null,
            ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onTap;
  final String? action;

  const _InfoRow(this.icon, this.text, {this.onTap, this.action});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 19, color: AppTheme.primaryColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.ink,
                  decoration: onTap != null && action == null
                      ? TextDecoration.underline
                      : null,
                  decorationColor: AppTheme.primaryColor,
                ),
              ),
            ),
            if (action != null)
              Text(
                action!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primaryColor,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ "Không tải được thông tin chi tiết" (lỗi không phải lỗi kết nối).
class VenueLoadErrorCard extends StatelessWidget {
  final VoidCallback onRetry;

  const VenueLoadErrorCard({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return VenueSectionCard(
      child: Row(
        children: [
          const Icon(Icons.cloud_off, color: AppTheme.hintGrey),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('Không tải được thông tin chi tiết.', style: TextStyle(fontSize: 13)),
          ),
          TextButton(onPressed: onRetry, child: const Text('Thử lại')),
        ],
      ),
    );
  }
}

/// Hàng chip chuyển nhanh: Thông tin / Bảng giá / Đánh giá.
class VenueQuickNav extends StatelessWidget {
  final VoidCallback onInfo;
  final VoidCallback onPrice;
  final VoidCallback onReview;

  const VenueQuickNav({
    super.key,
    required this.onInfo,
    required this.onPrice,
    required this.onReview,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Row(
        children: [
          VenueChip('Thông tin', onTap: onInfo),
          const SizedBox(width: 8),
          VenueChip('Bảng giá', onTap: onPrice),
          const SizedBox(width: 8),
          VenueChip('Đánh giá', onTap: onReview),
        ],
      ),
    );
  }
}
