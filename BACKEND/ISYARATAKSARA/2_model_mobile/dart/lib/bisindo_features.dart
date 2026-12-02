// ISYARATAKSARA - Pembuat vektor gabungan 144 fitur citra ROI dan landmark.
// ATURAN INI HARUS SAMA PERSIS dengan training (lihat model_metadata.json):
//   1. Koordinat dibuat isotropik (setara citra persegi/letterbox saat training)
//   2. Ambil maksimal 2 tangan pertama, urutkan kiri -> kanan berdasarkan x Wrist (landmark 0)
//   3. Per tangan: p~ = p - p_wrist ;  s = max ||p~||_2 (3D) ;  p^ = p~ / s
//   4. 1 tangan -> fitur 63..125 diisi 0.0 (zero-padding); 0 tangan -> null (jangan prediksi)
import 'dart:math' as math;

const int kLandmarksPerHand = 21;
const int kFeaturesPerHand = kLandmarksPerHand * 3; // 63
const int kImageFeatureCount = 18;
const int kFeatureCount = kImageFeatureCount + 2 * kFeaturesPerHand; // 144
const List<String> kImageFeatureNames = [
  'intensity_mean',
  'intensity_std',
  'intensity_min',
  'intensity_max',
  'mean_r',
  'mean_g',
  'mean_b',
  'edge_density',
  'contrast',
  'homogeneity',
  'energy',
  'correlation',
  'area',
  'perimeter',
  'aspect_ratio',
  'extent',
  'solidity',
  'circularity',
];

/// Satu landmark MediaPipe: x,y ternormalisasi [0..1] terhadap citra, z = kedalaman relatif Wrist.
class Landmark {
  final double x, y, z;
  const Landmark(this.x, this.y, this.z);
}

List<double> _normalizeHand(
  List<Landmark> hand,
  double sx,
  double sy,
  bool mirrorX,
) {
  // Langkah 1: koordinat isotropik. x dan z memakai skala sx, y memakai sy.
  final pts = <List<double>>[];
  for (final p in hand) {
    final x = mirrorX ? (1.0 - p.x) : p.x;
    pts.add([x * sx, p.y * sy, p.z * sx]);
  }
  // Langkah 3: relatif terhadap Wrist, lalu bagi jarak Euclidean terjauh dari Wrist.
  final w = pts[0];
  final rel = <List<double>>[];
  var scale = 0.0;
  for (final p in pts) {
    final dx = p[0] - w[0], dy = p[1] - w[1], dz = p[2] - w[2];
    rel.add([dx, dy, dz]);
    final d = math.sqrt(dx * dx + dy * dy + dz * dz);
    if (d > scale) scale = d;
  }
  if (scale < 1e-6) scale = 1.0;
  final out = <double>[];
  for (final r in rel) {
    out
      ..add(r[0] / scale)
      ..add(r[1] / scale)
      ..add(r[2] / scale);
  }
  return out;
}

/// [hands]      : daftar tangan hasil MediaPipe (tiap tangan 21 Landmark), urutan dari detektor.
/// [imageWidth], [imageHeight] : ukuran citra TEGAK (setelah rotasi) yang dikirim ke MediaPipe.
/// [mirrorX]    : true bila gambar kamera depan ter-mirror berbeda dengan data latih
///                (tentukan lewat uji tombol 'm' di 1_uji_kamera/webcam_test.py).
/// [imageFeatures] wajib berisi 18 fitur ROI dalam urutan [kImageFeatureNames].
/// Mengembalikan 144 fitur, atau null bila tidak ada tangan.
List<double>? buildFeatureVector(
  List<List<Landmark>> hands, {
  required int imageWidth,
  required int imageHeight,
  required List<double> imageFeatures,
  bool mirrorX = false,
}) {
  var used = hands.where((h) => h.length == kLandmarksPerHand).take(2).toList();
  if (used.isEmpty) return null;

  final side = math.max(imageWidth, imageHeight).toDouble();
  final sx = imageWidth / side, sy = imageHeight / side;

  // Langkah 2: urut kiri -> kanan berdasarkan x Wrist (setelah mirror bila aktif).
  double wristX(List<Landmark> h) => (mirrorX ? 1.0 - h[0].x : h[0].x) * sx;
  used.sort((a, b) => wristX(a).compareTo(wristX(b)));

  if (imageFeatures.length != kImageFeatureCount) {
    throw ArgumentError('Fitur citra harus $kImageFeatureCount angka');
  }
  final vec = List<double>.filled(kFeatureCount, 0.0);
  for (var i = 0; i < imageFeatures.length; i++) {
    vec[126 + i] = imageFeatures[i];
  }
  for (var i = 0; i < used.length; i++) {
    final f = _normalizeHand(used[i], sx, sy, mirrorX);
    for (var j = 0; j < kFeaturesPerHand; j++) {
      vec[i * kFeaturesPerHand + j] = f[j];
    }
  }
  return vec;
}
