import 'dart:math';
import 'dart:typed_data';

class LandmarkPoint {
  final double x;
  final double y;
  final double z;
  const LandmarkPoint(this.x, this.y, this.z);
}

class LandmarkNormalizer {
  static const int numFeatures = 126;

  /// Mengubah list tangan (masing-masing 21 titik) menjadi Float32List(126)
  /// Sesuai aturan metadata:
  /// 1. Skala isotropik mengikuti letterbox persegi dari training backend
  /// 2. Urutkan kiri -> kanan berdasarkan x wrist mentah (landmark 0)
  /// 3. Translasi ke wrist & bagi jarak Euclidean 3D terjauh
  /// 4. Zero-pad slot kedua jika hanya ada satu tangan
  static Float32List? normalizeHands(
    List<List<LandmarkPoint>> detectedHands, {
    required double frameWidth,
    required double frameHeight,
  }) {
    if (frameWidth <= 0 || frameHeight <= 0) return null;
    final validHands = detectedHands
        .where((hand) => hand.length == 21)
        .take(2)
        .toList();
    if (validHands.isEmpty) return null;

    final maxDim = max(frameWidth, frameHeight);
    final scaleX = frameWidth / maxDim;
    final scaleY = frameHeight / maxDim;

    // The backend letterboxes input to a square before MediaPipe. Scale x/z
    // by width and y by height over max(width, height) to match that geometry.
    final adjustedHands = validHands.map((hand) {
      return hand.map((lm) {
        return LandmarkPoint(lm.x * scaleX, lm.y * scaleY, lm.z * scaleX);
      }).toList();
    }).toList();

    // 2. Urutkan tangan dari kiri ke kanan berdasarkan x Wrist (landmark[0].x)[cite: 22]
    adjustedHands.sort((a, b) => a[0].x.compareTo(b[0].x));

    final output = Float32List(
      numFeatures,
    ); // Otomatis 0.0 untuk zero-padding[cite: 22]

    for (int h = 0; h < adjustedHands.length; h++) {
      final lm = adjustedHands[h];
      if (lm.length < 21) continue;

      final wrist = lm[0];
      final rel = List<List<double>>.generate(
        21,
        (i) => [lm[i].x - wrist.x, lm[i].y - wrist.y, lm[i].z - wrist.z],
      );

      double maxDist = 0.0;
      for (int i = 0; i < 21; i++) {
        final dist = sqrt(
          rel[i][0] * rel[i][0] + rel[i][1] * rel[i][1] + rel[i][2] * rel[i][2],
        );
        if (dist > maxDist) maxDist = dist;
      }

      final scale = maxDist < 1e-6 ? 1.0 : maxDist;
      final baseOffset = h * 63;

      for (int i = 0; i < 21; i++) {
        output[baseOffset + i * 3 + 0] = rel[i][0] / scale;
        output[baseOffset + i * 3 + 1] = rel[i][1] / scale;
        output[baseOffset + i * 3 + 2] = rel[i][2] / scale;
      }
    }

    return output;
  }
}
