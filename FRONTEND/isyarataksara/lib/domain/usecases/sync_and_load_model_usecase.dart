import '../repositories/gesture_repository.dart';

class SyncAndLoadModelUseCase {
  const SyncAndLoadModelUseCase(this.repository);
  final GestureRepository repository;
  Future<void> call() async {
    await repository.syncAndLoadModel();
    if (!repository.modelReady) {
      throw StateError('Model dan metadata belum siap untuk deteksi.');
    }
  }
}
