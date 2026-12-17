import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/core/utils/formatters.dart';
import 'package:badminton_app/features/venue/model/availability_filter.dart';
import 'package:badminton_app/features/venue/viewmodel/availability_filter_viewmodel.dart';
import 'package:badminton_app/shared/region_picker.dart';
import 'package:badminton_app/shared/date_picker_dialog.dart';
import 'package:badminton_app/shared/time_picker_dialog.dart';
import 'package:badminton_app/shared/app_snack.dart';

/// Mở màn hình FULL "Tìm kiếm lịch trống" (trượt từ dưới lên).
/// Trả về bộ lọc mới khi bấm "Áp dụng" (có thể rỗng nếu đã "Xoá lọc"),
/// hoặc null nếu người dùng đóng bằng nút X / nút Back.
Future<AvailabilityFilter?> openAvailabilityFilter(
  BuildContext context, {
  AvailabilityFilter initial = const AvailabilityFilter(),
}) {
  return Navigator.of(context).push<AvailabilityFilter>(
    MaterialPageRoute<AvailabilityFilter>(
      fullscreenDialog: true,
      builder: (_) => AvailabilityFilterScreen(initial: initial),
    ),
  );
}

class AvailabilityFilterScreen extends StatefulWidget {
  final AvailabilityFilter initial;
  const AvailabilityFilterScreen({super.key, required this.initial});

  @override
  State<AvailabilityFilterScreen> createState() =>
      _AvailabilityFilterScreenState();
}

class _AvailabilityFilterScreenState extends State<AvailabilityFilterScreen> {
  /// Ngày/giờ/khu vực + lỗi từng ô + kiểm đầu vào — xem `AvailabilityFilterViewModel`.
  late final AvailabilityFilterViewModel _vm =
      AvailabilityFilterViewModel(widget.initial);

  /// Khoảng giá/giờ (VNĐ). Phải nhập cả hai ô mới được tìm theo giá.
  final _minPriceCtl = TextEditingController();
  final _maxPriceCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _minPriceCtl.text = widget.initial.minPrice?.toString() ?? '';
    _maxPriceCtl.text = widget.initial.maxPrice?.toString() ?? '';
  }

  @override
  void dispose() {
    _vm.dispose();
    _minPriceCtl.dispose();
    _maxPriceCtl.dispose();
    super.dispose();
  }

  String _timeText(TimeOfDay? t) => t == null ? '' : formatHm(t.hour, t.minute);

  // Lịch / giờ hiện ở giữa màn hình, đè lên trang lọc này.

  Future<void> _pickDate() async {
    final value = await showDatePickerDialog(context, initial: _vm.date);
    if (value != null) _vm.setDate(value);
  }

  Future<void> _pickStart() async {
    // Phút chọn tự do 00–59; chưa chọn thì mặc định là giờ hiện tại.
    final value = await showTimePickerDialog(
      context,
      initial: _vm.startPickerInitial,
      title: 'Giờ bắt đầu',
      minuteStep: 1,
    );
    if (value != null) _vm.setStart(value);
  }

  Future<void> _pickEnd() async {
    final value = await showTimePickerDialog(
      context,
      initial: _vm.endPickerInitial,
      title: 'Giờ kết thúc',
      minuteStep: 1,
    );
    if (value != null) _vm.setEnd(value);
  }

  void _clear() {
    _vm.clear();
    _minPriceCtl.clear();
    _maxPriceCtl.clear();
  }

  void _warn(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSingleSnackBar(SnackBar(duration: kBannerDuration, content: Text(text)));
  }

  void _apply() {
    FocusScope.of(context).unfocus();
    final result = _vm.apply(_minPriceCtl.text, _maxPriceCtl.text);
    final warning = result.warning;
    if (warning != null) {
      _warn(warning);
      return;
    }
    final filter = result.filter;
    if (filter != null) Navigator.pop(context, filter);
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppTheme.ink,
      ),
    ),
  );

  Widget _hint(String text) => Padding(
    padding: const EdgeInsets.only(top: 6, left: 2),
    child: Text(
      text,
      style: const TextStyle(color: AppTheme.hintGrey, fontSize: 12),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _buildScaffold(),
    );
  }

  Widget _buildScaffold() {
    final date = _vm.date;
    final province = _vm.province;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Đóng',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close, color: AppTheme.ink),
        ),
        title: const Text(
          'Tìm kiếm lịch trống',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppTheme.ink,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _clear,
            child: const Text(
              'Xoá lọc',
              style: TextStyle(
                color: AppTheme.primaryColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            _sectionTitle('Ngày và giờ chơi'),
            SelectField(
              placeholder: 'Chọn ngày',
              value: date == null ? '' : formatDate(date),
              errorText: _vm.dateError,
              onTap: _pickDate,
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SelectField(
                    placeholder: 'Bắt đầu',
                    value: _timeText(_vm.start),
                    errorText: _vm.startError,
                    onTap: _pickStart,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SelectField(
                    placeholder: 'Kết thúc',
                    value: _timeText(_vm.end),
                    errorText: _vm.endError,
                    onTap: _pickEnd,
                  ),
                ),
              ],
            ),
            _hint('Ngày, giờ bắt đầu và giờ kết thúc cần chọn cùng nhau. Giờ kết thúc mặc định là sau giờ bắt đầu 1 tiếng.'),
            _sectionTitle('Khu vực'),
            RegionPicker(
              province: province,
              district: _vm.district,
              allLabel: 'Tất cả',
              onChanged: _vm.setRegion,
            ),
            if (province == null)
              _hint('Chọn Tỉnh/Thành phố trước để chọn Quận/Huyện.'),
            _sectionTitle('Khoảng giá (đ/giờ)'),
            Row(
              children: [
                Expanded(
                  child: _PriceField(
                    controller: _minPriceCtl,
                    placeholder: 'Giá tối thiểu',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _PriceField(
                    controller: _maxPriceCtl,
                    placeholder: 'Giá tối đa',
                  ),
                ),
              ],
            ),
            _hint('Nhập cả giá tối thiểu và tối đa để lọc theo khoảng giá.'),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: _apply,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Áp dụng',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ô nhập giá (chỉ chữ số).
class _PriceField extends StatelessWidget {
  final TextEditingController controller;
  final String placeholder;

  const _PriceField({required this.controller, required this.placeholder});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(9),
        ],
        style: const TextStyle(fontSize: 14, color: AppTheme.ink),
        decoration: InputDecoration(
          hintText: placeholder,
          hintStyle: const TextStyle(fontSize: 14, color: AppTheme.hintGrey),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppTheme.fieldBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppTheme.primaryColor),
          ),
        ),
      ),
    );
  }
}
