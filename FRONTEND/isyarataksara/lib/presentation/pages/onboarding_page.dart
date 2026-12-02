import 'package:flutter/material.dart';

import 'main_shell_page.dart';
import '../../core/theme/app_colors.dart';
import '../widgets/app_logo.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});
  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _controller = PageController();
  int _page = 0;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: PageView(
              controller: _controller,
              onPageChanged: (i) {
                if (mounted) setState(() => _page = i);
              },
              children: [
                _intro(
                  'Hallo Sobat Aksara!',
                  'Selamat Datang di IsyaratAksara!\nKenali dan pelajari BISINDO dengan cara\nyang lebih seru dan interaktif langsung\ndari genggamanmu!',
                ),
                _intro(
                  'Siap Mulai Berkomunikasi!',
                  'yuk, mulai terjemahkan abjad BISINDO dan\njembatani komunikasi tanpa batas\nsekarang juga!',
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.teal,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () {
                      if (_page == 0) {
                        _controller.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                        );
                      } else {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const MainShellPage(),
                          ),
                        );
                      }
                    },
                    child: Text(
                      _page == 0 ? 'Ketuk Untuk Lanjut' : 'Mulai Sekarang',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    2,
                    (i) => Container(
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _page == i ? AppColors.yellow : Colors.white,
                        border: Border.all(color: AppColors.teal, width: 1.5),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  Widget _intro(String title, String subtitle) => LayoutBuilder(
    builder: (context, constraints) {
      final height = constraints.maxHeight;
      final landscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;
      return Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: .32,
              child: Image.asset(
                'assets/images/background.png',
                fit: BoxFit.cover,
              ),
            ),
          ),
          Positioned(
            top: height * (landscape ? .29 : .23),
            left: 0,
            right: 0,
            height: height * (landscape ? .22 : .42),
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white,
                  Colors.white,
                  Color(0xD9FFFFFF),
                  Colors.transparent,
                ],
                stops: [0, .62, .82, 1],
              ).createShader(bounds),
              child: Image.asset(
                'assets/images/icon1_cropped.png',
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) =>
                    Container(color: AppColors.teal.withValues(alpha: .15)),
              ),
            ),
          ),
          const Positioned(top: 0, left: 0, right: 0, child: AppLogoHeader()),
          Positioned(
            top: height * (landscape ? .52 : .59),
            left: 0,
            right: 0,
            bottom: 8,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00F5F8FE), AppColors.background],
                  stops: [0, .35],
                ),
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24, landscape ? 8 : 22, 24, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: landscape ? 19 : 27,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                    SizedBox(height: landscape ? 6 : 14),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: landscape ? 12 : 15,
                        height: 1.35,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
