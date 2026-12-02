import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/model_sync_cubit.dart';
import '../widgets/custom_bottom_nav.dart';
import 'camera_detection_page.dart';
import 'home_page.dart';

class MainShellPage extends StatefulWidget {
  const MainShellPage({super.key});
  @override
  State<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends State<MainShellPage> {
  int _index = 0;
  void _select(int i) {
    if (mounted) setState(() => _index = i);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ModelSyncCubit>().sync();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _index,
      children: [
        HomePage(onStartDetection: () => _select(1)),
        CameraDetectionPage(onReturnHome: () => _select(0)),
      ],
    ),
    floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    floatingActionButton: CustomBottomNav(
      selectedIndex: _index,
      onTap: _select,
    ),
  );
}
