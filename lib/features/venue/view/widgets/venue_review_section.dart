import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/venue/model/venue_detail_model.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_common.dart';
import 'package:badminton_app/features/venue/viewmodel/venue_detail_viewmodel.dart';
import 'package:badminton_app/shared/model/court_model.dart';

/// Mục "Đánh giá": điểm trung bình, 3 bình luận đầu, "Xem tất cả" / "Xem thêm".
class VenueReviewSection extends StatelessWidget {
  final VenueDetailViewModel vm;
  final Court court;

  /// Bấm "Xem thêm" (tải trang tiếp theo; màn hình tự hiện SnackBar nếu lỗi).
  final VoidCallback onLoadMore;

  const VenueReviewSection({
    super.key,
    required this.vm,
    required this.court,
    required this.onLoadMore,
  });

  @override
  Widget build(BuildContext context) {
    // Điểm TB mới nhất từ chi tiết cơ sở; chưa tải xong thì dùng từ danh sách.
    final rating = vm.detail?.rating ?? court.rating;
    final reviews = vm.reviews ?? const <VenueReview>[];
    final visible = vm.showAllReviews ? reviews : reviews.take(3).toList();

    return VenueSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VenueSectionTitle(
            'Đánh giá',
            trailing: TextButton.icon(
              onPressed: () => showWriteReviewHint(context),
              icon: const Icon(Icons.edit_outlined, size: 17),
              label: const Text('Viết đánh giá'),
            ),
          ),
          Row(
            children: [
              Text(
                rating > 0 ? rating.toStringAsFixed(1) : '–',
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VenueStars(rating.round(), size: 20),
                  const SizedBox(height: 2),
                  Text(
                    vm.reviewCount > 0 ? '${vm.reviewCount} lượt đánh giá' : 'Chưa có lượt đánh giá',
                    style: const TextStyle(fontSize: 12.5, color: AppTheme.hintGrey),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 24, color: AppTheme.mintLine),
          if (vm.reviewsLoading && vm.reviews == null)
            const VenueSkeleton(3)
          else if (vm.reviewsFailed)
            Row(
              children: [
                const Expanded(child: Text('Không tải được đánh giá.')),
                TextButton(
                  onPressed: () => vm.loadReviews(force: true),
                  child: const Text('Thử lại'),
                ),
              ],
            )
          else if (reviews.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Chưa có bình luận nào. Hãy là người đầu tiên đánh giá sân này!',
                style: TextStyle(color: AppTheme.hintGrey),
              ),
            )
          else ...[
            for (var i = 0; i < visible.length; i++) ...[
              if (i > 0) const Divider(height: 20, color: AppTheme.mintLine),
              _ReviewTile(visible[i]),
            ],
            if (vm.reviewTotal > 3 || reviews.length > 3)
              Row(
                children: [
                  TextButton(
                    onPressed: vm.toggleShowAllReviews,
                    child: Text(
                      vm.showAllReviews
                          ? 'Thu gọn'
                          : 'Xem tất cả ${vm.reviewTotal > reviews.length ? vm.reviewTotal : reviews.length} bình luận',
                    ),
                  ),
                  const Spacer(),
                  if (vm.showAllReviews && reviews.length < vm.reviewTotal)
                    TextButton(
                      onPressed: vm.loadingMore ? null : onLoadMore,
                      child: vm.loadingMore
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Xem thêm'),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// Hướng dẫn "chỉ đánh giá sau khi đã chơi xong" (nút "Viết đánh giá" ở đầu mục).
void showWriteReviewHint(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Viết đánh giá',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Để đảm bảo đánh giá thật, bạn chỉ có thể đánh giá sau khi đã chơi xong. '
            'Vào "Lịch đặt sân của tôi" → mở đơn đã hoàn thành → bấm "Đánh giá sân".',
            style: TextStyle(color: AppTheme.hintGrey, height: 1.4),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đã hiểu'),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ReviewTile extends StatelessWidget {
  final VenueReview r;

  const _ReviewTile(this.r);

  @override
  Widget build(BuildContext context) {
    final initial = r.author.trim().isEmpty ? '?' : r.author.trim()[0].toUpperCase();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: AppTheme.mintSoft,
          child: Text(
            initial,
            style: const TextStyle(
              color: AppTheme.primaryColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (r.date != null)
                    Text(
                      r.date!,
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.hintGrey),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              VenueStars(r.stars, size: 15),
              if (r.content != null) ...[
                const SizedBox(height: 4),
                Text(r.content!, style: const TextStyle(height: 1.35)),
              ],
              if (r.ownerReply != null) _OwnerReply(r),
            ],
          ),
        ),
      ],
    );
  }
}

class _OwnerReply extends StatelessWidget {
  final VenueReview r;

  const _OwnerReply(this.r);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.backgroundColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.storefront_outlined, size: 15, color: AppTheme.primaryColor),
              const SizedBox(width: 6),
              const Text(
                'Phản hồi từ chủ sân',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              if (r.ownerReplyDate != null) ...[
                const Spacer(),
                Text(
                  r.ownerReplyDate!,
                  style: const TextStyle(fontSize: 11.5, color: AppTheme.hintGrey),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            r.ownerReply!,
            style: const TextStyle(fontSize: 12.5, height: 1.35, color: AppTheme.hintGrey),
          ),
        ],
      ),
    );
  }
}
