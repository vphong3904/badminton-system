import 'package:flutter/material.dart';

import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/community/teams/model/team_action_model.dart';
import 'package:badminton_app/features/community/teams/viewmodel/team_form_viewmodel.dart';
import 'package:badminton_app/features/community/view/widgets/cover_image_picker.dart';
import 'package:badminton_app/features/community/viewmodel/cover_image_controller.dart';
import 'package:badminton_app/features/community/view/widgets/detail_common.dart';
import 'package:badminton_app/shared/app_message_box.dart';
import 'package:badminton_app/shared/community/community_ui.dart';
import 'package:badminton_app/shared/level_range_selector.dart';
import 'package:badminton_app/shared/region_picker.dart';

class TeamFormScreen extends StatefulWidget {
  final int? teamId;
  const TeamFormScreen({super.key, this.teamId});

  @override
  State<TeamFormScreen> createState() => _TeamFormScreenState();
}

class _TeamFormScreenState extends State<TeamFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _rules = TextEditingController();
  final _max = TextEditingController(text: TeamFormViewModel.defaultMaxMembers);
  final _avatar = CoverImageController();
  late final TeamFormViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = TeamFormViewModel(teamId: widget.teamId);
    if (widget.teamId != null) _loadForEdit();
  }

  @override
  void dispose() {
    for (final c in [_name, _description, _rules, _max]) {
      c.dispose();
    }
    _avatar.dispose();
    _vm.dispose();
    super.dispose();
  }

  /// Mở sửa nhóm: ViewModel tải chi tiết, View đổ giá trị vào các ô nhập rồi báo lỗi (nếu có).
  Future<void> _loadForEdit() async {
    final result = await _vm.load();
    if (!mounted) return;
    final values = result.values;
    if (values != null) {
      _name.text = values.name;
      _description.text = values.description;
      _rules.text = values.rules;
      _avatar.setRemote(values.avatarRemote);
      _max.text = values.maxMembers;
    }
    final error = result.error;
    if (error != null) showApiToast(context, error);
  }

  void _toast(String text) {
    if (mounted) showAppToast(context, text, kind: MessageKind.danger);
  }

  Future<void> _save() async {
    final formOk = _form.currentState!.validate();
    final regionOk = _vm.validateRegion();
    if (!formOk || !regionOk) return;
    final result = await _vm.save(
      name: _name.text,
      description: _description.text,
      rules: _rules.text,
      maxText: _max.text,
      resolveAvatar: _avatar.resolve,
    );
    if (!mounted) return;
    switch (result.status) {
      case TeamSaveStatus.saved:
        Navigator.pop(context, true);
      case TeamSaveStatus.invalid:
        _toast(result.message ?? '');
      case TeamSaveStatus.apiError:
        showApiToast(context, result.error!, onRetry: _save);
      case TeamSaveStatus.failed:
        _toast('Chưa lưu được nhóm. Vui lòng thử lại.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: _vm, builder: (context, _) => _buildScaffold());
  }

  Widget _buildScaffold() {
    final editing = _vm.editing;
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: communityAppBar(title: Text(editing ? 'Sửa đội nhóm' : 'Tạo đội nhóm')),
      body: _vm.loading
          ? const SkeletonList(count: 3)
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  FormSection(
                    title: 'Ảnh bìa',
                    icon: Icons.image_outlined,
                    children: [
                      CoverImagePicker(
                        controller: _avatar,
                        label: 'Ảnh bìa / đại diện nhóm (không bắt buộc)',
                        disabled: _vm.saving,
                        onError: _toast,
                      ),
                    ],
                  ),
                  FormSection(
                    title: 'Thông tin nhóm',
                    icon: Icons.groups_outlined,
                    children: [
                      TextFormField(
                        controller: _name,
                        maxLength: 120,
                        decoration: communityInput('Tên nhóm *'),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Nhập tên nhóm' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _description,
                        maxLines: 3,
                        maxLength: 5000,
                        decoration: communityInput(
                          'Mô tả',
                          hint: 'Nhóm dành cho ai, sinh hoạt khi nào...',
                        ),
                      ),
                    ],
                  ),
                  FormSection(
                    title: 'Khu vực & trình độ',
                    icon: Icons.place_outlined,
                    children: [
                      const Text(
                        'Khu vực *',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.hintGrey,
                        ),
                      ),
                      const SizedBox(height: 8),
                      RegionPicker(
                        province: _vm.province,
                        district: _vm.district,
                        provinceError: _vm.provinceError,
                        districtError: _vm.districtError,
                        onChanged: _vm.setRegion,
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Khoảng trình độ',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.hintGrey,
                        ),
                      ),
                      const SizedBox(height: 10),
                      LevelRangeSelector(
                        initialMin: _vm.levelMin,
                        initialMax: _vm.levelMax,
                        onChanged: (v) => _vm.setLevel(v.min, v.max),
                      ),
                    ],
                  ),
                  FormSection(
                    title: 'Thành viên & tham gia',
                    icon: Icons.how_to_reg_outlined,
                    children: [
                      TextFormField(
                        controller: _max,
                        keyboardType: TextInputType.number,
                        decoration: communityInput('Số thành viên tối đa *'),
                        validator: (v) {
                          final n = int.tryParse(v ?? '');
                          return n == null || n < 1 || n > 500 ? 'Nhập số từ 1 đến 500' : null;
                        },
                      ),
                      const SizedBox(height: 14),
                      OptionCard(
                        selected: _vm.mode == 'free',
                        icon: Icons.login_rounded,
                        title: 'Tự do',
                        subtitle: 'Thành viên tham gia ngay, không cần duyệt.',
                        onTap: () => _vm.setMode('free'),
                      ),
                      const SizedBox(height: 10),
                      OptionCard(
                        selected: _vm.mode == 'approval',
                        icon: Icons.verified_user_outlined,
                        title: 'Cần trưởng nhóm duyệt',
                        subtitle: 'Người muốn vào gửi yêu cầu, bạn duyệt rồi mới tham gia.',
                        onTap: () => _vm.setMode('approval'),
                      ),
                    ],
                  ),
                  FormSection(
                    title: 'Nội quy',
                    icon: Icons.gavel_rounded,
                    children: [
                      TextFormField(
                        controller: _rules,
                        maxLines: 4,
                        maxLength: 5000,
                        decoration: communityInput(
                          'Nội quy nhóm',
                          hint: 'Những điều thành viên cần tuân thủ...',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
      bottomNavigationBar: _vm.loading
          ? null
          : BottomActionBar(
              child: CommunityButton(
                label: _vm.saving ? 'Đang lưu...' : 'Lưu nhóm',
                icon: Icons.check_rounded,
                busy: _vm.saving,
                onPressed: _save,
              ),
            ),
    );
  }
}
