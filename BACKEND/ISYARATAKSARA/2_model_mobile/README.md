# Folder 2 - Model untuk Mobile
Jalankan `train_export.py`, lalu `python export_landmark_mobile.py`. Skrip kedua
membuat ulang artefak Android ONNX dari 126 kolom landmark CSV. Model riset
memakai 18 fitur citra tambahan, sedangkan pipeline kamera Android mengirim
landmark saja. Hasil yang dikirim ke mobile: **`output/mobile_package/`** (juga `mobile_package.zip`):

| File | Fungsi |
|---|---|
| `rf_bisindo_model.dart` | Model RF ringkas sebagai kode Dart (offline, tanpa plugin ML) |
| `bisindo_labels.dart` | Urutan label A-Z (= indeks output model) |
| `rf_bisindo_model.onnx` | Alternatif ONNX (`onnxruntime`) |
| `model_metadata.json` | Spesifikasi input 126 landmark, normalisasi, dan label berurutan |
| `test_vectors.json` | 25 vektor uji untuk membuktikan Dart == Python |

## Paket Dart (`dart/`)
`train_export.py` otomatis menyalin file model ke `dart/lib/` dan test vector ke `dart/test/`.
```bash
cd 2_model_mobile/dart
dart pub get
dart test        # features_test (aturan normalisasi) + bisindo_classifier_test (Dart == scikit-learn)
```
Pakai di Flutter: salin isi `dart/lib/*.dart` ke `lib/ml/` aplikasi, lalu:
```dart
final feats = buildFeatureVector(hands, imageWidth: w, imageHeight: h, mirrorX: false);
if (feats != null) {
  final top = classifier.predictTop(feats);          // Top-3
  final letter = smoother.update(top.first);          // huruf stabil atau null
}
```
`hands` = daftar tangan dari plugin MediaPipe Hand Landmarker (tiap tangan 21 `Landmark(x, y, z)`).
Bagian kamera + plugin landmark di Flutter belum termasuk di paket ini.
