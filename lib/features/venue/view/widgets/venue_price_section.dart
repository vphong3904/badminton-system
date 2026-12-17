import 'package:flutter/material.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/venue/model/venue_detail_model.dart';
import 'package:badminton_app/features/venue/view/widgets/venue_common.dart';
import 'package:badminton_app/features/venue/viewmodel/venue_detail_viewmodel.dart';
import 'package:badminton_app/shared/model/court_model.dart';

/// Mục "Bảng giá sân": chọn thứ (T2…CN) → bảng khung giờ × (vãng lai, cố định).
class VenuePriceSection extends StatelessWidget {
  final VenueDetailViewModel vm;
  final Court court;

  const VenuePriceSection({super.key, required this.vm, required this.court});

  @override
  Widget build(BuildContext context) {
    return VenueSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const VenueSectionTitle('Bảng giá sân'),
          _body(),
        ],
      ),
    );
  }

  Widget _body() {
    if (vm.loading || vm.pricesLoading) return const VenueSkeleton(4);
    if (vm.pricesFailed) {
      return Row(
        children: [
          const Expanded(child: Text('Không tải được bảng giá.')),
          TextButton(onPressed: vm.loadPrices, child: const Text('Thử lại')),
        ],
      );
    }
    final rows = vm.prices ?? const <PriceRow>[];
    if (rows.isEmpty) {
      return Text(
        court.pricePerHour > 0
            ? 'Giá từ ${formatMoney(court.pricePerHour)}/giờ. Bảng giá chi tiết đang được cập nhật.'
            : 'Chủ sân chưa cập nhật bảng giá.',
        style: const TextStyle(color: AppTheme.hintGrey),
      );
    }

    // Mỗi thứ có bảng giá riêng: chỉ lấy các dòng của đúng thứ đang chọn.
    final shown = rows.where((r) => r.appliesTo(vm.priceDay)).toList();

    // Gom theo khung giờ: mỗi khung có giá vãng lai + giá cố định.
    final slots = <String, Map<String, int>>{};
    for (final r in shown) {
      slots.putIfAbsent('${r.start}|${r.end}', () => {})[r.customerType] = r.pricePerHour;
    }
    final keys = slots.keys.toList()..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Bấm một thứ bất kỳ để xem giá của thứ đó.
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              for (var d = 1; d <= 7; d++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: d == 7 ? 0 : 5),
                    child: _DayTab(
                      d == 7 ? 'CN' : 'T${d + 1}',
                      selected: vm.priceDay == d,
                      onTap: () => vm.setPriceDay(d),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Giá ${vm.priceDay == 7 ? 'Chủ nhật' : 'Thứ ${vm.priceDay + 1}'}'
            '${vm.priceDay == DateTime.now().weekday ? ' (hôm nay)' : ''}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.ink),
          ),
        ),
        if (keys.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Chủ sân chưa cập nhật giá cho ngày này.',
              style: TextStyle(color: AppTheme.hintGrey),
            ),
          )
        else
          _PriceTable(keys: keys, slots: slots),
        const SizedBox(height: 8),
        const Text(
          'Giá theo giờ. Số tiền thực tế do hệ thống tính khi bạn đặt sân.',
          style: TextStyle(fontSize: 12, color: AppTheme.hintGrey),
        ),
      ],
    );
  }
}

class _PriceTable extends StatelessWidget {
  final List<String> keys;
  final Map<String, Map<String, int>> slots;

  const _PriceTable({required this.keys, required this.slots});

  Widget _cell(String text, {bool head = false, bool right = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
    child: Text(
      text,
      textAlign: right ? TextAlign.right : TextAlign.left,
      style: TextStyle(
        fontSize: head ? 12.5 : 13.5,
        fontWeight: head ? FontWeight.w700 : FontWeight.w500,
        color: head ? AppTheme.hintGrey : AppTheme.ink,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.25),
          1: FlexColumnWidth(1),
          2: FlexColumnWidth(1),
        },
        border: TableBorder(
          horizontalInside: BorderSide(color: AppTheme.mintLine),
        ),
        children: [
          TableRow(
            decoration: const BoxDecoration(color: AppTheme.mintSoft),
            children: [
              _cell('Khung giờ', head: true),
              _cell('Vãng lai', head: true, right: true),
              _cell('Cố định', head: true, right: true),
            ],
          ),
          for (final k in keys)
            TableRow(
              children: [
                _cell(k.replaceAll('|', ' – ')),
                _cell(
                  slots[k]!['walk_in'] == null ? '—' : formatMoney(slots[k]!['walk_in']!),
                  right: true,
                ),
                _cell(
                  slots[k]!['fixed'] == null ? '—' : formatMoney(slots[k]!['fixed']!),
                  right: true,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DayTab extends StatelessWidget {
  final String text;
  final bool selected;
  final VoidCallback onTap;

  const _DayTab(this.text, {required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryColor : AppTheme.mintSoft,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppTheme.ink,
          ),
        ),
      ),
    );
  }
}
