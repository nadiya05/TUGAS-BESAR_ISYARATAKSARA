import 'dart:math' as math;
import 'package:bisindo_classifier/bisindo_features.dart';
import 'package:test/test.dart';

List<Landmark> fakeHand(double ox, double oy) => List.generate(
    21, (i) => Landmark(ox + i * 0.01, oy + (i % 5) * 0.02, i * 0.001));

void main() {
  test('urutan fitur citra sama dengan kontrak Python (18 kolom)', () {
    expect(kImageFeatureNames.length, kImageFeatureCount);
    expect(kFeatureCount, 144);
  });

  test('tanpa tangan -> null', () {
    expect(
        buildFeatureVector([],
            imageWidth: 640,
            imageHeight: 480,
            imageFeatures: List<double>.filled(18, 0.0)),
        isNull);
  });

  test('1 tangan: 144 fitur, Wrist 0, jarak terjauh = 1, sisa 63 fitur = 0',
      () {
    final v = buildFeatureVector([fakeHand(0.3, 0.4)],
        imageWidth: 640,
        imageHeight: 480,
        imageFeatures: List<double>.filled(18, 0.0))!;
    expect(v.length, 144);
    expect(v.sublist(0, 3), [0.0, 0.0, 0.0]);
    var maxD = 0.0;
    for (var i = 0; i < 21; i++) {
      maxD = math.max(
          maxD,
          math.sqrt(v[i * 3] * v[i * 3] +
              v[i * 3 + 1] * v[i * 3 + 1] +
              v[i * 3 + 2] * v[i * 3 + 2]));
    }
    expect(maxD, closeTo(1.0, 1e-9));
    expect(v.sublist(63, 126).every((e) => e == 0.0), isTrue);
    expect(v.sublist(126).every((e) => e == 0.0), isTrue);
  });

  test('invarian terhadap posisi tangan di citra', () {
    final a = buildFeatureVector([fakeHand(0.1, 0.1)],
        imageWidth: 640,
        imageHeight: 480,
        imageFeatures: List<double>.filled(18, 0.0))!;
    final b = buildFeatureVector([fakeHand(0.5, 0.3)],
        imageWidth: 640,
        imageHeight: 480,
        imageFeatures: List<double>.filled(18, 0.0))!;
    for (var i = 0; i < 144; i++) {
      expect(a[i], closeTo(b[i], 1e-9));
    }
  });

  test('2 tangan diurutkan kiri -> kanan, urutan input tidak berpengaruh', () {
    final left = fakeHand(0.1, 0.5), right = fakeHand(0.6, 0.5);
    final v1 = buildFeatureVector([left, right],
        imageWidth: 640,
        imageHeight: 480,
        imageFeatures: List<double>.filled(18, 0.0))!;
    final v2 = buildFeatureVector([right, left],
        imageWidth: 640,
        imageHeight: 480,
        imageFeatures: List<double>.filled(18, 0.0))!;
    expect(v1, v2);
  });
}
