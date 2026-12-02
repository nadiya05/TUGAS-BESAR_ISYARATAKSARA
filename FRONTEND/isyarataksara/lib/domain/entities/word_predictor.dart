import 'dart:math' as math;

class DictionaryWord {
  final String word;
  final double frequency;
  const DictionaryWord(this.word, this.frequency);
}

class WordSuggestion {
  final String word;
  final double c1, c2, c3, score;
  const WordSuggestion(this.word, this.c1, this.c2, this.c3, this.score);
}

class WordPredictor {
  final List<DictionaryWord> dictionary;
  final List<double> weights;
  WordPredictor(this.dictionary, {this.weights = const [0.4, 0.3, 0.3]}) {
    if (weights.length != 3 ||
        weights.any((w) => w < 0) ||
        (weights[0] + weights[1] + weights[2] - 1).abs() > 1e-9) {
      throw ArgumentError(
        'Bobot SAW harus tiga angka nonnegatif dengan jumlah 1.',
      );
    }
  }

  factory WordPredictor.fromJson(Map<String, dynamic> json) {
    final entries = json['words'] as List<dynamic>;
    return WordPredictor(
      entries.map((item) {
        final row = item as Map<String, dynamic>;
        return DictionaryWord(
          (row['word'] as String).toUpperCase(),
          (row['frequency'] as num).toDouble(),
        );
      }).toList(),
    );
  }

  List<WordSuggestion> predict(
    List<String> letters, {
    Map<String, double> confidences = const {},
    int limit = 12,
  }) {
    final stock = <String, int>{};
    for (final raw in letters) {
      final letter = raw.toUpperCase();
      if (letter.length == 1) stock[letter] = (stock[letter] ?? 0) + 1;
    }
    final total = stock.values.fold<int>(0, (a, b) => a + b);
    if (total == 0 || limit <= 0) return [];
    final normalizedC2 =
        dictionary.isNotEmpty &&
        dictionary.every(
          (entry) => entry.frequency >= 0.1 && entry.frequency <= 1.0,
        );
    final rows = <({String word, double c1, double freq, double c3})>[];
    for (final entry in dictionary) {
      final counts = <String, int>{};
      for (final letter in entry.word.split('')) {
        counts[letter] = (counts[letter] ?? 0) + 1;
      }
      if (entry.word.isEmpty ||
          counts.entries.any((e) => e.value > (stock[e.key] ?? 0))) {
        continue;
      }
      final c3 =
          counts.entries.fold<double>(
            0,
            (sum, e) => sum + (confidences[e.key] ?? 0.0) * e.value,
          ) /
          entry.word.length;
      rows.add((
        word: entry.word,
        c1: entry.word.length / total,
        freq: normalizedC2
            ? math.max(entry.frequency, 0)
            : math.log(1 + math.max(entry.frequency, 0)),
        c3: c3,
      ));
    }
    final raw = letters
        .map((e) => e.toUpperCase())
        .where((e) => e.length == 1)
        .join();
    if (rows.isEmpty) {
      if (raw.isEmpty) return [];
      final c3 =
          raw
              .split('')
              .fold<double>(0, (sum, c) => sum + (confidences[c] ?? 0)) /
          raw.length;
      return [
        WordSuggestion(
          raw,
          1.0,
          0.1,
          c3,
          weights[0] + weights[1] * 0.1 + weights[2] * c3,
        ),
      ];
    }
    final maxFreq = rows.map((r) => r.freq).reduce(math.max);
    final ranked = rows.map((r) {
      final c2 = normalizedC2
          ? r.freq
          : (maxFreq == 0 ? 0.0 : r.freq / maxFreq);
      final score = weights[0] * r.c1 + weights[1] * c2 + weights[2] * r.c3;
      return WordSuggestion(r.word, r.c1, c2, r.c3, score);
    }).toList();
    ranked.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byLength = b.word.length.compareTo(a.word.length);
      return byLength != 0 ? byLength : a.word.compareTo(b.word);
    });
    final result = ranked.take(limit).toList();
    if (raw.isNotEmpty && !result.any((r) => r.word == raw)) {
      final c3 =
          raw
              .split('')
              .fold<double>(0, (sum, c) => sum + (confidences[c] ?? 0)) /
          raw.length;
      result.add(
        WordSuggestion(
          raw,
          1.0,
          0.1,
          c3,
          weights[0] + weights[1] * 0.1 + weights[2] * c3,
        ),
      );
    }
    return result;
  }
}
