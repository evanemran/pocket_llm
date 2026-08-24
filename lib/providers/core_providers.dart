import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_settings.dart';
import '../data/chat_repository.dart';
import '../data/db/app_database.dart';
import '../data/settings_store.dart';
import '../services/device_info_service.dart';
import '../services/llm_service.dart';
import '../services/model_install_service.dart';
import '../services/voice/native_speech_service.dart';
import '../services/voice/speech_service.dart';

/// Overridden in `main()` once shared_preferences has loaded.
final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => throw UnimplementedError('settingsStoreProvider must be overridden'),
);

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(ref.watch(appDatabaseProvider)),
);

final deviceInfoProvider = Provider<DeviceInfoService>(
  (ref) => DeviceInfoService(),
);

final llmServiceProvider = Provider<LlmService>((ref) {
  final service = LlmService();
  ref.onDispose(service.release);
  return service;
});

/// The chat layer talks to the engine through this narrow seam, so tests can
/// substitute a fake without a native runtime.
final chatEngineProvider = Provider<ChatEngine>(
  (ref) => ref.watch(llmServiceProvider),
);

final modelInstallServiceProvider = Provider<ModelInstallService>(
  (ref) => ModelInstallService(deviceInfo: ref.watch(deviceInfoProvider)),
);

final speechRecognizerProvider = Provider<SpeechRecognizer>((ref) {
  final recognizer = NativeSpeechRecognizer();
  ref.onDispose(recognizer.dispose);
  return recognizer;
});

final speechSynthesizerProvider = Provider<SpeechSynthesizer>((ref) {
  final synth = NativeSpeechSynthesizer();
  ref.onDispose(synth.dispose);
  return synth;
});

/// Persisted app settings. Every write goes straight to disk so a crash never
/// loses a preference.
class SettingsNotifier extends StateNotifier<AppSettings> {
  SettingsNotifier(this._store) : super(_store.load());

  final SettingsStore _store;

  Future<void> update(AppSettings next) async {
    state = next;
    await _store.save(next);
  }

  Future<void> edit(AppSettings Function(AppSettings) mutate) =>
      update(mutate(state));
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>(
  (ref) => SettingsNotifier(ref.watch(settingsStoreProvider)),
);
