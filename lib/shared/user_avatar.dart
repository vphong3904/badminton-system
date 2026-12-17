import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:badminton_app/core/network/api_client.dart';
// TODO(nợ-kiến-trúc): widget shared gọi tĩnh ApiClient (hasToken/resolveFileUrl); nên truyền qua tham số hoặc service ở core/.
import 'package:badminton_app/core/theme/app_theme.dart';

/// Ảnh đại diện tròn của khách.
/// - Có ảnh thật (hoặc ảnh vừa chọn trên máy, [previewBytes]) → hiện ảnh.
/// - Chưa có ảnh / ảnh mặc định của hệ thống / ảnh tải lỗi → hiện chữ cái đầu của tên (không dùng icon người).
class UserAvatar extends StatelessWidget {
  final String? url;
  final String name;
  final double radius;

  /// Ảnh vừa chọn nhưng chưa lưu lên máy chủ (ưu tiên hơn [url]).
  final Uint8List? previewBytes;

  const UserAvatar({
    super.key,
    this.url,
    this.name = '',
    this.radius = 20,
    this.previewBytes,
  });

  /// Ảnh mặc định của máy chủ (`default-user.jpg`) không tính là ảnh của người dùng.
  static bool hasPhoto(String? url) =>
      url != null && url.isNotEmpty && !url.endsWith('default-user.jpg');

  static String initialOf(String name) {
    final text = name.trim();
    return text.isEmpty ? '?' : text.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final initial = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: AppTheme.mintSoft,
      child: Text(
        initialOf(name),
        style: TextStyle(
          fontSize: radius * 0.9,
          fontWeight: FontWeight.bold,
          color: AppTheme.primaryColor,
        ),
      ),
    );

    Widget content;
    if (previewBytes != null) {
      content = Image.memory(previewBytes!, width: size, height: size, fit: BoxFit.cover);
    } else if (hasPhoto(url)) {
      content = Image.network(
        ApiClient.resolveFileUrl(url!),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => initial,
        loadingBuilder: (context, child, progress) => progress == null ? child : initial,
      );
    } else {
      content = initial;
    }
    return SizedBox(width: size, height: size, child: ClipOval(child: content));
  }
}
