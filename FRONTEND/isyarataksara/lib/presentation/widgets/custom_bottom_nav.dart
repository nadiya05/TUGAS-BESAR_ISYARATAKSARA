import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

class CustomBottomNav extends StatelessWidget {
  const CustomBottomNav({
    super.key,
    required this.selectedIndex,
    required this.onTap,
  });
  final int selectedIndex;
  final ValueChanged<int> onTap;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(20, 0, 20, 14),
    padding: const EdgeInsets.all(7),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(32),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .12),
          blurRadius: 18,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _item(0, Icons.home_outlined, Icons.home, 'Beranda'),
        const SizedBox(width: 8),
        _item(1, Icons.camera_alt_outlined, Icons.camera_alt, 'Kamera'),
      ],
    ),
  );
  Widget _item(int index, IconData icon, IconData activeIcon, String label) =>
      InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: () => onTap(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          decoration: BoxDecoration(
            color: selectedIndex == index
                ? AppColors.yellow
                : Colors.transparent,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Icon(
            selectedIndex == index ? activeIcon : icon,
            color: selectedIndex == index ? Colors.white : AppColors.muted,
          ),
        ),
      );
}
