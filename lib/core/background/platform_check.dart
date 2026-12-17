import 'package:flutter/foundation.dart';

/// Chạy trên app Android thật (không phải web/iOS). Không dùng `dart:io Platform` vì ném lỗi trên Flutter web.
bool get isAndroidApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
