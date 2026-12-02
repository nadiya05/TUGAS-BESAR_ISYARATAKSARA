import 'package:camera/camera.dart';

import '../entities/prediction_result.dart';
import '../repositories/gesture_repository.dart';

class PredictOnDeviceGestureUseCase {
  const PredictOnDeviceGestureUseCase(this.repository);
  final GestureRepository repository;
  Stream<PredictionResult?> get predictions => repository.predictions;

  void call(
    CameraImage image,
    int orientation, {
    required bool isFrontCamera,
  }) =>
      repository.processFrame(image, orientation, isFrontCamera: isFrontCamera);
}
