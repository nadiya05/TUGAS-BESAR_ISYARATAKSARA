import 'dart:async';
import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecases/sync_and_load_model_usecase.dart';

enum ModelSyncStatus { idle, loading, ready, failure }

class ModelSyncState {
  const ModelSyncState(this.status, {this.message});
  final ModelSyncStatus status;
  final String? message;
}

class ModelSyncCubit extends Cubit<ModelSyncState> {
  ModelSyncCubit(this._sync)
    : super(const ModelSyncState(ModelSyncStatus.idle));
  final SyncAndLoadModelUseCase _sync;
  Future<void>? _inFlight;

  Future<void> sync() {
    if (isClosed) return Future<void>.value();
    return _inFlight ??= _syncAndEmit().whenComplete(() => _inFlight = null);
  }

  Future<void> _syncAndEmit() async {
    emit(const ModelSyncState(ModelSyncStatus.loading));
    try {
      await _sync();
      if (!isClosed) emit(const ModelSyncState(ModelSyncStatus.ready));
    } catch (error) {
      if (!isClosed) {
        emit(
          ModelSyncState(ModelSyncStatus.failure, message: _messageFor(error)),
        );
      }
    }
  }

  String _messageFor(Object error) => switch (error) {
    SocketException() =>
      'Server model tidak dapat dijangkau. Periksa koneksi dan alamat API.',
    TimeoutException() => 'Server model terlalu lama merespons. Coba lagi.',
    HttpException() =>
      'Server model mengembalikan respons yang gagal. Coba lagi nanti.',
    FormatException() =>
      'Metadata/model tidak cocok: ${(error as FormatException).message}',
    UnsupportedError() => 'Deteksi kamera hanya tersedia pada Android.',
    _ => error.toString().replaceFirst('Bad state: ', ''),
  };
}
