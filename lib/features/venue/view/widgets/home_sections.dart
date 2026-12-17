import 'package:flutter/material.dart';
import 'package:badminton_app/features/venue/view/widgets/home_palette.dart';

/// Hàng chip "tìm kiếm nhanh" (hiện chỉ có "Sân gần tôi" = cùng chức năng nút định vị).
class HomeQuickSearch extends StatelessWidget {
  final VoidCallback onNearby;

  const HomeQuickSearch({super.key, required this.onNearby});

  @override
  Widget build(BuildContext context) {
    const items = ['Sân gần tôi'];

    return SizedBox(
      height: 62,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 5),
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, index) => const SizedBox(width: 9),
        itemBuilder: (context, index) {
          return InkWell(
            onTap: onNearby,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 15),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: HomePalette.mint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                items[index],
                style: const TextStyle(
                  color: HomePalette.darkGreen,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Thẻ giới thiệu "SÂN CẦU LÔNG".
class HomeSportBanner extends StatelessWidget {
  const HomeSportBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 5),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: HomePalette.mint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Row(
          children: [
            CircleAvatar(
              radius: 25,
              backgroundColor: Colors.white,
              child: Icon(Icons.sports_tennis, size: 30, color: HomePalette.green),
            ),
            SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SÂN CẦU LÔNG',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: HomePalette.darkGreen,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Tìm kiếm và đặt lịch sân cầu lông trực tuyến.',
                    style: TextStyle(color: Colors.black54, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, size: 16, color: HomePalette.green),
          ],
        ),
      ),
    );
  }
}

/// Tiêu đề danh sách sân: "Sân cầu lông gần bạn", dòng "bấm để tắt" khi đang bật gần tôi, số sân, "Xem tất cả".
class HomeSectionTitle extends StatelessWidget {
  final int count;
  final bool nearbyActive;
  final bool sortNearby;
  final VoidCallback onClearNearby;
  final VoidCallback onOpenSearch;

  const HomeSectionTitle({
    super.key,
    required this.count,
    required this.nearbyActive,
    required this.sortNearby,
    required this.onClearNearby,
    required this.onOpenSearch,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sân cầu lông gần bạn',
                  style: TextStyle(
                    color: HomePalette.darkGreen,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (nearbyActive)
                  GestureDetector(
                    onTap: onClearNearby,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        sortNearby
                            ? 'Từ gần tới xa (đường chim bay) · Bấm để tắt'
                            : 'Đang hiện khoảng cách (đường chim bay) · Bấm để tắt',
                        style: const TextStyle(color: Colors.black54, fontSize: 11.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            '$count sân',
            style: const TextStyle(color: HomePalette.green, fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 5),
          TextButton(
            onPressed: onOpenSearch,
            child: const Text('Xem tất cả', style: TextStyle(color: HomePalette.green)),
          ),
        ],
      ),
    );
  }
}
