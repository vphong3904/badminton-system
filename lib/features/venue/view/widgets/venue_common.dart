import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';

/// Các mảnh giao diện nhỏ dùng chung trong màn Chi tiết cơ sở (thẻ, chip, tiêu đề mục, khung chờ, sao).

/// Thẻ trắng bo góc chứa một mục. `key` đặt trên thẻ để `Scrollable.ensureVisible` cuộn tới được.
class VenueSectionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets? margin;

  const VenueSectionCard({super.key, required this.child, this.margin});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: margin ?? const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.mintLine),
      ),
      child: child,
    );
  }
}

class VenueChip extends StatelessWidget {
  final String text;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool strong;

  const VenueChip(this.text, {super.key, this.icon, this.onTap, this.strong = false});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: strong ? AppTheme.primaryColor : AppTheme.mintSoft,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: strong ? Colors.white : AppTheme.ink),
              const SizedBox(width: 4),
            ],
            Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: strong ? Colors.white : AppTheme.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VenueSectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const VenueSectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Khung chờ (các thanh xám) trong lúc tải.
class VenueSkeleton extends StatelessWidget {
  final int lines;

  const VenueSkeleton(this.lines, {super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < lines; i++)
          Container(
            height: 12,
            margin: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: AppTheme.mintSoft,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
      ],
    );
  }
}

class VenueStars extends StatelessWidget {
  final int count;
  final double size;

  const VenueStars(this.count, {super.key, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            i <= count ? Icons.star_rounded : Icons.star_outline_rounded,
            size: size,
            color: i <= count ? AppTheme.star : AppTheme.mintLine,
          ),
      ],
    );
  }
}
