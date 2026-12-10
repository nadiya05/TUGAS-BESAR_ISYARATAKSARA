import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../cubit/detection_cubit.dart';
import '../cubit/model_sync_cubit.dart';
import 'result_page.dart';
import '../widgets/app_logo.dart';

class CameraDetectionPage extends StatefulWidget {
  const CameraDetectionPage({super.key, required this.onReturnHome});
  final VoidCallback onReturnHome;
  @override
  State<CameraDetectionPage> createState() => _CameraDetectionPageState();
}

class _CameraDetectionPageState extends State<CameraDetectionPage>
    with WidgetsBindingObserver {
  CameraController? _controller;
  CameraDescription? _description;
  bool _scanning = false;
  bool _starting = false;
  String? _cameraError;
  int _startGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permission dialogs and brief system overlays report `inactive` on Android.
    // Keep initialization alive for those transitions; stop only when the app
    // actually leaves the foreground.
    final leavesForeground =
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached;
    if (leavesForeground && (_controller != null || _starting)) {
      unawaited(_stop());
    }
  }

  Future<void> _start() async {
    if (_starting || _scanning) return;
    final generation = ++_startGeneration;
    _starting = true;
    if (mounted) setState(() => _cameraError = null);
    final modelCubit = context.read<ModelSyncCubit>();
    final detector = context.read<DetectionCubit>();
    CameraController? controller;
    try {
      if (modelCubit.state.status != ModelSyncStatus.ready &&
          modelCubit.state.status != ModelSyncStatus.loading) {
        await modelCubit.sync();
      } else if (modelCubit.state.status == ModelSyncStatus.loading) {
        // Wait for the in-flight download/initialization to finish before the
        // camera starts emitting frames. Frames sent before the ONNX session
        // is ready are intentionally ignored by the detector.
        await modelCubit.sync();
      }
      if (modelCubit.state.status != ModelSyncStatus.ready) {
        throw StateError(
          modelCubit.state.message ?? 'Model deteksi belum siap. Coba lagi.',
        );
      }
      final cameras = await availableCameras().timeout(
        const Duration(seconds: 12),
      );
      if (!_isStartCurrent(generation)) return;
      if (cameras.isEmpty) {
        throw StateError('Kamera tidak ditemukan pada perangkat.');
      }
      _description = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      controller = CameraController(
        _description!,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      _controller = controller;
      await controller.initialize().timeout(const Duration(seconds: 25));
      if (!_isStartCurrent(generation)) return;
      if (mounted) setState(() => _scanning = true);
      await controller
          .startImageStream((image) {
            final description = _description;
            if (description != null) {
              detector.process(
                image,
                description.sensorOrientation,
                isFrontCamera:
                    description.lensDirection == CameraLensDirection.front,
              );
            }
          })
          .timeout(const Duration(seconds: 10));
      if (!_isStartCurrent(generation)) return;
      if (mounted) {
        setState(() {
          _scanning = true;
          _cameraError = null;
        });
      }
    } catch (e) {
      if (identical(_controller, controller)) await _disposeCamera();
      if (!_isStartCurrent(generation)) return;
      final message = switch (e) {
        CameraException() => _cameraMessage(e),
        TimeoutException() => 'Kamera terlalu lama merespons. Tutup aplikasi lain yang memakai kamera lalu coba lagi.',
        _ => e.toString().replaceFirst('Bad state: ', ''),
      };
      if (mounted) {
        setState(() {
          _cameraError = message;
          _starting = false;
        });
      }
      return;
    } finally {
      if (_isStartCurrent(generation) && _starting) {
        setState(() => _starting = false);
      }
    }
  }

  bool _isStartCurrent(int generation) =>
      mounted && generation == _startGeneration;

  String _cameraMessage(CameraException error) => switch (error.code) {
    'CameraAccessDenied' ||
    'CameraAccessDeniedWithoutPrompt' ||
    'CameraAccessRestricted' => 'Izin kamera ditolak. Aktifkan akses kamera di pengaturan perangkat lalu coba lagi.',
    _ => 'Kamera tidak dapat dibuka: ${error.description ?? error.code}',
  };

  Future<void> _stop() async {
    _startGeneration++;
    final controller = _controller;
    try {
      if (controller?.value.isStreamingImages == true) {
        await controller!.stopImageStream();
      }
    } catch (_) {
      /* Controller can already be inactive after an OS interruption. */
    }
    await _disposeCamera();
    if (mounted) {
      setState(() {
        _scanning = false;
        _starting = false;
      });
    }
  }

  Future<void> _disposeCamera() async {
    final old = _controller;
    _controller = null;
    if (old != null) await old.dispose();
    _scanning = false;
  }

  @override
  void dispose() {
    _startGeneration++;
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      if (controller.value.isStreamingImages) {
        controller.stopImageStream().catchError((_) {});
      }
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppLogoHeader(left: -36),
          BlocBuilder<ModelSyncCubit, ModelSyncState>(
            builder: (context, state) {
              if (state.status == ModelSyncStatus.ready) {
                return const SizedBox(height: 4);
              }
              final loading =
                  state.status == ModelSyncStatus.loading ||
                  state.status == ModelSyncStatus.idle;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    if (loading)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      const Icon(Icons.error_outline, color: Colors.red),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        loading
                            ? 'Menyiapkan model di latar belakang…'
                            : state.message ?? 'Model belum siap.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ),
                    if (!loading)
                      IconButton(
                        tooltip: 'Coba lagi',
                        onPressed: () => context.read<ModelSyncCubit>().sync(),
                        icon: const Icon(Icons.refresh),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          SizedBox(
            height:
                MediaQuery.sizeOf(context).height *
                (MediaQuery.orientationOf(context) == Orientation.portrait
                    ? .38
                    : .48),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_scanning &&
                      _controller != null &&
                      _controller!.value.isInitialized)
                    _buildCameraPreview(_controller!)
                  else
                    Container(
                      color: AppColors.cameraPlaceholder,
                      child: Center(
                        child: Text(
                          _cameraError ?? 'Pratinjau kamera',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 12,
                    left: 12,
                    child: BlocBuilder<DetectionCubit, DetectionState>(
                      builder: (context, state) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .58),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${state.handCount} Tangan  •  ${state.rawLetter.isEmpty ? '—' : state.rawLetter}  •  ${(state.confidence * 100).toStringAsFixed(0)}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 16,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: ElevatedButton.icon(
                        onPressed: _starting
                            ? null
                            : (_scanning ? _stop : _start),
                        icon: Icon(_scanning ? Icons.stop : Icons.camera_alt),
                        label: Text(
                          _starting
                              ? 'Memuat...'
                              : (_scanning ? 'Berhenti' : 'Mulai'),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.yellow,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          BlocBuilder<DetectionCubit, DetectionState>(
            builder: (context, state) => Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              decoration: BoxDecoration(
                color: AppColors.teal,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Text(
                    'Prediksi:',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      state.letters,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                        fontSize: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          BlocBuilder<DetectionCubit, DetectionState>(
            builder: (context, state) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  state.isCoolingDown
                      ? 'Huruf disimpan. Jeda singkat sebelum huruf berikutnya.'
                      : 'Tahan isyarat baru; lepaskan tangan untuk mengulang huruf yang sama.',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          BlocBuilder<DetectionCubit, DetectionState>(
            builder: (context, state) => Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 84, maxHeight: 132),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.teal.withValues(alpha: .55),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Rekomendasi kata',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: state.suggestions.isEmpty
                        ? const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Susun huruf untuk melihat rekomendasi.',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          )
                        : ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: state.suggestions.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final suggestion = state.suggestions[index];
                              return InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () async {
                                  final value = suggestion.word;
                                  await _stop();
                                  if (!context.mounted) return;
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ResultPage(word: value),
                                    ),
                                  );
                                },
                                child: Container(
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.teal.withValues(alpha: .2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${suggestion.word}  ${(suggestion.score * 100).toStringAsFixed(0)}%',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.text,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          BlocBuilder<DetectionCubit, DetectionState>(
            builder: (context, state) => Row(
              children: [
                _control('Kembali', () async {
                  await _stop();
                  if (context.mounted) widget.onReturnHome();
                }),
                _control('Reset', () => context.read<DetectionCubit>().reset()),
                _control(
                  'Hapus',
                  () => context.read<DetectionCubit>().deleteLast(),
                ),
                _control(
                  'Selesai',
                  state.letters.isEmpty
                      ? null
                      : () async {
                          final value = state.letters;
                          await _stop();
                          if (!context.mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ResultPage(word: value),
                            ),
                          );
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
        ],
      ),
    ),
  );

  Widget _buildCameraPreview(CameraController controller) {
    final previewSize = controller.value.previewSize;
    if (previewSize == null ||
        previewSize.width <= 0 ||
        previewSize.height <= 0) {
      return CameraPreview(controller);
    }
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    final previewWidth = portrait ? previewSize.height : previewSize.width;
    final previewHeight = portrait ? previewSize.width : previewSize.height;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: previewWidth,
          height: previewHeight,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  Widget _control(String label, VoidCallback? action) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: SizedBox(
        height: 42,
        child: ElevatedButton(
          onPressed: action,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.yellow,
            disabledBackgroundColor: AppColors.yellow.withValues(alpha: .45),
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white70,
            padding: EdgeInsets.zero,
            shape: const StadiumBorder(),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ),
    ),
  );
}
