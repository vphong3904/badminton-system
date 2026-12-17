import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/booking_history/model/refund_model.dart';
import 'package:badminton_app/features/booking_history/viewmodel/refund_account_viewmodel.dart';

/// Form nhập/sửa tài khoản nhận hoàn tiền (G4.7) cho đơn ĐÃ huỷ.
/// Trả true khi đã lưu thành công để màn gọi tải lại danh sách.
Future<bool> showRefundAccountSheet(
  BuildContext context, {
  required int bookingId,
  int refundAmount = 0,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _RefundAccountForm(bookingId: bookingId, refundAmount: refundAmount),
  );
  return saved == true;
}

/// Form BẮT BUỘC khi huỷ đơn được hoàn tiền: chỉ thu thập (ngân hàng, số tài khoản, tên chủ tài khoản),
/// KHÔNG gọi API; trả [RefundAccountInput] để màn huỷ gửi kèm. Đóng form = không huỷ.
Future<RefundAccountInput?> showRefundAccountCollectSheet(
  BuildContext context, {
  required int refundAmount,
}) {
  return showModalBottomSheet<RefundAccountInput>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _RefundAccountForm(bookingId: null, refundAmount: refundAmount),
  );
}

class _RefundAccountForm extends StatefulWidget {
  final int? bookingId; // null = chế độ thu thập khi huỷ (không gọi API)
  final int refundAmount;

  const _RefundAccountForm({required this.bookingId, required this.refundAmount});

  @override
  State<_RefundAccountForm> createState() => _RefundAccountFormState();
}

class _RefundAccountFormState extends State<_RefundAccountForm> {
  final _numberCtrl = TextEditingController();
  final _holderCtrl = TextEditingController();
  late final RefundAccountViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = RefundAccountViewModel(bookingId: widget.bookingId)..loadBanks();
  }

  @override
  void dispose() {
    _vm.dispose();
    _numberCtrl.dispose();
    _holderCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final result = await _vm.save(accountNumber: _numberCtrl.text, holderName: _holderCtrl.text);
    if (!mounted) return;
    switch (result.status) {
      case RefundAccountSaveStatus.collected:
        Navigator.of(context).pop(result.input);
      case RefundAccountSaveStatus.saved:
        Navigator.of(context).pop(true);
      case RefundAccountSaveStatus.invalid:
      case RefundAccountSaveStatus.failed:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _vm, builder: _buildForm);

  Widget _buildForm(BuildContext context, Widget? _) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Tài khoản nhận hoàn tiền',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              if (widget.refundAmount > 0) ...[
                const SizedBox(height: 4),
                Text(
                  'Số tiền hoàn dự kiến: ${formatMoney(widget.refundAmount)}',
                  style: const TextStyle(color: AppTheme.hintGrey),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                widget.bookingId == null
                    ? 'Bắt buộc nhập đúng tài khoản ngân hàng của bạn (mã ngân hàng, số tài khoản, họ tên chủ tài khoản) '
                        'để chủ sân chuyển khoản hoàn tiền. Chỉ hủy sau khi bạn bấm xác nhận bên dưới.'
                    : 'Nhập đúng tài khoản của bạn để chủ sân chuyển khoản hoàn lại.',
                style: const TextStyle(fontSize: 13, height: 1.35),
              ),
              const SizedBox(height: 14),
              if (_vm.loadingBanks)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                DropdownButtonFormField<BankOption>(
                  initialValue: _vm.bank,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Ngân hàng',
                    errorText: _vm.bankError,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    for (final bank in _vm.banks)
                      DropdownMenuItem(value: bank, child: Text('${bank.name} (${bank.code})')),
                  ],
                  onChanged: _vm.saving
                      ? null
                      : _vm.selectBank,
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _numberCtrl,
                enabled: !_vm.saving,
                keyboardType: TextInputType.number,
                maxLength: 30,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 -]'))],
                onChanged: (_) {
                  _vm.clearNumberError();
                },
                decoration: InputDecoration(
                  labelText: 'Số tài khoản',
                  counterText: '',
                  errorText: _vm.numberError,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _holderCtrl,
                enabled: !_vm.saving,
                textCapitalization: TextCapitalization.characters,
                maxLength: 100,
                onChanged: (_) {
                  _vm.clearHolderError();
                },
                decoration: InputDecoration(
                  labelText: 'Tên chủ tài khoản',
                  counterText: '',
                  errorText: _vm.holderError,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_vm.error != null) ...[
                const SizedBox(height: 10),
                Text(_vm.error!, style: const TextStyle(color: AppTheme.danger, fontSize: 13)),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _vm.saving ? null : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(widget.bookingId == null ? 'Quay lại' : 'Để sau'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _vm.saving || _vm.loadingBanks ? null : _save,
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _vm.saving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(widget.bookingId == null ? 'Xác nhận & hủy' : 'Lưu tài khoản'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
