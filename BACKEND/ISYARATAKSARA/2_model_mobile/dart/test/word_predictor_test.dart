import 'dart:convert';
import 'dart:io';

import 'package:bisindo_classifier/word_predictor.dart';
import 'package:test/test.dart';

void main() {
  late WordPredictor predictor;
  setUp(() {
    final json =
        jsonDecode(File('assets/kamus_indonesia.json').readAsStringSync())
            as Map<String, dynamic>;
    predictor = WordPredictor.fromJson(json);
  });

  test('sub-anagram menyaring kata yang tidak tersedia hurufnya', () {
    final words = WordPredictor(const [
      DictionaryWord('BAJU', 700),
      DictionaryWord('BUKA', 650),
      DictionaryWord('AKU', 1000),
      DictionaryWord('KAU', 750),
      DictionaryWord('KAKI', 500),
    ])
        .predict('BJKAU'.split(''),
            confidences: {for (final c in 'BJKAU'.split('')) c: .9})
        .map((row) => row.word)
        .toSet();
    expect(words, containsAll(['BAJU', 'BUKA', 'AKU', 'KAU']));
    expect(words, isNot(contains('KAKI')));
  });

  test('input kosong tidak menghasilkan rekomendasi', () {
    expect(predictor.predict([]), isEmpty);
  });

  test('C2 wordfreq yang telah dinormalisasi dipertahankan', () {
    final normalized = WordPredictor(const [
      DictionaryWord('AKU', .25),
      DictionaryWord('KAU', 1.0),
    ]).predict('AKU'.split(''));
    expect(normalized.firstWhere((row) => row.word == 'AKU').c2, .25);
    expect(normalized.firstWhere((row) => row.word == 'KAU').c2, 1.0);
  });
}
