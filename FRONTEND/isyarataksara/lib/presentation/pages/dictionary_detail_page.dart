import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../widgets/app_logo.dart';

class DictionaryDetailPage extends StatelessWidget {
  const DictionaryDetailPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: AppColors.background,
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              minScale: .7,
              maxScale: 5,
              child: Center(
                child: Image.asset(
                  'assets/images/bisindo.jpeg',
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.yellow,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
                child: const Text('Tutup'),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
