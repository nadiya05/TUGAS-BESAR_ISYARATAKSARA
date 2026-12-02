// ISYARATAKSARA - Klasifikasi huruf BISINDO dari 144 fitur gabungan.
// Membutuhkan 2 file hasil training (otomatis disalin oleh train_export.py ke folder lib ini):
//   rf_bisindo_model.dart  (fungsi score())     bisindo_labels.dart (kBisindoLabels)
import 'dart:collection';

import 'bisindo_features.dart';
import 'bisindo_labels.dart';
import 'rf_bisindo_model.dart' as rf;

class Prediction {
  final String label;
  final double probability;
  const Prediction(this.label, this.probability);
  @override
  String toString() => '$label (${(probability * 100).toStringAsFixed(1)}%)';
}

class BisindoClassifier {
  /// Probabilitas tiap kelas, urutan = kBisindoLabels.
  List<double> probabilities(List<double> features) {
    if (features.length != kFeatureCount) {
      throw ArgumentError(
          'Fitur harus $kFeatureCount angka, dapat ${features.length}');
    }
    return rf.score(features);
  }

  /// Top-k prediksi, probabilitas tertinggi lebih dulu.
  List<Prediction> predictTop(List<double> features, {int k = 3}) {
    final p = probabilities(features);
    final idx = List<int>.generate(p.length, (i) => i)
      ..sort((a, b) => p[b].compareTo(p[a]));
    return idx.take(k).map((i) => Prediction(kBisindoLabels[i], p[i])).toList();
  }
}

/// Voting beberapa frame terakhir agar huruf di layar tidak berkedip
/// (sama dengan logika di webcam_test.py: 7 frame, minimal 4 suara, prob >= 0.5).
class PredictionSmoother {
  final int window, minVotes;
  final double minProbability;
  final Queue<String> _history = Queue<String>();

  PredictionSmoother(
      {this.window = 7, this.minVotes = 4, this.minProbability = 0.5});

  /// Panggil tiap frame. Kirim null bila tangan tidak terdeteksi. Mengembalikan huruf stabil atau null.
  String? update(Prediction? top) {
    if (top == null) {
      _history.clear();
      return null;
    }
    _history.addLast(top.probability >= minProbability ? top.label : '?');
    while (_history.length > window) {
      _history.removeFirst();
    }
    final counts = <String, int>{};
    for (final l in _history) {
      counts[l] = (counts[l] ?? 0) + 1;
    }
    final best = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return (best.value >= minVotes && best.key != '?') ? best.key : null;
  }

  void reset() => _history.clear();
}
