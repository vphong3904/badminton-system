import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/shared/model/court_model.dart';

/// Thanh "Chọn ngày và đặt sân" cố định ở đáy màn Chi tiết cơ sở.
class VenueBottomBar extends StatelessWidget {
  final Court court;
  final VoidCallback onBook;

  const VenueBottomBar({super.key, required this.court, required this.onBook});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        14,
        10,
        14,
        10 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppTheme.mintLine)),
      ),
      child: Row(
        children: [
          if (court.pricePerHour > 0)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Từ', style: TextStyle(fontSize: 11.5, color: AppTheme.hintGrey)),
                  Text(
                    '${formatMoney(court.pricePerHour)}/giờ',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: SizedBox(
              height: 46,
              child: FilledButton(
                onPressed: court.isActive ? onBook : null,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(
                  court.isActive ? 'Chọn ngày và đặt sân' : 'Cơ sở tạm ngưng hoạt động',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
