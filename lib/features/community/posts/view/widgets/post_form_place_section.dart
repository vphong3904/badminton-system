import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/posts/model/player_post_action_model.dart';
import 'package:badminton_app/features/community/posts/viewmodel/player_post_form_viewmodel.dart';
import 'package:badminton_app/features/community/view/widgets/detail_common.dart';
import 'package:badminton_app/shared/community/community_ui.dart';

/// Khối "Thời gian & địa điểm" của form bài tìm đồng đội (tách từ player_post_form_screen, R11.2): đơn đặt sân,
/// ngày giờ, cơ sở, sân, chi phí. Đọc state từ [vm]; các thao tác mở hộp chọn do màn cha cấp qua callback.
class PostFormPlaceSection extends StatelessWidget {
  final PlayerPostFormViewModel vm;
  final TextEditingController cost;
  final VoidCallback onPickBooking;
  final VoidCallback onUnlinkBooking;
  final VoidCallback onPickDate;
  final void Function(bool start) onPickTime;
  final VoidCallback onPickFacility;

  const PostFormPlaceSection({
    super.key,
    required this.vm,
    required this.cost,
    required this.onPickBooking,
    required this.onUnlinkBooking,
    required this.onPickDate,
    required this.onPickTime,
    required this.onPickFacility,
  });

  @override
  Widget build(BuildContext context) {
    final locked = vm.orderLocked;
    return FormSection(
      title: 'Thời gian & địa điểm',
      icon: Icons.event_available_outlined,
      children: [
        // 1) Mã đơn (nếu có) nằm trên cùng.
        PickerTile(
          icon: Icons.receipt_long_outlined,
          label: 'Mã đơn đặt sân (nếu có)',
          value: locked
              ? (vm.linked != null ? 'Mã đơn ${vm.linked!.code}' : vm.lockedCode)
              : (vm.bookingsLoading ? 'Đang tải đơn...' : 'Không chọn (chưa đặt sân)'),
          onTap: vm.bookingsLoading ? null : onPickBooking,
        ),
        if (locked) ...[
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: vm.saving ? null : onUnlinkBooking,
              icon: const Icon(Icons.link_off_rounded, size: 18),
              label: const Text('Bỏ chọn đơn'),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.mintSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'Ngày, giờ, cơ sở, sân và chi phí được lấy theo đơn đặt sân đã thanh toán và được duyệt.',
              style: TextStyle(fontSize: 12.5, height: 1.35, color: Color(0xCC1F2937)),
            ),
          ),
        ],
        const SizedBox(height: 10),
        // 2) Ngày + giờ (khóa khi lấy từ đơn).
        PickerTile(
          icon: Icons.calendar_month_outlined,
          label: 'Ngày chơi',
          value: dateText(vm.dateYmd),
          onTap: locked ? null : onPickDate,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: PickerTile(
                icon: Icons.schedule_rounded,
                label: 'Bắt đầu',
                value: postClockText(vm.start),
                onTap: locked ? null : () => onPickTime(true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PickerTile(
                icon: Icons.schedule_rounded,
                label: 'Kết thúc',
                value: postClockText(vm.end),
                onTap: locked ? null : () => onPickTime(false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // 3) Cơ sở: ô tìm chữ, chỉ chọn cơ sở có trong app.
        PickerTile(
          icon: Icons.store_mall_directory_outlined,
          label: locked ? 'Cơ sở (theo đơn)' : 'Cơ sở dự kiến *',
          value: vm.facilityId == null
              ? 'Bấm để tìm và chọn cơ sở'
              : (vm.facilityArea.isEmpty ? vm.facilityName : '${vm.facilityName} · ${vm.facilityArea}'),
          onTap: locked ? null : onPickFacility,
        ),
        // 4) Sân: theo đơn, hoặc chọn sau khi đã chọn cơ sở.
        if (locked && vm.courtText.isNotEmpty) ...[
          const SizedBox(height: 10),
          PickerTile(
            icon: Icons.sports_tennis_outlined,
            label: 'Sân (theo đơn)',
            value: vm.courtText,
            onTap: null,
          ),
        ],
        if (!locked && vm.facilityId != null) ...[
          const SizedBox(height: 12),
          const Text(
            'Sân dự kiến (không bắt buộc)',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.hintGrey),
          ),
          const SizedBox(height: 8),
          _CourtChips(vm: vm),
        ],
        const SizedBox(height: 12),
        // 5) Chi phí: theo đơn (khóa) hoặc chi phí dự kiến (có thể để trống).
        if (locked)
          PickerTile(
            icon: Icons.payments_outlined,
            label: 'Chi phí (theo đơn)',
            value: vm.lockedCost.isEmpty ? PlayerPostFormViewModel.noCostText : vm.lockedCost,
            onTap: null,
          )
        else
          TextFormField(
            controller: cost,
            maxLength: 100,
            decoration: communityInput(
              'Chi phí dự kiến (không bắt buộc)',
              hint: 'VD: 50.000đ/người',
              helper: 'Bỏ trống: hệ thống ghi "${PlayerPostFormViewModel.noCostText}". Chỉ hiển thị, không thu tiền.',
            ),
          ),
      ],
    );
  }
}

class _CourtChips extends StatelessWidget {
  final PlayerPostFormViewModel vm;

  const _CourtChips({required this.vm});

  @override
  Widget build(BuildContext context) {
    if (vm.courtsLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2.2, color: AppTheme.primaryColor),
        ),
      );
    }
    if (vm.courts.isEmpty) {
      return const Text('Cơ sở này chưa có sân hoạt động.', style: TextStyle(color: AppTheme.hintGrey));
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final court in vm.courts)
          FilterChip(
            label: Text(court.name),
            selected: vm.isCourtSelected(court.id),
            showCheckmark: false,
            selectedColor: AppTheme.mintSoft,
            backgroundColor: kNeutralSoft,
            side: BorderSide.none,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w700,
              color: vm.isCourtSelected(court.id) ? AppTheme.primaryColor : AppTheme.hintGrey,
            ),
            onSelected: (v) => vm.toggleCourt(court.id, v),
          ),
      ],
    );
  }
}
