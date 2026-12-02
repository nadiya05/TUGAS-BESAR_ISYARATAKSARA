import 'dart:io';

import 'package:camera/camera.dart';

import '../../domain/entities/prediction_result.dart';
import '../../domain/repositories/gesture_repository.dart';
import '../datasources/model_remote_datasource.dart';
import '../datasources/on_device_ai_datasource.dart';

class GestureRepositoryImpl implements GestureRepository {
  GestureRepositoryImpl({
    required OnDeviceAiDataSource aiDataSource,
    required ModelRemoteDataSource modelRemoteDataSource,
    required Future<Directory> Function() getApplicationDirectory,
  }) : _ai = aiDataSource,
       _remote = modelRemoteDataSource,
       _getDirectory = getApplicationDirectory;
  final OnDeviceAiDataSource _ai;
  final ModelRemoteDataSource _remote;
  final Future<Directory> Function() _getDirectory;

  @override
  bool get modelReady => _ai.isReady;

  @override
  Stream<PredictionResult?> get predictions => _ai.predictions.map((result) {
    if (result == null) return null;
    return PredictionResult(
      letter: result['letter'] as String,
      confidence: (result['confidence'] as num).toDouble(),
      handCount: (result['handCount'] as num?)?.toInt() ?? 0,
    );
  });

  @override
  Future<void> syncAndLoadModel() async {
    if (_ai.isReady) return;
    final dir = await _getDirectory();
    final modelPath = '${dir.path}/rf_bisindo_model.onnx';
    final metadataPath = '${dir.path}/model_metadata.json';
    final model = File(modelPath);
    final metadata = File(metadataPath);
    final hasCachedModel =
        await model.exists() &&
        await metadata.exists() &&
        await model.length() > 0 &&
        await metadata.length() > 0;
    final modelBackup = File('$modelPath.cachedbackup');
    final metadataBackup = File('$metadataPath.cachedbackup');
    if (hasCachedModel) {
      await model.copy(modelBackup.path);
      await metadata.copy(metadataBackup.path);
    }
    var downloaded = false;
    try {
      await _remote.downloadLatest(
        modelPath: modelPath,
        metadataPath: metadataPath,
      );
      downloaded = true;
    } catch (_) {
      if (!hasCachedModel) rethrow;
    }
    try {
      await _ai.initialize(
        localOnnxPath: modelPath,
        localMetadataPath: metadataPath,
      );
      if (!_ai.isReady) {
        throw StateError('Model dan metadata belum siap untuk deteksi.');
      }
    } catch (error, stackTrace) {
      if (downloaded && hasCachedModel) {
        await modelBackup.copy(modelPath);
        await metadataBackup.copy(metadataPath);
        try {
          await _ai.initialize(
            localOnnxPath: modelPath,
            localMetadataPath: metadataPath,
          );
          if (_ai.isReady) return;
        } catch (_) {
          /* Keep the original downloaded-model error for the user. */
        }
      }
      Error.throwWithStackTrace(error, stackTrace);
    } finally {
      if (await modelBackup.exists()) await modelBackup.delete();
      if (await metadataBackup.exists()) await metadataBackup.delete();
    }
  }

  @override
  void processFrame(
    CameraImage image,
    int orientation, {
    required bool isFrontCamera,
  }) {
    _ai.processFrame(image, orientation, isFrontCamera: isFrontCamera);
  }

  void dispose() => _ai.dispose();
}
