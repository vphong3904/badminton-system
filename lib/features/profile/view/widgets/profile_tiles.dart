import 'package:flutter/material.dart';
import 'package:badminton_app/shared/app_snack.dart';

const profileGreen = Color(0xFF2FA672);

/// Tiêu đề nhóm mục ở màn Tài khoản (vd "ĐẶT SÂN").
class ProfileGroupTitle extends StatelessWidget {
  final String text;

  const ProfileGroupTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: Colors.black54,
          ),
        ),
      );
}

/// Một mục trong danh sách Tài khoản (icon + nhãn + huy hiệu nhỏ + mũi tên).
class ProfileTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;

  const ProfileTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        leading: Icon(icon, color: profileGreen),
        title: Text(label),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFDDF1E5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(badge!, style: const TextStyle(fontSize: 12)),
              ),
            const Icon(Icons.chevron_right),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

/// Mục "Sắp có" (mờ, bấm chỉ hiện thông báo).
class ProfileComingSoonTile extends StatelessWidget {
  final IconData icon;
  final String label;

  const ProfileComingSoonTile({super.key, required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.6,
      child: Card(
        color: Colors.white,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 6),
        child: ListTile(
          leading: Icon(icon, color: Colors.black54),
          title: Text(label),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.black12,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text('Sắp có', style: TextStyle(fontSize: 12)),
          ),
          onTap: () => ScaffoldMessenger.of(context).showSingleSnackBar(
            const SnackBar(duration: kBannerDuration, content: Text('Tính năng này sắp ra mắt, bạn quay lại sau nhé.')),
          ),
        ),
      ),
    );
  }
}
