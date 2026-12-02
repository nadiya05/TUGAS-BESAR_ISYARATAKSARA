import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';

class ModelRemoteDataSource {
  ModelRemoteDataSource({required this._client});
  final http.Client _client;

  Future<void> downloadLatest({
    required String modelPath,
    required String metadataPath,
  }) async {
    final response = await _client
        .get(Uri.parse(ApiConstants.latestModelEndpoint))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw HttpException('Server model membalas HTTP ${response.statusCode}.');
    }
    final payload = jsonDecode(response.body);
    if (payload is! Map<String, dynamic>) {
      throw const FormatException(
        'Respons endpoint model harus berupa JSON object.',
      );
    }
    final data = payload['data'];
    final modelInfo = data is Map<String, dynamic> ? data : payload;
    final modelUrl = _findUrl(modelInfo, const [
      'model_url',
      'onnx_url',
      'model_download_url',
      'download_url',
      'model',
    ]);
    final metadataUrl = _findUrl(modelInfo, const [
      'metadata_url',
      'meta_url',
      'metadata_download_url',
      'metadata',
    ]);
    Uint8List modelBytes;
    String metadataBody;
    if (modelUrl != null && metadataUrl != null) {
      final modelResponse = await _client
          .get(_resolve(modelUrl))
          .timeout(const Duration(minutes: 2));
      final metadataResponse = await _client
          .get(_resolve(metadataUrl))
          .timeout(const Duration(seconds: 30));
      if (modelResponse.statusCode != 200 ||
          metadataResponse.statusCode != 200) {
        throw HttpException('Gagal mengunduh file model atau metadata.');
      }
      modelBytes = modelResponse.bodyBytes;
      metadataBody = metadataResponse.body;
    } else {
      final downloadUrl = _findUrl(modelInfo, const [
        'download_url',
        'package_url',
      ]);
      if (downloadUrl == null) {
        throw const FormatException(
          'Respons model tidak memiliki URL paket unduhan.',
        );
      }
      final packageResponse = await _client
          .get(_resolve(downloadUrl))
          .timeout(const Duration(minutes: 3));
      if (packageResponse.statusCode != 200) {
        throw HttpException('Gagal mengunduh paket model.');
      }
      final files = ZipDecoder().decodeBytes(packageResponse.bodyBytes);
      final modelEntry = files.firstWhere(
        (file) =>
            file.name.split('/').last == 'rf_bisindo_model.onnx' && file.isFile,
        orElse: () => throw const FormatException(
          'Paket tidak berisi rf_bisindo_model.onnx.',
        ),
      );
      final metadataEntry = files.firstWhere(
        (file) =>
            file.name.split('/').last == 'model_metadata.json' && file.isFile,
        orElse: () => throw const FormatException(
          'Paket tidak berisi model_metadata.json.',
        ),
      );
      modelBytes = Uint8List.fromList(modelEntry.content as List<int>);
      metadataBody = String.fromCharCodes(metadataEntry.content as List<int>);
    }
    final metadata = jsonDecode(metadataBody);
    if (metadata is! Map<String, dynamic> ||
        metadata['labels'] is! List ||
        (metadata['labels'] as List).isEmpty) {
      throw const FormatException(
        'Metadata model tidak memiliki daftar labels yang valid.',
      );
    }
    if (modelBytes.isEmpty) {
      throw const FormatException('File model yang diunduh kosong.');
    }

    final modelFile = File(modelPath);
    final metadataFile = File(metadataPath);
    final modelTemp = File('$modelPath.download');
    final metadataTemp = File('$metadataPath.download');
    final modelBackup = File('$modelPath.previous');
    final metadataBackup = File('$metadataPath.previous');
    await modelTemp.writeAsBytes(modelBytes, flush: true);
    await metadataTemp.writeAsString(metadataBody, flush: true);
    var modelBackedUp = false;
    var metadataBackedUp = false;
    try {
      if (await modelFile.exists()) {
        await modelFile.rename(modelBackup.path);
        modelBackedUp = true;
      }
      if (await metadataFile.exists()) {
        await metadataFile.rename(metadataBackup.path);
        metadataBackedUp = true;
      }
      await modelTemp.rename(modelFile.path);
      await metadataTemp.rename(metadataFile.path);
    } catch (_) {
      if (await modelFile.exists()) {
        await modelFile.delete();
      }
      if (await metadataFile.exists()) {
        await metadataFile.delete();
      }
      if (modelBackedUp && await modelBackup.exists()) {
        await modelBackup.rename(modelFile.path);
      }
      if (metadataBackedUp && await metadataBackup.exists()) {
        await metadataBackup.rename(metadataFile.path);
      }
      rethrow;
    } finally {
      if (await modelTemp.exists()) await modelTemp.delete();
      if (await metadataTemp.exists()) await metadataTemp.delete();
    }
    if (modelBackedUp && await modelBackup.exists()) {
      await modelBackup.delete();
    }
    if (metadataBackedUp && await metadataBackup.exists()) {
      await metadataBackup.delete();
    }
  }

  String? _findUrl(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value is Map<String, dynamic>) {
        final nested = value['url'] ?? value['download_url'] ?? value['href'];
        if (nested is String && nested.trim().isNotEmpty) return nested.trim();
      }
    }
    return null;
  }

  Uri _resolve(String value) {
    final uri = Uri.parse(value);
    final resolved = uri.hasScheme
        ? uri
        : Uri.parse(ApiConstants.baseUrl).resolveUri(uri);
    if ((resolved.scheme != 'http' && resolved.scheme != 'https') ||
        resolved.host.isEmpty) {
      throw const FormatException(
        'URL model atau metadata harus menggunakan HTTP atau HTTPS.',
      );
    }
    return resolved;
  }
}
