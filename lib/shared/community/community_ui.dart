import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:badminton_app/core/theme/app_theme.dart';

/// Bộ thành phần giao diện dùng chung cho Cộng đồng + Chat.
///
/// Ngôn ngữ thiết kế bám theo màn Thanh toán và hộp thông báo của app:
///  - thẻ trắng bo 16, đổ bóng nhẹ ([kCardShadow]);
///  - ô biểu tượng vuông bo 10 nền xanh nhạt ([IconTile]);
///  - thanh hành động cố định ở đáy, nền trắng có bóng ([BottomActionBar]);
///  - nút cao 48 bo 14, huy hiệu trạng thái dạng viên thuốc ([StatusPill]).
const List<BoxShadow> kCardShadow = [
  BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 3)),
];

/// Nền trung tính cho chip/huy hiệu "không nhấn".
const Color kNeutralSoft = Color(0xFFF1F3F5);

// ---------------------------------------------------------------------------
// AppBar
// ---------------------------------------------------------------------------

/// AppBar xanh, chữ trắng như màn Thanh toán.
AppBar communityAppBar({
  Widget? title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  double? titleSpacing,
}) {
  return AppBar(
    backgroundColor: AppTheme.primaryColor,
    foregroundColor: Colors.white,
    elevation: 0,
    scrolledUnderElevation: 0,
    systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: Colors.transparent,
    ),
    titleSpacing: titleSpacing,
    title: title,
    actions: actions,
    bottom: bottom,
    titleTextStyle: const TextStyle(
      color: Colors.white,
      fontSize: 17,
      fontWeight: FontWeight.w700,
    ),
    iconTheme: const IconThemeData(color: Colors.white),
    actionsIconTheme: const IconThemeData(color: Colors.white),
  );
}

// ---------------------------------------------------------------------------
// Thẻ + ô biểu tượng
// ---------------------------------------------------------------------------

class CommunityCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color color;

  const CommunityCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: color,
        borderRadius: radius,
        boxShadow: kCardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Ô vuông bo 10 nền xanh nhạt chứa biểu tượng (giống dòng thông tin ở màn Thanh toán).
class IconTile extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color background;
  final Color color;

  const IconTile({
    super.key,
    required this.icon,
    this.size = 36,
    this.background = AppTheme.mintSoft,
    this.color = AppTheme.primaryColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(icon, color: color, size: size * 0.53),
    );
  }
}

/// Một dòng thông tin: ô biểu tượng + nhãn nhỏ + giá trị đậm.
class InfoTileRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const InfoTileRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: AppTheme.hintGrey,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: const TextStyle(
                    color: AppTheme.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Dòng thông tin gọn trong thẻ danh sách.
class MetaLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const MetaLine(this.icon, this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        Icon(icon, size: 15, color: AppTheme.hintGrey),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, color: AppTheme.hintGrey),
          ),
        ),
      ],
    );
  }
}

/// Chip nhỏ (trình độ, chi phí, vai trò...).
class MiniTag extends StatelessWidget {
  final IconData? icon;
  final String text;
  final bool highlight;

  const MiniTag(this.text, {super.key, this.icon, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final fg = highlight ? AppTheme.primaryColor : AppTheme.hintGrey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: highlight ? AppTheme.mintSoft : kNeutralSoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: highlight ? AppTheme.ink : AppTheme.hintGrey,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Huy hiệu trạng thái
// ---------------------------------------------------------------------------

enum PillTone { success, warning, danger, muted }

class StatusPill extends StatelessWidget {
  final String text;
  final PillTone tone;

  const StatusPill(this.text, {super.key, this.tone = PillTone.success});

  @override
  Widget build(BuildContext context) {
    final Color dot;
    final Color bg;
    switch (tone) {
      case PillTone.success:
        dot = AppTheme.primaryColor;
        bg = AppTheme.mintSoft;
      case PillTone.warning:
        dot = AppTheme.warning;
        bg = AppTheme.warningSoft;
      case PillTone.danger:
        dot = AppTheme.danger;
        bg = AppTheme.dangerSoft;
      case PillTone.muted:
        dot = AppTheme.hintGrey;
        bg = kNeutralSoft;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nhãn + màu cho trạng thái bài tìm người (`trangThai` từ API).
({String label, PillTone tone}) postStatusInfo(String status) {
  switch (status) {
    case 'full':
      return (label: 'Hết chỗ', tone: PillTone.warning);
    case 'closed':
      return (label: 'Đã đóng tuyển', tone: PillTone.muted);
    case 'ended':
      return (label: 'Đã kết thúc', tone: PillTone.muted);
    case 'cancelled':
      return (label: 'Đã hủy', tone: PillTone.danger);
    case 'hidden':
    case 'removed':
      return (label: 'Đã gỡ', tone: PillTone.danger);
    default:
      return (label: 'Đang tuyển', tone: PillTone.success);
  }
}

/// Nhãn + màu cho trạng thái đội nhóm.
({String label, PillTone tone}) teamStatusInfo(String status) {
  switch (status) {
    case 'active':
      return (label: 'Đang hoạt động', tone: PillTone.success);
    case 'disbanded':
      return (label: 'Đã giải tán', tone: PillTone.muted);
    case 'hidden':
    case 'removed':
      return (label: 'Đã gỡ', tone: PillTone.danger);
    default:
      return (label: status.isEmpty ? 'Đang hoạt động' : status, tone: PillTone.muted);
  }
}

// ---------------------------------------------------------------------------
// Avatar + thẻ ngày
// ---------------------------------------------------------------------------

class CommunityAvatar extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final double radius;
  final IconData? icon;

  const CommunityAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.radius = 22,
    this.icon,
  });

  static const List<Color> _backgrounds = [
    Color(0xFFDDF1E5),
    Color(0xFFD5EEE9),
    Color(0xFFE4F1D9),
    Color(0xFFD9ECF2),
  ];
  static const List<Color> _foregrounds = [
    Color(0xFF1E7F57),
    Color(0xFF1B7F78),
    Color(0xFF4F7F1F),
    Color(0xFF2A7A8C),
  ];

  String get _initial {
    final parts = name.trim().split(RegExp(r'\s+'));
    final word = parts.isEmpty ? '' : parts.last;
    if (word.isEmpty) return '?';
    return String.fromCharCode(word.runes.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final hash = name.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff);
    final bg = _backgrounds[hash % _backgrounds.length];
    final fg = _foregrounds[hash % _foregrounds.length];
    final size = radius * 2;

    Widget fallback() => icon != null
        ? Icon(icon, size: radius * 1.05, color: fg)
        : Text(
            _initial,
            style: TextStyle(
              fontSize: radius * 0.85,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          );

    final url = imageUrl;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: (url == null || url.isEmpty)
          ? fallback()
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => fallback(),
            ),
    );
  }
}

/// Thẻ ngày: thứ + ngày + tháng, dùng ở bài tìm người.
class DateTile extends StatelessWidget {
  final DateTime? date;

  /// Bản gọn 40 dp cho item danh sách (G11.H3): chỉ thứ + ngày.
  final bool compact;

  const DateTile({super.key, required this.date, this.compact = false});

  static const List<String> _weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  @override
  Widget build(BuildContext context) {
    final d = date;
    if (compact) {
      return Container(
        width: 40,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTheme.mintSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: d == null
            ? const Icon(Icons.event_outlined, color: AppTheme.primaryColor, size: 22)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _weekdays[d.weekday - 1],
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppTheme.primaryColor),
                  ),
                  Text(
                    '${d.day}/${d.month}',
                    style: const TextStyle(fontSize: 12.5, height: 1.1, fontWeight: FontWeight.w800, color: AppTheme.ink),
                  ),
                ],
              ),
      );
    }
    return Container(
      width: 54,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.mintSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: d == null
          ? const Icon(Icons.event_outlined, color: AppTheme.primaryColor, size: 26)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _weekdays[d.weekday - 1],
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryColor,
                  ),
                ),
                Text(
                  '${d.day}',
                  style: const TextStyle(
                    fontSize: 21,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                  ),
                ),
                Text(
                  'Thg ${d.month}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.hintGrey,
                  ),
                ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Thanh sức chứa
// ---------------------------------------------------------------------------

class CapacityBar extends StatelessWidget {
  final int current;
  final int total;
  final String unit;

  const CapacityBar({
    super.key,
    required this.current,
    required this.total,
    this.unit = 'người',
  });

  @override
  Widget build(BuildContext context) {
    final safeTotal = total <= 0 ? 1 : total;
    final ratio = (current / safeTotal).clamp(0.0, 1.0).toDouble();
    final left = (total - current).clamp(0, total <= 0 ? 0 : total).toInt();
    final full = total > 0 && left == 0;
    final accent = full ? AppTheme.warning : AppTheme.primaryColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.groups_2_outlined, size: 16, color: AppTheme.hintGrey),
            const SizedBox(width: 6),
            Text(
              '$current/$total $unit',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
            ),
            const Spacer(),
            Text(
              full ? 'Đã đủ' : 'Còn $left chỗ',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: ratio),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 6,
              backgroundColor: AppTheme.mintSoft,
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Chuyển đổi dạng viên thuốc + hiệu ứng xuất hiện
// ---------------------------------------------------------------------------

/// Công tắc 2–3 lựa chọn dạng viên thuốc, có hiệu ứng trượt mượt.
class PillSwitch extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  const PillSwitch({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: kCardShadow,
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? AppTheme.primaryColor : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 220),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: i == index ? Colors.white : AppTheme.hintGrey,
                    ),
                    child: Text(labels[i]),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Phần tử trong danh sách hiện dần + trượt lên. Phần tử càng thấp càng chậm
/// nên tạo hiệu ứng nối tiếp mà không cần hẹn giờ.
class FadeSlideIn extends StatelessWidget {
  final int index;
  final Widget child;

  const FadeSlideIn({super.key, required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    if (index > 7) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 300 + index * 55),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

// ---------------------------------------------------------------------------
// Trạng thái: đang tải / trống / lỗi
// ---------------------------------------------------------------------------

/// Khung xương nhấp nháy khi đang tải danh sách.
class SkeletonList extends StatefulWidget {
  final int count;

  const SkeletonList({super.key, this.count = 4});

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final color = Color.lerp(
          const Color(0xFFE3EEE7),
          const Color(0xFFF1F7F3),
          _controller.value,
        )!;
        Widget bar(double width, double height) => Container(
              width: width,
              height: height,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(6),
              ),
            );
        return ListView.builder(
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: widget.count,
          itemBuilder: (context, index) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: kCardShadow,
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 64,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(double.infinity, 14),
                      const SizedBox(height: 9),
                      bar(150, 11),
                      const SizedBox(height: 7),
                      bar(100, 11),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Màn trạng thái (trống / lỗi / cần đăng nhập): huy hiệu tròn 2 lớp như hộp thông báo.
class CommunityStateView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const CommunityStateView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppTheme.mintSoft.withValues(alpha: 0.55),
                shape: BoxShape.circle,
              ),
              child: Container(
                width: 60,
                height: 60,
                decoration: const BoxDecoration(
                  color: AppTheme.mintSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 30, color: AppTheme.primaryColor),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                height: 1.25,
                color: AppTheme.ink,
              ),
            ),
            if (message != null && message!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: AppTheme.hintGrey,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              SizedBox(
                width: 200,
                child: CommunityButton(label: actionLabel!, onPressed: onAction),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Nút + thanh hành động đáy
// ---------------------------------------------------------------------------

enum CommunityButtonStyle { primary, danger, outline, dangerOutline }

class CommunityButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final CommunityButtonStyle style;
  final bool busy;
  final double height;

  const CommunityButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.style = CommunityButtonStyle.primary,
    this.busy = false,
    this.height = 48,
  });

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final outlined = style == CommunityButtonStyle.outline ||
        style == CommunityButtonStyle.dangerOutline;
    final Color fg;
    final Color bg;
    switch (style) {
      case CommunityButtonStyle.primary:
        fg = Colors.white;
        bg = AppTheme.primaryColor;
      case CommunityButtonStyle.danger:
        fg = Colors.white;
        bg = AppTheme.danger;
      case CommunityButtonStyle.outline:
        fg = AppTheme.ink;
        bg = Colors.white;
      case CommunityButtonStyle.dangerOutline:
        fg = AppTheme.danger;
        bg = Colors.white;
    }

    final content = busy
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 19, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: onPressed == null && !busy ? null : fg,
                  ),
                ),
              ),
            ],
          );

    final handler = busy ? null : onPressed;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: outlined
          ? OutlinedButton(
              onPressed: handler,
              style: OutlinedButton.styleFrom(
                foregroundColor: fg,
                backgroundColor: bg,
                disabledForegroundColor: busy ? fg : null,
                shape: shape,
                side: BorderSide(
                  color: style == CommunityButtonStyle.dangerOutline
                      ? AppTheme.danger.withValues(alpha: 0.5)
                      : AppTheme.fieldBorder,
                  width: 1.2,
                ),
              ),
              child: content,
            )
          : FilledButton(
              onPressed: handler,
              style: FilledButton.styleFrom(
                backgroundColor: bg,
                foregroundColor: fg,
                disabledBackgroundColor: busy ? bg : null,
                disabledForegroundColor: busy ? fg : null,
                elevation: 0,
                shape: shape,
              ),
              child: content,
            ),
    );
  }
}

/// Thanh hành động cố định ở đáy: nền trắng, bóng hắt lên (giống màn Thanh toán).
class BottomActionBar extends StatelessWidget {
  final Widget child;

  const BottomActionBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, -2)),
        ],
      ),
      child: SafeArea(top: false, child: child),
    );
  }
}

// ---------------------------------------------------------------------------
// Biểu mẫu
// ---------------------------------------------------------------------------

/// Khối nhóm các ô nhập, có tiêu đề + ô biểu tượng.
class FormSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const FormSection({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return CommunityCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon: icon, size: 32),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// Ô nhập kiểu tô nền: dùng chung cho mọi form cộng đồng.
InputDecoration communityInput(
  String label, {
  String? hint,
  String? helper,
}) {
  OutlineInputBorder border([Color? color, double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: color == null
            ? BorderSide.none
            : BorderSide(color: color, width: width),
      );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helper,
    helperMaxLines: 3,
    counterText: '',
    filled: true,
    fillColor: AppTheme.backgroundColor,
    labelStyle: const TextStyle(color: AppTheme.hintGrey),
    floatingLabelStyle: const TextStyle(
      color: AppTheme.primaryColor,
      fontWeight: FontWeight.w600,
    ),
    hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: border(),
    enabledBorder: border(),
    focusedBorder: border(AppTheme.primaryColor, 1.4),
    errorBorder: border(AppTheme.danger),
    focusedErrorBorder: border(AppTheme.danger, 1.4),
  );
}

/// Ô chọn (ngày, giờ...): nhãn nhỏ + giá trị đậm + mũi tên.
class PickerTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  /// null = ô bị khóa (vd ngày/giờ/cơ sở lấy từ đơn đặt sân), không bấm được.
  final VoidCallback? onTap;

  const PickerTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    return Material(
      color: AppTheme.backgroundColor,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              IconTile(icon: icon, size: 32, background: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.hintGrey),
                    ),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                onTap == null ? Icons.lock_outline_rounded : Icons.chevron_right_rounded,
                color: AppTheme.hintGrey,
                size: onTap == null ? 18 : 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thẻ chọn một trong nhiều phương án (thay RadioListTile).
class OptionCard extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const OptionCard({
    super.key,
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: selected ? AppTheme.mintSoft : Colors.white,
        borderRadius: radius,
        border: Border.all(
          color: selected ? AppTheme.primaryColor : AppTheme.fieldBorder,
          width: selected ? 1.6 : 1.2,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                IconTile(
                  icon: icon,
                  size: 38,
                  background: selected ? Colors.white : AppTheme.mintSoft,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: AppTheme.hintGrey,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? AppTheme.primaryColor : AppTheme.fieldBorder,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiêu đề nhỏ của một khối trong màn chi tiết.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Item danh sách gọn (G11.H3, NGHIEP_VU_G11 §11)
// ---------------------------------------------------------------------------

/// Item gọn dùng chung cho 3 tab Cộng đồng: ảnh/ô ngày 40 dp + tiêu đề 1 dòng + 1 dòng chính + 1 dòng meta
/// (cao ≈ 72–80 dp). Không ảnh bìa lớn, không mô tả dài, không thanh sức chứa — chi tiết xem ở màn chi tiết.
class CompactListItem extends StatelessWidget {
  final Widget leading;
  final String title;

  /// Dòng chính thứ 2 (vd giờ · khu vực).
  final String subtitle;

  /// Dòng meta cuối (vd trình độ · chỗ còn · chi phí).
  final String meta;

  final Widget? trailing;
  final VoidCallback? onTap;
  final int index;

  const CompactListItem({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.meta,
    this.trailing,
    this.onTap,
    this.index = 0,
  });

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      index: index,
      child: CommunityCard(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        onTap: onTap,
        child: Row(
          children: [
            leading,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14.5, height: 1.25, fontWeight: FontWeight.w800, color: AppTheme.ink),
                  ),
                  if (subtitle.trim().isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, height: 1.3, color: AppTheme.ink),
                    ),
                  if (meta.trim().isNotEmpty)
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, height: 1.3, color: AppTheme.hintGrey),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Card danh sách đầy đủ thông tin (Task 2) — dùng chung cho Bài đăng và Đội nhóm
// ---------------------------------------------------------------------------

/// Bố cục chung: ảnh/avatar bên trái, tiêu đề nổi bật (tối đa 2 dòng), các dòng phụ ([MetaLine])
/// và thẻ nhỏ ([MiniTag]) bên dưới. Cao khoảng 190–210 dp để một màn hình thấy khoảng 3 card.
class CommunityListCard extends StatelessWidget {
  final Widget leading;
  final String title;
  final List<Widget> metaLines;
  final List<Widget> tags;
  final VoidCallback? onTap;
  final int index;
  /// Nút phụ bên phải (vd. mở phòng chat ở tab "Của tôi").
  final Widget? trailing;

  const CommunityListCard({
    super.key,
    required this.leading,
    required this.title,
    required this.metaLines,
    required this.tags,
    this.onTap,
    this.index = 0,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      index: index,
      child: CommunityCard(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final line in metaLines) ...[
                    line,
                    const SizedBox(height: 5),
                  ],
                  const SizedBox(height: 3),
                  Wrap(spacing: 6, runSpacing: 6, children: tags),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 6),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Ảnh vuông bo góc 72 dp (ảnh bìa); không có ảnh thì hiện [fallback].
class CommunityThumb extends StatelessWidget {
  final String? imageUrl;
  final Widget fallback;
  final double size;

  const CommunityThumb({
    super.key,
    required this.imageUrl,
    required this.fallback,
    this.size = 72,
  });

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: size,
        height: size,
        child: (url == null || url.isEmpty)
            ? fallback
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => fallback,
              ),
      ),
    );
  }
}

/// Chân danh sách khi tải thêm trang tiếp theo.
class LoadMoreFooter extends StatelessWidget {
  final bool loading;
  final bool hasMore;

  const LoadMoreFooter({super.key, required this.loading, required this.hasMore});

  @override
  Widget build(BuildContext context) {
    if (!loading && !hasMore) return const SizedBox(height: 8);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: AppTheme.primaryColor),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}
