import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_gemma/flutter_gemma.dart';

import '../data/model_catalog.dart';
import 'device_info_service.dart';
import 'download_notification.dart';

class InstallException implements Exception {
  const InstallException(this.message, {this.isAuthError = false});
  final String message;

  /// True for gated-repo failures, where the fix is supplying a token.
  final bool isAuthError;

  @override
  String toString() => message;
}

/// Downloads and installs LiteRT-LM bundles, and reports what is on disk.
class ModelInstallService {
  ModelInstallService({DeviceInfoService? deviceInfo})
    : _deviceInfo = deviceInfo ?? DeviceInfoService();

  final DeviceInfoService _deviceInfo;
  final Map<String, CancelToken> _inFlight = <String, CancelToken>{};

  bool isDownloading(String modelId) => _inFlight.containsKey(modelId);

  /// Which catalog entries are already installed.
  Future<Set<String>> installedModelIds() async {
    try {
      final files = await FlutterGemma.listInstalledModels();
      final ids = <String>{};
      for (final f in files) {
        final match = ModelCatalog.byFileName(f);
        if (match != null) ids.add(match.id);
      }
      return ids;
    } catch (e) {
      debugPrint('ModelInstallService: listInstalledModels failed: $e');
      return <String>{};
    }
  }

  /// The catalog entry currently marked active in flutter_gemma, if any.
  CatalogModel? activeModel() {
    try {
      final spec = FlutterGemma.activeModelSpec;
      if (spec == null) return null;
      final files = spec.files;
      if (files.isEmpty) return null;
      return ModelCatalog.byFileName(files.first.filename);
    } catch (e) {
      debugPrint('ModelInstallService: activeModelSpec failed: $e');
      return null;
    }
  }

  Future<bool> isInstalled(CatalogModel model) =>
      FlutterGemma.isModelInstalled(model.fileName);

  /// Free bytes on the volume holding app storage, or null if it can't be read.
  Future<int?> freeSpaceBytes() => _deviceInfo.freeSpaceBytes();

  /// Downloads [model] and makes it the active model.
  ///
  /// [onProgress] receives 0-100. Throws [InstallException] with a message fit
  /// for display.
  Future<void> install(
    CatalogModel model, {
    required void Function(int percent) onProgress,
    String? huggingFaceToken,
  }) async {
    if (_inFlight.containsKey(model.id)) {
      throw const InstallException('This model is already downloading.');
    }

    // Ask for a little more than the file itself; the download lands in a temp
    // location before being moved into place.
    final free = await freeSpaceBytes();
    final needed = (model.sizeBytes * 1.15).round();
    if (free != null && free < needed) {
      final shortfall = ((needed - free) / (1000 * 1000)).ceil();
      throw InstallException(
        'Not enough free space for ${model.name}. '
        'Free up about $shortfall MB and try again.',
      );
    }

    if (model.isGated && (huggingFaceToken == null || huggingFaceToken.isEmpty)) {
      throw InstallException(
        '${model.name} is a gated model. Add a Hugging Face token in Settings '
        'and accept the licence on the model page first.',
        isAuthError: true,
      );
    }

    final cancelToken = CancelToken();
    _inFlight[model.id] = cancelToken;

    try {
      await DownloadNotification.requestPermission();
      await DownloadNotification.start(model.name);

      await FlutterGemma.installModel(
        modelType: model.modelType,
        fileType: ModelFileType.litertlm,
      )
          .fromNetwork(
            model.url,
            token: huggingFaceToken?.isEmpty ?? true
                ? null
                : huggingFaceToken,
            foreground: true,
          )
          .withProgress((percent) {
            DownloadNotification.update(model.name, percent);
            onProgress(percent);
          })
          .withCancelToken(cancelToken)
          .install();
      await DownloadNotification.complete(model.name);
    } on DownloadException catch (e) {
      if (cancelToken.isCancelled) {
        await DownloadNotification.dismiss();
      } else {
        await DownloadNotification.fail(model.name);
      }
      throw InstallException(
        _describeDownloadError(e, model),
        isAuthError: switch (e.error) {
          UnauthorizedError() || ForbiddenError() => true,
          _ => false,
        },
      );
    } catch (e) {
      if (cancelToken.isCancelled) {
        await DownloadNotification.dismiss();
        throw const InstallException('Download cancelled.');
      }
      await DownloadNotification.fail(model.name);
      if (e is InstallException) rethrow;
      throw InstallException('Download failed: $e');
    } finally {
      _inFlight.remove(model.id);
    }
  }

  String _describeDownloadError(DownloadException e, CatalogModel model) {
    return switch (e.error) {
      UnauthorizedError() =>
        'Hugging Face rejected the token. Check it in Settings.',
      ForbiddenError() =>
        'Your Hugging Face account does not have access to ${model.name}. '
            'Accept the licence on the model page, then retry.',
      NotFoundError() =>
        '${model.name} was not found at its download URL. It may have been '
            'moved or renamed.',
      RateLimitedError() =>
        'Hugging Face is rate limiting downloads. Wait a minute and retry.',
      CanceledError() => 'Download cancelled.',
      NetworkError(:final message) =>
        'Network problem while downloading: $message',
      _ => e.error.toUserMessage(),
    };
  }

  void cancel(String modelId) {
    _inFlight.remove(modelId)?.cancel();
    DownloadNotification.dismiss();
  }

  Future<void> uninstall(CatalogModel model) async {
    await FlutterGemma.uninstallModel(model.fileName);
  }

  /// Marks an already-downloaded model active without re-downloading it.
  ///
  /// The network source is reused deliberately: `install()` skips the download
  /// when the file is present, and keeping the original `NetworkSource`
  /// identity means a later uninstall still deletes the file. Re-registering it
  /// as a `FileSource` would make the plugin treat the model as an external
  /// file it must not remove, leaking hundreds of megabytes.
  Future<void> activate(CatalogModel model) async {
    await FlutterGemma.installModel(
      modelType: model.modelType,
      fileType: ModelFileType.litertlm,
    ).fromNetwork(model.url).install();
  }

  /// Removes partial files left behind by interrupted downloads.
  Future<void> cleanup() async {
    try {
      await FlutterGemma.performCleanup();
    } catch (e) {
      debugPrint('ModelInstallService: cleanup failed: $e');
    }
  }
}
