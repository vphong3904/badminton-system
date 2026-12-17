import 'package:image_picker/image_picker.dart';

import 'package:badminton_app/features/payment/model/payment_model.dart';

/// Chọn ảnh chụp màn hình chuyển khoản từ thư viện ảnh (PNG/JPG/WEBP, tối đa 5MB).
class ProofImagePicker {
  const ProofImagePicker();

  Future<ProofPickResult> pick() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2000,
        imageQuality: 90,
      );
      if (picked == null) return const ProofPickResult(ProofPickStatus.cancelled);
      final name = picked.name.toLowerCase();
      if (!(name.endsWith('.png') ||
          name.endsWith('.jpg') ||
          name.endsWith('.jpeg') ||
          name.endsWith('.webp'))) {
        return const ProofPickResult(ProofPickStatus.badFormat);
      }
      if (await picked.length() > maxProofImageBytes) {
        return const ProofPickResult(ProofPickStatus.tooLarge);
      }
      final bytes = await picked.readAsBytes();
      return ProofPickResult(ProofPickStatus.picked, ProofImage(name: picked.name, bytes: bytes));
    } catch (_) {
      return const ProofPickResult(ProofPickStatus.noPermission);
    }
  }
}
