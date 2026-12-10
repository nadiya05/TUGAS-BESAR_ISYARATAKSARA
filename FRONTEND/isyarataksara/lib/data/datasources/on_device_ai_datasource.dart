import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:onnxruntime/onnxruntime.dart';

import '../../core/utils/landmark_normalizer.dart';

class OnDeviceAiDataSource {
  static const MethodChannel _handChannel = MethodChannel(
    'isyarataksara/mediapipe_hands',
  );
  OrtSession? _ortSession;
  final StreamController<Map<String, dynamic>?> _predictions =
      StreamController<Map<String, dynamic>?>.broadcast();
  List<String> _labels = [];
  String? _inputName;
  String? _probabilityOutputName;
  int _frameWidth = 0;
  int _frameHeight = 0;
  int _sensorOrientation = 0;
  bool _inferenceBusy = false;
  bool _frameBusy = false;
  bool _landmarkerReady = false;
  int _inputFeatureCount = LandmarkNormalizer.numFeatures;

  Stream<Map<String, dynamic>?> get predictions => _predictions.stream;

  bool get isReady =>
      _landmarkerReady &&
      _ortSession != null &&
      _labels.length == 26 &&
      _inputName != null &&
      _probabilityOutputName != null;

  Future<void> initialize({
    required String localOnnxPath,
    required String localMetadataPath,
  }) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'Deteksi kamera saat ini hanya didukung pada Android.',
      );
    }
    if (isReady) return;
    OrtEnv.instance.init();

    OrtSession? pendingSession;
    try {
      final metaJson = jsonDecode(await File(localMetadataPath).readAsString());
      if (metaJson is! Map<String, dynamic>) {
        throw const FormatException('Metadata model harus berupa JSON object.');
      }
      final rawLabels = metaJson['labels'];
      if (rawLabels is! List ||
          rawLabels.isEmpty ||
          rawLabels.any((label) => label is! String || label.trim().isEmpty)) {
        throw const FormatException(
          'Metadata model harus memiliki daftar labels yang valid.',
        );
      }
      final labels = rawLabels
          .cast<String>()
          .map((label) => label.toUpperCase())
          .toList();
      if (labels.toSet().length != 26 ||
          !labels.toSet().containsAll('ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split(''))) {
        throw const FormatException(
          'Metadata BISINDO harus berisi satu label unik untuk setiap huruf A-Z.',
        );
      }
      final featureCount = metaJson['n_features'] is int
          ? metaJson['n_features'] as int
          : LandmarkNormalizer.numFeatures;
      if (featureCount != LandmarkNormalizer.numFeatures) {
        throw FormatException(
          'Jumlah fitur model tidak didukung: $featureCount.',
        );
      }

      final sessionOptions = OrtSessionOptions();
      try {
        pendingSession = OrtSession.fromFile(
          File(localOnnxPath),
          sessionOptions,
        );
      } finally {
        sessionOptions.release();
      }
      final session = pendingSession;
      if (session.inputNames.isEmpty || session.outputNames.isEmpty) {
        throw const FormatException(
          'Model ONNX tidak memiliki input atau output.',
        );
      }
      final configuredInput = metaJson['input_name'];
      final configuredProbabilities = metaJson['probability_output'];
      final inputName = configuredInput is String && configuredInput.isNotEmpty
          ? configuredInput
          : session.inputNames.first;
      final probabilityOutput =
          configuredProbabilities is String &&
              configuredProbabilities.isNotEmpty
          ? configuredProbabilities
          : session.outputNames.cast<String?>().firstWhere(
              (name) => name!.toLowerCase().contains('prob'),
              orElse: () => session.outputNames.length > 1
                  ? session.outputNames[1]
                  : null,
            );
      if (!session.inputNames.contains(inputName) ||
          probabilityOutput == null ||
          !session.outputNames.contains(probabilityOutput)) {
        throw const FormatException(
          'Nama input atau output probabilitas metadata tidak cocok dengan model ONNX.',
        );
      }

      await _handChannel.invokeMethod<void>('initialize');
      _labels = labels;
      _inputFeatureCount = featureCount;
      _ortSession = session;
      _inputName = inputName;
      _probabilityOutputName = probabilityOutput;
      _landmarkerReady = true;
      pendingSession = null;
    } catch (_) {
      pendingSession?.release();
      _landmarkerReady = false;
      _ortSession?.release();
      _ortSession = null;
      _labels = [];
      _inputFeatureCount = LandmarkNormalizer.numFeatures;
      _inputName = null;
      _probabilityOutputName = null;
      rethrow;
    }
  }

  /// Passes camera frames into MediaPipe's native live-stream worker.
  void predictFromCameraImage(
    CameraImage image,
    int sensorOrientation, {
    bool isFrontCamera = true,
  }) {
    if (!isReady) return;
    if (image.planes.length < 3 || image.planes[1].bytesPerPixel == null) {
      if (!_predictions.isClosed) {
        _predictions.addError(
          const FormatException(
            'Format frame kamera tidak mendukung deteksi tangan.',
          ),
        );
      }
      return;
    }
    _frameWidth = image.width;
    _frameHeight = image.height;
    _sensorOrientation = sensorOrientation;
    // CameraImage is the unmirrored sensor buffer. Training images are also
    // unmirrored, so the native MediaPipe bitmap must preserve that orientation.
    if (_frameBusy) return;
    _frameBusy = true;
    _detectFrame(image, sensorOrientation);
  }

  Future<void> _detectFrame(CameraImage image, int sensorOrientation) async {
    try {
      final hands = await _handChannel.invokeListMethod<dynamic>('detect', {
        'width': image.width,
        'height': image.height,
        'y': image.planes[0].bytes,
        'u': image.planes[1].bytes,
        'v': image.planes[2].bytes,
        'yRowStride': image.planes[0].bytesPerRow,
        'uRowStride': image.planes[1].bytesPerRow,
        'uPixelStride': image.planes[1].bytesPerPixel!,
        'vRowStride': image.planes[2].bytesPerRow,
        'vPixelStride': image.planes[2].bytesPerPixel!,
        'rotation': sensorOrientation,
        'mirror': false,
      });
      await _handleLandmarks(hands ?? const <dynamic>[]);
    } catch (error, stackTrace) {
      if (!_predictions.isClosed) _predictions.addError(error, stackTrace);
    } finally {
      _frameBusy = false;
    }
  }

  void processFrame(
    CameraImage image,
    int sensorOrientation, {
    required bool isFrontCamera,
  }) => predictFromCameraImage(
    image,
    sensorOrientation,
    isFrontCamera: isFrontCamera,
  );

  Future<void> _handleLandmarks(List<dynamic> hands) async {
    if (_predictions.isClosed || !isReady) return;
    if (hands.isEmpty) {
      _predictions.add({'letter': '', 'confidence': 0.0, 'handCount': 0});
      return;
    }
    if (_inferenceBusy || _frameWidth == 0 || _frameHeight == 0) return;
    _inferenceBusy = true;
    try {
      final convertedHands = hands.map((handData) {
        final hand = handData as Map<dynamic, dynamic>;
        final points = hand['landmarks'] as List<dynamic>;
        return points.map((rawPoint) {
          final point = rawPoint as Map<dynamic, dynamic>;
          return LandmarkPoint(
            (point['x'] as num).toDouble(),
            (point['y'] as num).toDouble(),
            (point['z'] as num).toDouble(),
          );
        }).toList();
      }).toList();
      final rotated = _sensorOrientation == 90 || _sensorOrientation == 270;
      final features = LandmarkNormalizer.normalizeHands(
        convertedHands,
        frameWidth: (rotated ? _frameHeight : _frameWidth).toDouble(),
        frameHeight: (rotated ? _frameWidth : _frameHeight).toDouble(),
      );
      if (features == null) {
        _predictions.add({
          'letter': '',
          'confidence': 0.0,
          'handCount': hands.length,
        });
        return;
      }
      final prediction = await _classify(features);
      prediction['handCount'] = hands.length;
      if (!_predictions.isClosed) _predictions.add(prediction);
    } catch (error, stackTrace) {
      if (!_predictions.isClosed) _predictions.addError(error, stackTrace);
    } finally {
      _inferenceBusy = false;
    }
  }

  Future<Map<String, dynamic>> _classify(Float32List features) async {
    final modelFeatures = features;
    final input = OrtValueTensor.createTensorWithDataList(modelFeatures, [
      1,
      _inputFeatureCount,
    ]);
    final runOptions = OrtRunOptions();
    List<OrtValue?>? outputs;
    try {
      outputs = await _ortSession!.runAsync(
        runOptions,
        {_inputName!: input},
        [_probabilityOutputName!],
      );
      if (outputs == null || outputs.isEmpty || outputs.first == null) {
        throw StateError('Model ONNX tidak menghasilkan output probabilitas.');
      }
      final raw = outputs.first!.value;
      final probabilities = _flattenNumericOutput(raw);
      if (probabilities == null || probabilities.isEmpty) {
        throw StateError('Format output probabilitas model tidak valid.');
      }
      if (probabilities.length != _labels.length) {
        throw StateError(
          'Jumlah kelas pada output model tidak cocok dengan metadata.',
        );
      }
      var bestIndex = 0;
      var bestProbability = probabilities.first;
      for (var index = 1; index < probabilities.length; index++) {
        if (probabilities[index] > bestProbability) {
          bestProbability = probabilities[index];
          bestIndex = index;
        }
      }
      return {'letter': _labels[bestIndex], 'confidence': bestProbability};
    } finally {
      input.release();
      runOptions.release();
      for (final output in outputs ?? const <OrtValue?>[]) {
        output?.release();
      }
    }
  }

  List<double>? _flattenNumericOutput(Object? value) {
    if (value is num) return [value.toDouble()];
    if (value is! List) return null;
    final flattened = <double>[];
    for (final item in value) {
      final values = _flattenNumericOutput(item);
      if (values == null) return null;
      flattened.addAll(values);
    }
    return flattened;
  }

  void dispose() {
    if (_landmarkerReady) {
      _handChannel.invokeMethod<void>('dispose');
    }
    _landmarkerReady = false;
    _ortSession?.release();
    _ortSession = null;
    _labels = [];
    _inputFeatureCount = LandmarkNormalizer.numFeatures;
    _inputName = null;
    _probabilityOutputName = null;
    unawaited(_predictions.close());
  }
}
