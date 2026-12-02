import 'package:camera/camera.dart';

import '../entities/prediction_result.dart';

abstract interface class GestureRepository {
  Future<void> syncAndLoadModel();
  bool get modelReady;
  Stream<PredictionResult?> get predictions;
  void processFrame(
    CameraImage image,
    int orientation, {
    required bool isFrontCamera,
  });
}
