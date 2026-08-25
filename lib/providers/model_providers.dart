import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/model_catalog.dart';
import '../services/llm_service.dart';
import '../services/model_install_service.dart';
import 'core_providers.dart';

enum ModelPhase {
  /// Reading what is installed on disk. Distinct from [needsSetup] so a cold
  /// start doesn't flash the setup screen before the check finishes.
  checking,

  /// Nothing installed yet — the setup screen takes over.
  needsSetup,
  downloading,
  loading,
  ready,
  error,
}

@immutable
class ModelState {
  const ModelState({
    this.phase = ModelPhase.checking,
    this.installedIds = const <String>{},
    this.downloadingId,
    this.progress = 0,
    this.activeId,
    this.error,
    this.stats,
    this.backendLabel,
  });

  final ModelPhase phase;
  final Set<String> installedIds;
  final String? downloadingId;
  final int progress;
  final String? activeId;
  final String? error;
  final GenerationStats? stats;
  final String? backendLabel;

  bool get isReady => phase == ModelPhase.ready;
  bool get isBusy =>
      phase == ModelPhase.downloading || phase == ModelPhase.loading;

  CatalogModel? get activeModel =>
      activeId == null ? null : ModelCatalog.tryById(activeId!);

  ModelState copyWith({
    ModelPhase? phase,
    Set<String>? installedIds,
    String? downloadingId,
    bool clearDownloading = false,
    int? progress,
    String? activeId,
    String? error,
    bool clearError = false,
    GenerationStats? stats,
    String? backendLabel,
  }) => ModelState(
    phase: phase ?? this.phase,
    installedIds: installedIds ?? this.installedIds,
    downloadingId: clearDownloading
        ? null
        : (downloadingId ?? this.downloadingId),
    progress: progress ?? this.progress,
    activeId: activeId ?? this.activeId,
    error: clearError ? null : (error ?? this.error),
    stats: stats ?? this.stats,
    backendLabel: backendLabel ?? this.backendLabel,
  );
}

/// Drives download, activation, and loading of models, and holds the phase the
/// UI gates on.
class ModelController extends StateNotifier<ModelState> {
  ModelController(this._ref) : super(const ModelState()) {
    refresh();
  }

  final Ref _ref;

  ModelInstallService get _installer => _ref.read(modelInstallServiceProvider);
  LlmService get _llm => _ref.read(llmServiceProvider);

  /// Re-reads what's on disk and loads the active model if one is installed.
  Future<void> refresh() async {
    // Listing installed models requires the plugin. main() already does this;
    // calling it here covers hot-restart and tests, and is a no-op if done.
    try {
      final token = _ref.read(settingsProvider).huggingFaceToken;
      await LlmService.initializeEngine(
        huggingFaceToken: token.isEmpty ? null : token,
      );
    } catch (e) {
      debugPrint('ModelController: engine init failed: $e');
    }

    final installed = await _installer.installedModelIds();
    if (!mounted) return;
    final settings = _ref.read(settingsProvider);

    // Prefer the user's chosen model, but only if it's actually present.
    String? active;
    if (installed.contains(settings.activeModelId)) {
      active = settings.activeModelId;
    } else {
      active = _installer.activeModel()?.id;
      if (active != null && !installed.contains(active)) active = null;
      active ??= installed.isEmpty ? null : installed.first;
    }

    if (active == null) {
      state = ModelState(installedIds: installed, phase: ModelPhase.needsSetup);
      return;
    }

    state = state.copyWith(
      installedIds: installed,
      activeId: active,
      clearError: true,
    );
    await loadActive();
  }

  /// Downloads [model], then activates and loads it.
  Future<void> download(CatalogModel model) async {
    if (state.downloadingId != null) return;

    state = state.copyWith(
      phase: ModelPhase.downloading,
      downloadingId: model.id,
      progress: 0,
      clearError: true,
    );

    try {
      final token = _ref.read(settingsProvider).huggingFaceToken;
      await _installer.install(
        model,
        huggingFaceToken: token.isEmpty ? null : token,
        onProgress: (percent) {
          if (!mounted) return;
          state = state.copyWith(progress: percent);
        },
      );

      state = state.copyWith(
        installedIds: {...state.installedIds, model.id},
        clearDownloading: true,
        progress: 100,
      );
      await _ref
          .read(settingsProvider.notifier)
          .edit((s) => s.copyWith(activeModelId: model.id));
      state = state.copyWith(activeId: model.id);
      await loadActive();
    } catch (e) {
      // Catch everything — a non-InstallException used to leave phase at
      // downloading forever, which blocked retries (downloadingId != null).
      if (!mounted) return;
      state = state.copyWith(
        phase: state.installedIds.isEmpty
            ? ModelPhase.needsSetup
            : ModelPhase.ready,
        clearDownloading: true,
        progress: 0,
        error: e is InstallException
            ? e.message
            : 'Download failed: $e',
      );
    }
  }

  void cancelDownload() {
    final id = state.downloadingId;
    if (id == null) return;
    _installer.cancel(id);
    state = state.copyWith(
      phase: state.installedIds.isEmpty
          ? ModelPhase.needsSetup
          : ModelPhase.ready,
      clearDownloading: true,
      progress: 0,
    );
  }

  /// Loads whichever model is marked active into the engine.
  Future<void> loadActive() async {
    final model = state.activeModel;
    if (model == null) {
      state = state.copyWith(phase: ModelPhase.needsSetup);
      return;
    }

    state = state.copyWith(phase: ModelPhase.loading, clearError: true);
    try {
      await LlmService.initializeEngine(
        huggingFaceToken: _ref.read(settingsProvider).huggingFaceToken,
      );
      await _llm.load(
        model: model,
        config: _ref.read(settingsProvider).toRuntimeConfig(),
      );
      if (!mounted) return;
      state = state.copyWith(
        phase: ModelPhase.ready,
        backendLabel: _llm.activeBackend?.name.toUpperCase(),
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        phase: ModelPhase.error,
        error: e is LlmException ? e.message : 'Could not load the model: $e',
      );
    }
  }

  /// Switches to an already-downloaded model.
  Future<void> activate(CatalogModel model) async {
    if (!state.installedIds.contains(model.id)) {
      await download(model);
      return;
    }
    state = state.copyWith(phase: ModelPhase.loading, clearError: true);
    try {
      await _installer.activate(model);
      await _ref
          .read(settingsProvider.notifier)
          .edit((s) => s.copyWith(activeModelId: model.id));
      state = state.copyWith(activeId: model.id);
      await loadActive();
    } catch (e) {
      state = state.copyWith(
        phase: ModelPhase.error,
        error: 'Could not switch to ${model.name}: $e',
      );
    }
  }

  Future<void> uninstall(CatalogModel model) async {
    final wasActive = state.activeId == model.id;
    if (wasActive) await _llm.release();

    try {
      await _installer.uninstall(model);
    } catch (e) {
      state = state.copyWith(error: 'Could not delete ${model.name}: $e');
      return;
    }

    final remaining = {...state.installedIds}..remove(model.id);
    state = state.copyWith(
      installedIds: remaining,
      activeId: wasActive ? null : state.activeId,
    );

    if (wasActive) {
      if (remaining.isEmpty) {
        state = ModelState(
          installedIds: remaining,
          phase: ModelPhase.needsSetup,
        );
      } else {
        await activate(ModelCatalog.byId(remaining.first));
      }
    }
  }

  /// Applies a settings change, reloading the engine only when needed.
  Future<void> applySettings() async {
    if (!state.isReady) return;
    try {
      await _llm.applyConfig(_ref.read(settingsProvider).toRuntimeConfig());
      state = state.copyWith(
        backendLabel: _llm.activeBackend?.name.toUpperCase(),
      );
    } catch (e) {
      state = state.copyWith(
        phase: ModelPhase.error,
        error: e is LlmException ? e.message : 'Could not apply settings: $e',
      );
    }
  }

  /// Frees native memory when the app goes away or the OS is under pressure.
  Future<void> releaseForBackground() async {
    if (!state.isReady) return;
    await _llm.release();
    state = state.copyWith(phase: ModelPhase.loading);
  }

  void recordStats(GenerationStats stats) {
    if (!mounted) return;
    state = state.copyWith(stats: stats);
  }

  void clearError() => state = state.copyWith(clearError: true);
}

final modelControllerProvider =
    StateNotifierProvider<ModelController, ModelState>(
      (ref) => ModelController(ref),
    );
