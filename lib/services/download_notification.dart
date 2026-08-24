import 'dart:async';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// System notification for a model download, with a live percentage.
///
/// Two layers, on purpose:
///
/// * The foreground service that `flutter_gemma` starts (group
///   `smart_downloads`) is rewritten so its shade entry shows `{progress}`
///   instead of just the filename.
/// * A second, app-owned notification is updated from the same Dart progress
///   callback the UI uses, so the percentage always matches what's on screen
///   even if the plugin overwrites its own template.
class DownloadNotification {
  DownloadNotification._();

  static const MethodChannel _channel = MethodChannel('pocket_llm/device');

  /// Must match `SmartDownloader.downloadGroup` in flutter_gemma.
  static const String _group = 'smart_downloads';

  static String? _configuredFor;
  static int _lastPercent = -1;

  /// Asks for notification permission on Android 13+. Safe to call often.
  static Future<void> requestPermission() async {
    try {
      await FileDownloader().permissions.request(PermissionType.notifications);
    } catch (e) {
      debugPrint('DownloadNotification: permission request failed: $e');
    }
    await _invoke('requestNotifications');
  }

  /// Call once the download is about to start.
  static Future<void> start(String modelName) async {
    _configuredFor = null;
    _lastPercent = -1;
    _configureDownloader(modelName);
    await _invoke('showDownloadProgress', <String, Object>{
      'name': modelName,
      'percent': 0,
    });
  }

  /// Updates the shade to [percent] (0–100). No-ops if the value is unchanged.
  static void update(String modelName, int percent) {
    final clamped = percent.clamp(0, 100);
    if (clamped == _lastPercent) return;
    _lastPercent = clamped;

    // flutter_gemma re-installs its own template when the transfer starts;
    // the first tick is after that, so this sticks for the rest of the run.
    _configureDownloader(modelName);

    unawaited(
      _invoke('showDownloadProgress', <String, Object>{
        'name': modelName,
        'percent': clamped,
      }),
    );
  }

  static Future<void> complete(String modelName) async {
    _configuredFor = null;
    await _invoke('finishDownload', <String, Object>{
      'name': modelName,
      'success': true,
    });
  }

  static Future<void> fail(String modelName) async {
    _configuredFor = null;
    await _invoke('finishDownload', <String, Object>{
      'name': modelName,
      'success': false,
    });
  }

  static Future<void> dismiss() async {
    _configuredFor = null;
    _lastPercent = -1;
    await _invoke('cancelDownloadNotification');
  }

  static void _configureDownloader(String modelName) {
    if (_configuredFor == modelName) return;
    try {
      FileDownloader().configureNotificationForGroup(
        _group,
        running: TaskNotification('Downloading $modelName', '{progress}'),
        complete: TaskNotification(
          '$modelName downloaded',
          'The model is ready to use',
        ),
        error: TaskNotification(
          'Download failed',
          'Could not download $modelName',
        ),
        canceled: const TaskNotification(
          'Download cancelled',
          'You can try again from the Models tab',
        ),
        progressBar: true,
      );
      _configuredFor = modelName;
    } catch (e) {
      debugPrint('DownloadNotification: configure failed: $e');
    }
  }

  static Future<void> _invoke(String method, [Object? args]) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Tests and desktop builds have no Android host.
    } catch (e) {
      debugPrint('DownloadNotification.$method failed: $e');
    }
  }
}
