class PredictionResult {
  const PredictionResult({
    required this.letter,
    required this.confidence,
    this.handCount = 0,
  });
  final String letter;
  final double confidence;
  final int handCount;
}
