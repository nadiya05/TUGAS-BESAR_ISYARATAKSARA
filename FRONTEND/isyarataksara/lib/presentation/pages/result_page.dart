import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/usecases/speak_word_usecase.dart';
import '../widgets/custom_bottom_nav.dart';
import '../widgets/app_logo.dart';

class ResultPage extends StatefulWidget {
  const ResultPage({super.key, required this.word});
  final String word;

  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _speak());
  }

  Future<void> _speak() async {
    if (widget.word.isEmpty || !mounted) return;
    try {
      final cleanWord = widget.word.replaceAll(RegExp(r'\s+'), '');
      if (cleanWord.isEmpty) return;
      await context.read<SpeakWordUseCase>()(cleanWord);
    } catch (_) {
      // TTS is best-effort; playback must never block the result screen.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final landscape =
              MediaQuery.orientationOf(context) == Orientation.landscape;
          return Padding(
            padding: EdgeInsets.only(bottom: landscape ? 72 : 100),
            child: Column(
              children: [
                const AppLogoHeader(left: -6),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      children: [
                        const Text(
                          'Hasil Terjemahan',
                          style: TextStyle(
                            color: AppColors.text,
                            fontWeight: FontWeight.bold,
                            fontSize: 22,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final side = math.min(
                                320.0,
                                math.min(box.maxWidth, box.maxHeight),
                              );
                              return Center(
                                child: SizedBox.square(
                                  dimension: side,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: AppColors.teal,
                                      borderRadius: BorderRadius.circular(26),
                                    ),
                                    child: Stack(
                                      children: [
                                        Center(
                                          child: Padding(
                                            padding: const EdgeInsets.all(20),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                widget.word.isEmpty
                                                    ? '—'
                                                    : widget.word,
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  letterSpacing: 5,
                                                  fontSize: 40,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          left: 12,
                                          bottom: 12,
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: widget.word.trim().isEmpty
                                                ? null
                                                : _speak,
                                            child: Semantics(
                                              button: true,
                                              label: 'Bacakan hasil',
                                              child: Container(
                                                width: 56,
                                                height: 56,
                                                alignment: Alignment.center,
                                                decoration: BoxDecoration(
                                                  color: Colors.white
                                                      .withValues(alpha: .18),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.mic,
                                                  color: Colors.white,
                                                  size: 30,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: () => Navigator.pop(context),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.yellow,
                              foregroundColor: Colors.white,
                              shape: const StadiumBorder(),
                            ),
                            child: const Text(
                              'Kembali',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        SizedBox(height: landscape ? 8 : 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
    floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    floatingActionButton: CustomBottomNav(
      selectedIndex: 1,
      onTap: (index) {
        if (index == 0) Navigator.pop(context);
      },
    ),
  );
}
