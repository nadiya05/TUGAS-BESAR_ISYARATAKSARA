import 'package:flutter/material.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.width = 150,
    this.height = 44,
    this.alignment = Alignment.centerLeft,
  });

  final double width;
  final double height;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/logo.png',
    width: width,
    height: height,
    // The square asset has transparent margins around the wordmark. Cover
    // crops those margins while preserving its proportions in the header.
    fit: BoxFit.cover,
    alignment: alignment,
    semanticLabel: 'IsyaratAksara',
  );
}

/// Shared page header dimensions and insets for consistent logo placement.
class AppLogoHeader extends StatelessWidget {
  const AppLogoHeader({super.key, this.left = -10});

  final double left;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(0, 38, 20, 6),
      child: Transform.translate(
        offset: Offset(left, 0),
        child: const Align(
          alignment: Alignment.centerLeft,
          child: AppLogo(width: 170, height: 52),
        ),
      ),
    ),
  );
}
