import 'package:flutter/material.dart';
import 'package:badminton_app/features/venue/view/widgets/home_palette.dart';

/// Thanh tìm kiếm (chạm để mở tab Tìm sân) + nút định vị tròn bên phải.
class HomeSearchBar extends StatelessWidget {
  final VoidCallback onOpenSearch;
  final bool nearbyActive;
  final bool locating;

  /// Bấm nút định vị (hiện khoảng cách, không đổi thứ tự).
  final VoidCallback onLocate;

  const HomeSearchBar({
    super.key,
    required this.onOpenSearch,
    required this.nearbyActive,
    required this.locating,
    required this.onLocate,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 5),
      child: Material(
        color: Colors.white,
        elevation: 3,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: onOpenSearch,
          borderRadius: BorderRadius.circular(15),
          child: SizedBox(
            height: 58,
            child: Padding(
              padding: const EdgeInsets.only(left: 15, right: 6),
              child: Row(
                children: [
                  const Icon(Icons.search, color: HomePalette.green, size: 28),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Tìm kiếm sân cầu lông...',
                      style: TextStyle(color: Colors.grey, fontSize: 15),
                    ),
                  ),
                  _LocateButton(nearbyActive: nearbyActive, locating: locating, onTap: onLocate),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nút định vị: bấm → xin quyền vị trí → hiện khoảng cách tới từng sân.
class _LocateButton extends StatelessWidget {
  final bool nearbyActive;
  final bool locating;
  final VoidCallback onTap;

  const _LocateButton({required this.nearbyActive, required this.locating, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: nearbyActive ? 'Cập nhật lại vị trí' : 'Hiện khoảng cách tới sân',
      child: Material(
        color: nearbyActive ? HomePalette.green : HomePalette.mint,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: locating ? null : onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Center(
              child: locating
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: HomePalette.green,
                      ),
                    )
                  : Icon(
                      Icons.my_location,
                      color: nearbyActive ? Colors.white : HomePalette.green,
                      size: 24,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
