import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/posts/model/player_post_action_model.dart';
import 'package:badminton_app/features/community/posts/view/widgets/post_form_place_section.dart';
import 'package:badminton_app/features/community/posts/viewmodel/player_post_form_viewmodel.dart';
import 'package:badminton_app/features/community/view/widgets/community_pickers.dart';
import 'package:badminton_app/features/community/view/widgets/cover_image_picker.dart';
import 'package:badminton_app/features/community/viewmodel/cover_image_controller.dart';
import 'package:badminton_app/features/community/view/widgets/detail_common.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/shared/date_picker_dialog.dart';
import 'package:badminton_app/shared/level_range_selector.dart';
import 'package:badminton_app/shared/time_picker_dialog.dart';

class PlayerPostFormScreen extends StatefulWidget {
  final int? postId;
  const PlayerPostFormScreen({super.key, this.postId});

  @override
  State<PlayerPostFormScreen> createState() => _PlayerPostFormScreenState();
}

class _PlayerPostFormScreenState extends State<PlayerPostFormScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _cost = TextEditingController();
  final _cover = CoverImageController();
  final _slots = TextEditingController(text: '4');
  late final PlayerPostFormViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = PlayerPostFormViewModel(postId: widget.postId);
    if (widget.postId != null) _loadForEdit();
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _cost, _slots]) {
      c.dispose();
    }
    _cover.dispose();
    _vm.dispose();
    super.dispose();
  }

  /// Mở sửa bài: ViewModel tải chi tiết, View đổ giá trị vào các ô nhập rồi báo lỗi (nếu có).
  Future<void> _loadForEdit() async {
    final result = await _vm.load();
    if (!mounted) return;
    final values = result.values;
    if (values != null) {
      _title.text = values.title;
      _description.text = values.description;
      _cost.text = values.cost;
      _cover.setRemote(values.coverRemote);
      _slots.text = values.slots;
    }
    final error = result.error;
    if (error != null) showApiToast(context, error);
    final courtsLoad = result.courtsLoad;
    if (courtsLoad != null) {
      final courtsError = await courtsLoad;
      if (courtsError != null && mounted) showApiToast(context, courtsError);
    }
  }

  void _toast(String text, {MessageKind kind = MessageKind.danger}) {
    if (mounted) showAppToast(context, text, kind: kind);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final result = await _vm.save(
      title: _title.text,
      description: _description.text,
      cost: _cost.text,
      slotsText: _slots.text,
      resolveCover: _cover.resolve,
    );
    if (!mounted) return;
    switch (result.status) {
      case PostSaveStatus.saved:
        Navigator.pop(context, true);
      case PostSaveStatus.invalid:
        _toast(result.message ?? '');
      case PostSaveStatus.apiError:
        showApiToast(context, result.error!, onRetry: _save);
      case PostSaveStatus.failed:
        _toast('Chưa lưu được bài. Vui lòng thử lại.');
    }
  }

  Future<void> _pickBooking() async {
    if (!_vm.bookingsLoaded) {
      final error = await _vm.loadBookings();
      if (error != null && mounted) showApiToast(context, error);
    }
    if (!mounted || !_vm.bookingsLoaded) return;
    final picked = await showBookingPickerSheet(
      context,
      bookings: _vm.bookings,
      selectedId: _vm.linked?.id,
    );
    if (picked == null || !mounted) return;
    _vm.linkBooking(picked);
  }

  Future<void> _unlinkBooking() async {
    _cost.clear();
    final error = await _vm.unlinkBooking();
    if (error != null && mounted) showApiToast(context, error);
  }

  Future<void> _pickFacility() async {
    final facility = await showFacilityPickerSheet(
      context,
      selectedId: _vm.facilityId,
      search: _vm.searchFacilities,
    );
    if (facility == null || !mounted) return;
    final error = await _vm.selectFacility(facility);
    if (error != null && mounted) showApiToast(context, error);
  }

  Future<void> _pickDate() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final current = _vm.date;
    final value = await showDatePickerDialog(
      context,
      initial: current.isBefore(now) ? now : current,
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
      title: 'Chọn ngày chơi',
    );
    if (value != null) _vm.setDate(value);
  }

  Future<void> _pickTime(bool start) async {
    final current = start ? _vm.start : _vm.end;
    final value = await showTimePickerDialog(
      context,
      initial: TimeOfDay(hour: current.hour, minute: current.minute),
      title: start ? 'Giờ bắt đầu' : 'Giờ kết thúc',
    );
    if (value == null) return;
    final clock = (hour: value.hour, minute: value.minute);
    if (start) {
      _vm.setStart(clock);
    } else {
      _vm.setEnd(clock);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: communityAppBar(
          title: Text(_vm.editing ? 'Sửa bài tìm đồng đội' : 'Tạo bài tìm đồng đội'),
        ),
        body: _vm.loading ? const SkeletonList(count: 3) : _buildForm(),
        bottomNavigationBar: _vm.loading
            ? null
            : BottomActionBar(
                child: CommunityButton(
                  label: _vm.saving ? 'Đang lưu...' : 'Lưu bài',
                  icon: Icons.check_rounded,
                  busy: _vm.saving,
                  onPressed: _save,
                ),
              ),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          FormSection(
            title: 'Ảnh bìa',
            icon: Icons.image_outlined,
            children: [
              CoverImagePicker(
                controller: _cover,
                label: 'Ảnh bìa (không bắt buộc)',
                disabled: _vm.saving,
                onError: _toast,
              ),
            ],
          ),
          FormSection(
            title: 'Thông tin chính',
            icon: Icons.edit_note_rounded,
            children: [
              TextFormField(
                controller: _title,
                maxLength: 150,
                decoration: communityInput(
                  'Tiêu đề *',
                  hint: 'VD: Tìm 2 bạn đánh đôi tối thứ 6',
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Nhập tiêu đề' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                maxLength: 5000,
                maxLines: 4,
                decoration: communityInput(
                  'Mô tả',
                  hint: 'Giới thiệu nhanh về kèo, luật chơi, ghi chú...',
                ),
              ),
            ],
          ),
          PostFormPlaceSection(
            vm: _vm,
            cost: _cost,
            onPickBooking: _pickBooking,
            onUnlinkBooking: _unlinkBooking,
            onPickDate: _pickDate,
            onPickTime: _pickTime,
            onPickFacility: _pickFacility,
          ),
          FormSection(
            title: 'Trình độ & số người',
            icon: Icons.groups_2_outlined,
            children: [
              const Text(
                'Khoảng trình độ',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.hintGrey),
              ),
              const SizedBox(height: 10),
              LevelRangeSelector(
                initialMin: _vm.levelMin,
                initialMax: _vm.levelMax,
                onChanged: (v) => _vm.setLevel(v.min, v.max),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _slots,
                keyboardType: TextInputType.number,
                decoration: communityInput('Tổng số người cần *'),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n == null || n < 1 || n > 20 ? 'Nhập số từ 1 đến 20' : null;
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
