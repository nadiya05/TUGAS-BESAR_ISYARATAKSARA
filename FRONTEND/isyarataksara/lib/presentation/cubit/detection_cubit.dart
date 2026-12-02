import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/prediction_result.dart';
import '../../domain/entities/word_predictor.dart';
import '../../domain/usecases/predict_on_device_gesture_usecase.dart';

class DetectionState {
  const DetectionState({
    this.letters = '',
    this.stableLetter,
    this.stableFrames = 0,
    this.isCoolingDown = false,
    this.suggestions = const [],
    this.rawLetter = '',
    this.confidence = 0,
    this.handCount = 0,
  });

  final String letters;
  final String? stableLetter;
  final int stableFrames;
  final bool isCoolingDown;
  final List<WordSuggestion> suggestions;
  final String rawLetter;
  final double confidence;
  final int handCount;
}

class DetectionCubit extends Cubit<DetectionState> {
  DetectionCubit(this._predict, this._wordPredictor)
    : super(const DetectionState()) {
    _predictionSubscription = _predict.predictions.listen(
      _onPrediction,
      onError: (_, _) => _addMiss(),
    );
  }

  final PredictOnDeviceGestureUseCase _predict;
  final WordPredictor _wordPredictor;
  final Map<String, double> _confidences = {};
  late final StreamSubscription<PredictionResult?> _predictionSubscription;

  static const int _windowSize = 8;
  static const int _votesToConfirm = 6;
  static const int _neutralFramesToRelease = 3;
  static const double _minimumConfidence = 0.50;
  static const Duration _handTransitionPause = Duration(milliseconds: 250);
  static const Duration _captureCooldown = Duration(seconds: 1);

  final List<String?> _votes = [];
  DateTime _nextCaptureAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? _lastCapturedLetter;
  bool _sawNeutralAfterCapture = true;
  int _neutralFrames = _neutralFramesToRelease;
  int _lastHandCount = 0;
  DateTime _acceptPredictionsAfter = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _cooldownTimer;

  void process(
    CameraImage image,
    int orientation, {
    required bool isFrontCamera,
  }) {
    if (isClosed) return;
    _predict(image, orientation, isFrontCamera: isFrontCamera);
  }

  void _onPrediction(PredictionResult? prediction) {
    if (isClosed) return;
    if (prediction == null || prediction.letter.isEmpty) {
      _lastHandCount = prediction?.handCount ?? 0;
      _addMiss();
      _neutralFrames++;
      if (_neutralFrames >= _neutralFramesToRelease) {
        _sawNeutralAfterCapture = true;
      }
      _emitCurrent(
        rawLetter: '',
        confidence: 0,
        handCount: prediction?.handCount ?? 0,
      );
      return;
    }

    final now = DateTime.now();
    if (_lastHandCount != prediction.handCount) {
      if (prediction.handCount == 2) {
        _acceptPredictionsAfter = now.add(_handTransitionPause);
        _votes.clear();
      }
      _lastHandCount = prediction.handCount;
    }

    final letter = prediction.letter.toUpperCase();
    final validLetter = RegExp(r'^[A-Z]$').hasMatch(letter);
    if (!validLetter || prediction.confidence < _minimumConfidence) {
      _addMiss();
      _neutralFrames++;
      if (_neutralFrames >= _neutralFramesToRelease) {
        _sawNeutralAfterCapture = true;
      }
      _emitCurrent(
        rawLetter: letter,
        confidence: prediction.confidence,
        handCount: prediction.handCount,
      );
      return;
    }

    _neutralFrames = 0;
    _votes.add(letter);
    if (_votes.length > _windowSize) _votes.removeAt(0);
    _confidences[letter] = prediction.confidence;
    final counts = <String, int>{};
    for (final vote in _votes) {
      if (vote != null) counts.update(vote, (n) => n + 1, ifAbsent: () => 1);
    }
    final winner = counts.entries.fold<MapEntry<String, int>?>(
      null,
      (best, entry) => best == null || entry.value > best.value ? entry : best,
    );
    if (winner == null || winner.value < _votesToConfirm) {
      _emitCurrent(
        rawLetter: letter,
        confidence: prediction.confidence,
        handCount: prediction.handCount,
      );
      return;
    }

    final stableLetter = winner.key;
    if (now.isBefore(_acceptPredictionsAfter)) {
      _emitCurrent(
        rawLetter: letter,
        confidence: prediction.confidence,
        handCount: prediction.handCount,
      );
      return;
    }

    final sameAsLast = stableLetter == _lastCapturedLetter;
    final coolingDown = now.isBefore(_nextCaptureAt);
    final canCapture = !sameAsLast || _sawNeutralAfterCapture;
    if (canCapture && (!coolingDown || !sameAsLast)) {
      _capture(stableLetter, prediction);
      return;
    }

    emit(
      DetectionState(
        letters: state.letters,
        suggestions: state.suggestions,
        stableLetter: stableLetter,
        stableFrames: winner.value,
        isCoolingDown: coolingDown,
        rawLetter: letter,
        confidence: prediction.confidence,
        handCount: prediction.handCount,
      ),
    );
  }

  void _capture(String letter, PredictionResult prediction) {
    _lastCapturedLetter = letter;
    _sawNeutralAfterCapture = false;
    _neutralFrames = 0;
    _nextCaptureAt = DateTime.now().add(_captureCooldown);
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer(_captureCooldown, _finishCooldown);

    final letters = '${state.letters}$letter';
    emit(
      DetectionState(
        letters: letters,
        suggestions: _suggest(letters),
        stableLetter: letter,
        stableFrames: _votesToConfirm,
        isCoolingDown: true,
        rawLetter: letter,
        confidence: prediction.confidence,
        handCount: prediction.handCount,
      ),
    );
    _votes.clear();
  }

  void _addMiss() {
    _votes.add(null);
    if (_votes.length > _windowSize) _votes.removeAt(0);
  }

  void _emitCurrent({
    required String rawLetter,
    required double confidence,
    required int handCount,
  }) {
    final counts = <String, int>{};
    for (final vote in _votes) {
      if (vote != null) counts.update(vote, (n) => n + 1, ifAbsent: () => 1);
    }
    final best = counts.entries.fold<MapEntry<String, int>?>(
      null,
      (current, entry) =>
          current == null || entry.value > current.value ? entry : current,
    );
    emit(
      DetectionState(
        letters: state.letters,
        suggestions: state.suggestions,
        stableLetter: best != null && best.value >= _votesToConfirm
            ? best.key
            : null,
        stableFrames: best?.value ?? 0,
        isCoolingDown: DateTime.now().isBefore(_nextCaptureAt),
        rawLetter: rawLetter,
        confidence: confidence,
        handCount: handCount,
      ),
    );
  }

  void _finishCooldown() {
    if (isClosed) return;
    emit(
      DetectionState(
        letters: state.letters,
        suggestions: state.suggestions,
        stableLetter: state.stableLetter,
        stableFrames: state.stableFrames,
        isCoolingDown: false,
        rawLetter: state.rawLetter,
        confidence: state.confidence,
        handCount: state.handCount,
      ),
    );
  }

  void reset() {
    if (isClosed) return;
    _cooldownTimer?.cancel();
    _votes.clear();
    _lastCapturedLetter = null;
    _sawNeutralAfterCapture = true;
    _neutralFrames = _neutralFramesToRelease;
    _nextCaptureAt = DateTime.fromMillisecondsSinceEpoch(0);
    _confidences.clear();
    _lastHandCount = 0;
    _acceptPredictionsAfter = DateTime.fromMillisecondsSinceEpoch(0);
    emit(const DetectionState());
  }

  void deleteLast() {
    if (isClosed || state.letters.isEmpty) return;
    final letters = state.letters.substring(0, state.letters.length - 1);
    emit(
      DetectionState(
        letters: letters,
        suggestions: _suggest(letters),
        stableLetter: state.stableLetter,
        stableFrames: state.stableFrames,
        isCoolingDown: state.isCoolingDown,
        rawLetter: state.rawLetter,
        confidence: state.confidence,
        handCount: state.handCount,
      ),
    );
  }

  List<WordSuggestion> _suggest(String letters) =>
      _wordPredictor.predict(letters.split(''), confidences: _confidences);

  @override
  Future<void> close() async {
    _cooldownTimer?.cancel();
    await _predictionSubscription.cancel();
    await super.close();
  }
}
