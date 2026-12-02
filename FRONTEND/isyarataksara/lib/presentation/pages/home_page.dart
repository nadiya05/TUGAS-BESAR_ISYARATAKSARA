import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../cubit/model_sync_cubit.dart';
import '../widgets/app_logo.dart';
import 'dictionary_detail_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onStartDetection});
  final VoidCallback onStartDetection;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: RefreshIndicator(
      onRefresh: () => context.read<ModelSyncCubit>().sync(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
        children: [
          const AppLogoHeader(left: -36),
          const SizedBox(height: 16),
          BlocBuilder<ModelSyncCubit, ModelSyncState>(
            builder: (context, state) {
              if (state.status == ModelSyncStatus.ready) {
                return const SizedBox.shrink();
              }
              final loading =
                  state.status == ModelSyncStatus.loading ||
                  state.status == ModelSyncStatus.idle;
              return Card(
                color: loading ? Colors.white : const Color(0xFFFFF1F0),
                child: ListTile(
                  leading: loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.error_outline, color: Colors.red),
                  title: Text(
                    loading
                        ? 'Menyiapkan model deteksi…'
                        : 'Model deteksi belum siap',
                  ),
                  subtitle: loading
                      ? null
                      : Text(
                          state.message ?? 'Periksa koneksi lalu coba lagi.',
                        ),
                  trailing: loading
                      ? null
                      : TextButton(
                          onPressed: () =>
                              context.read<ModelSyncCubit>().sync(),
                          child: const Text('Coba lagi'),
                        ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Container(
            height: 176,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.teal, Color(0xFF80E7DC)],
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: AppColors.teal.withValues(alpha: .28),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: -4,
                  bottom: 0,
                  top: -12,
                  width: 165,
                  child: Image.asset(
                    'assets/images/icon2_cropped.png',
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.back_hand,
                      size: 90,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Positioned(
                  left: 160,
                  right: 10,
                  top: 12,
                  bottom: 12,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        'Mulai Terjemahan Isyarat',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 10),
                      Text(
                        'Deteksi abjad BISINDO secara\nreal-time lewat kamera HP\ndengan mudah.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.text,
                          height: 1.35,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Menu',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Column(
              children: [
                SizedBox(
                  height: 175,
                  width: double.infinity,
                  child: Image.asset(
                    'assets/images/bisindo.jpeg',
                    fit: BoxFit.cover,
                  ),
                ),
                Container(
                  color: AppColors.teal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Galeri Kamus BISINDO',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      _action(
                        'Buka',
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const DictionaryDetailPage(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            height: 164,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.teal,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Stack(
              children: [
                const Center(
                  child: Text(
                    'Mulai Deteksi BISINDO',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomRight,
                  child: _action('Mulai', onStartDetection),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  Widget _action(String label, VoidCallback onTap) => ElevatedButton(
    onPressed: onTap,
    style: ElevatedButton.styleFrom(
      backgroundColor: AppColors.yellow,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 23),
      minimumSize: const Size(70, 38),
      shape: const StadiumBorder(),
    ),
    child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
  );
}
