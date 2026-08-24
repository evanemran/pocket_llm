import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Thin wrapper over the `pocket_llm/device` MethodChannel implemented in
/// `MainActivity.kt`. Both probes return null when unavailable so callers can
/// degrade to skipping their precheck rather than failing.
class DeviceInfoService {
  DeviceInfoService();

  static const MethodChannel _channel = MethodChannel('pocket_llm/device');

  int? _cachedTotalMemory;

  Future<int?> freeSpaceBytes() => _invoke('freeSpaceBytes');

  Future<int?> totalMemoryBytes() async =>
      _cachedTotalMemory ??= await _invoke('totalMemoryBytes');

  Future<int?> totalMemoryGb() async {
    final bytes = await totalMemoryBytes();
    if (bytes == null) return null;
    return (bytes / (1024 * 1024 * 1024)).round();
  }

  Future<int?> _invoke(String method) async {
    if (!(defaultTargetPlatform == TargetPlatform.android)) return null;
    try {
      final value = await _channel.invokeMethod<int>(method);
      if (value == null || value < 0) return null;
      return value;
    } on MissingPluginException {
      return null;
    } catch (e) {
      debugPrint('DeviceInfoService.$method failed: $e');
      return null;
    }
  }
}
