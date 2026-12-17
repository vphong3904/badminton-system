import 'package:flutter/material.dart';

import 'package:badminton_app/core/network/realtime_reloader.dart';
import 'package:badminton_app/core/theme/app_theme.dart';
import 'package:badminton_app/features/complaint/view/widgets/complaint_card.dart';
import 'package:badminton_app/features/complaint/viewmodel/complaint_viewmodel.dart';
import 'package:badminton_app/shared/square_buttons.dart';

/// "Khiếu nại của tôi": loại khiếu nại, trạng thái và kết quả xử lý của quản trị viên (G5.8).
class MyComplaintsScreen extends StatefulWidget {
  const MyComplaintsScreen({super.key});

  @override
  State<MyComplaintsScreen> createState() => _MyComplaintsScreenState();
}

class _MyComplaintsScreenState extends State<MyComplaintsScreen> {
  late final ComplaintViewModel _vm;
  RealtimeReloader? _realtime;

  @override
  void initState() {
    super.initState();
    _vm = ComplaintViewModel();
    _vm.load();
    // Chủ sân phản hồi/kháng nghị, Admin xử lý, hoàn tiền xong → danh sách khiếu nại đổi liền.
    _realtime = RealtimeReloader(
      loai: const ['khieu-nai', 'hoan-tien'],
      onChange: () {
        if (mounted) _vm.load(silent: true);
      },
    );
  }

  @override
  void dispose() {
    _realtime?.dispose();
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return squareButtons(context, Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        title: const Text('Khiếu nại của tôi'),
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.ink,
        elevation: 0,
      ),
      body: ListenableBuilder(listenable: _vm, builder: (context, _) => _body()),
    ));
  }

  Widget _body() {
    if (_vm.loading) return const Center(child: CircularProgressIndicator());
    final error = _vm.loadError;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.danger)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _vm.load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    final items = _vm.items;
    if (items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Bạn chưa có khiếu nại nào.', style: TextStyle(color: AppTheme.hintGrey)),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _vm.load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) => ComplaintCard(item: items[i]),
      ),
    );
  }
}
