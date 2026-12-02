// Memastikan model Dart (hasil m2cgen) menghasilkan keluaran SAMA dengan scikit-learn.
// Prasyarat: train_export.py sudah dijalankan (menyalin rf_bisindo_model.dart, bisindo_labels.dart,
// dan test/test_vectors.json ke folder ini).
import 'dart:convert';
import 'dart:io';
import 'package:bisindo_classifier/bisindo_classifier.dart';
import 'package:bisindo_classifier/bisindo_labels.dart';
import 'package:test/test.dart';

void main() {
  final data = jsonDecode(File('test/test_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final vectors = data['vectors'] as List;
  final clf = BisindoClassifier();

  test('urutan label sama dengan Python', () {
    expect(kBisindoLabels, (data['labels'] as List).cast<String>());
  });

  test('label & probabilitas Dart == scikit-learn pada semua test vector', () {
    for (final item in vectors) {
      final f = (item['features'] as List).map((e) => (e as num).toDouble()).toList();
      final expectedProba = (item['expected_proba'] as List).map((e) => (e as num).toDouble()).toList();
      final p = clf.probabilities(f);
      expect(clf.predictTop(f, k: 1).first.label, item['expected_label']);
      for (var i = 0; i < p.length; i++) {
        expect(p[i], closeTo(expectedProba[i], 1e-6));
      }
    }
  });
}
