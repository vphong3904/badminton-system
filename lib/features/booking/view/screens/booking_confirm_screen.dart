import 'package:flutter/material.dart';
import 'package:badminton_app/shared/app_bars.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/network_error.dart';
import 'package:badminton_app/core/utils/confirm_deadline.dart';
import 'package:badminton_app/features/booking/model/booking_cluster_model.dart';
import 'package:badminton_app/features/booking/model/schedule_model.dart';
import 'package:badminton_app/features/booking/view/widgets/confirm_cards.dart';
import 'package:badminton_app/features/booking/view/widgets/confirm_fields.dart';
import 'package:badminton_app/features/booking/view/widgets/confirm_style.dart';
import 'package:badminton_app/features/booking/viewmodel/booking_confirm_viewmodel.dart';
import 'package:badminton_app/shared/model/booking_model.dart';
import 'package:badminton_app/shared/model/court_model.dart';
import 'package:badminton_app/shared/app_snack.dart';

/// Mở màn thanh toán thay cho màn xác nhận vừa đặt xong (do `main.dart` cấp; feature đặt sân không import `payment`).
typedef OpenPaymentScreen = Future<void> Function(BuildContext context, Booking booking);

/// Màn "Đặt lịch theo sân - trực quan": tóm tắt các cụm đã chọn (nhiều sân / nhiều khung giờ trong
/// một ngày), nhập thông tin liên hệ rồi gọi `POST /khach/dat-san/nhieu` và chuyển sang thanh toán
/// (một QR cho cả nhóm). Backend báo cụm trùng (409) → màn này đóng và trả danh sách [ConflictCluster]
/// cho màn lịch để khách sửa riêng các cụm đó.
class BookingConfirmScreen extends StatefulWidget {
  final Court court;
  final VenueSchedule schedule;
  final DateTime date;

  /// Các cụm đã gộp (mỗi cụm = một sân + một khoảng giờ liền nhau), sắp theo giờ.
  final List<BookingCluster> clusters;
  final int totalPrice;
  final ValueChanged<Booking> onBooked;
  final OpenPaymentScreen openPayment;

  /// Lưu SĐT vào tài khoản khi khách tick "thêm số điện thoại này vào tài khoản của tôi".
  final SaveAccountPhone saveAccountPhone;

  const BookingConfirmScreen({
    super.key,
    required this.court,
    required this.schedule,
    required this.date,
    required this.clusters,
    required this.totalPrice,
    required this.onBooked,
    required this.openPayment,
    required this.saveAccountPhone,
  });

  @override
  State<BookingConfirmScreen> createState() => _BookingConfirmScreenState();
}

class _BookingConfirmScreenState extends State<BookingConfirmScreen> {
  late final BookingConfirmViewModel _vm;
  late final TextEditingController _name;
  late final TextEditingController _phone;
  final TextEditingController _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _vm = BookingConfirmViewModel(
      court: widget.court,
      schedule: widget.schedule,
      date: widget.date,
      clusters: widget.clusters,
      totalPrice: widget.totalPrice,
      saveAccountPhone: widget.saveAccountPhone,
    );
    _name = TextEditingController(text: _vm.initialName);
    _phone = TextEditingController(text: _vm.initialPhone);
    _phone.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _vm.dispose();
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final result = await _vm.submit(name: _name.text, phoneText: _phone.text, note: _note.text);
    if (!mounted) return;

    switch (result.status) {
      case BookingSubmitStatus.created:
        final booking = result.booking!;
        widget.onBooked(booking);
        await widget.openPayment(context, booking);
      case BookingSubmitStatus.noteInvalid:
      case BookingSubmitStatus.failed:
        _showSnack(result.message ?? '');
      case BookingSubmitStatus.conflict:
        if (result.conflicts.isEmpty) {
          await showInfoBox(
            context,
            title: 'Rất tiếc, khung giờ này vừa có người đặt',
            message: result.message ?? '',
            kind: MessageKind.warning,
            buttonLabel: 'Chọn giờ khác',
          );
        }
        if (mounted) Navigator.pop(context, result.conflicts);
      case BookingSubmitStatus.rateLimited:
        await showInfoBox(
          context,
          title: 'Tạm thời chưa đặt được sân',
          message: result.message ?? '',
          kind: MessageKind.warning,
        );
      case BookingSubmitStatus.connectionError:
        showNetworkErrorBanner(context, result.error!);
      case BookingSubmitStatus.fieldsInvalid:
      case BookingSubmitStatus.ignored:
        break;
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSingleSnackBar(SnackBar(duration: kBannerDuration, content: Text(message)));
  }

  // Giao diện

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: _vm, builder: (context, _) => _buildScaffold());
  }

  Widget _buildScaffold() {
    final level = _vm.estimatedLevel;
    return Scaffold(
      backgroundColor: ConfirmStyle.bg,
      appBar: appBarXanh(title: const Text('Xác nhận đặt sân')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConfirmVenueCard(schedule: _vm.schedule),
              const SizedBox(height: 12),
              ConfirmBookingCard(vm: _vm),
              const SizedBox(height: 16),
              const ConfirmLabel('TÊN CỦA BẠN'),
              ConfirmTextField(
                controller: _name,
                hint: 'Nhập tên của bạn',
                error: _vm.nameError,
                enabled: !_vm.submitting,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              const ConfirmLabel('SỐ ĐIỆN THOẠI'),
              ConfirmPhoneField(
                controller: _phone,
                error: _vm.phoneError,
                enabled: !_vm.submitting,
              ),
              if (_vm.canOfferSavePhone(_phone.text))
                CheckboxListTile(
                  value: _vm.saveToAccount,
                  onChanged: (value) => _vm.setSaveToAccount(value ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  activeColor: ConfirmStyle.green,
                  checkColor: Colors.white,
                  side: const BorderSide(color: ConfirmStyle.muted),
                  title: const Text(
                    'Thêm số điện thoại này vào tài khoản của tôi',
                    style: TextStyle(color: ConfirmStyle.ink, fontSize: 13),
                  ),
                ),
              const SizedBox(height: 12),
              const ConfirmLabel('GHI CHÚ CHO CHỦ SÂN'),
              ConfirmTextField(
                controller: _note,
                hint: 'Nhập ghi chú',
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                enabled: !_vm.submitting,
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: _vm.submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ConfirmStyle.green,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: ConfirmStyle.green.withValues(alpha: 0.6),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  child: _vm.submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Xác nhận & thanh toán',
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
              // G17.G12 (YC-9): đã bỏ 2 dòng chữ xám "Chưa giữ chỗ…" / "Sau khi xác nhận, sân được giữ…"; giữ dòng cam hạn duyệt (Q33).
              if (level != null) ...[
                const SizedBox(height: 6),
                Text(
                  '${level == ConfirmDeadline.gap ? 'Đơn đặt gấp (sắp đến giờ chơi). ' : ''}'
                  '${ConfirmDeadline.estimatedNotice(level)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFE67E00), fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
