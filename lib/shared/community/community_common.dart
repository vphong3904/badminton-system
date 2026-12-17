import 'package:flutter/material.dart';

import 'package:badminton_app/shared/community/community_ui.dart';

/// Trạng thái trống có thể kéo để tải lại (dùng trong RefreshIndicator).
/// [message] là tiêu đề, [hint] là dòng gợi ý, [notice] (nếu có) hiện phía trên.
Widget communityEmptyState({
  required IconData icon,
  required String message,
  String? hint,
  Widget? notice,
}) {
  return LayoutBuilder(
    builder: (context, constraints) => ListView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (notice != null) notice,
        SizedBox(
          height: constraints.maxHeight.isFinite
              ? (constraints.maxHeight - (notice == null ? 0 : 72)).clamp(240.0, double.infinity)
              : 320,
          child: CommunityStateView(icon: icon, title: message, message: hint),
        ),
      ],
    ),
  );
}
