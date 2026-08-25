import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_llm/data/model_catalog.dart';
import 'package:pocket_llm/data/settings_store.dart';
import 'package:pocket_llm/providers/core_providers.dart';
import 'package:pocket_llm/providers/model_providers.dart';
import 'package:pocket_llm/services/model_install_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fails every install so we can assert the controller recovers from errors.
class FailingInstallService extends ModelInstallService {
  FailingInstallService(this.error);

  final Object error;

  @override
  Future<Set<String>> installedModelIds() async => <String>{};

  @override
  CatalogModel? activeModel() => null;

  @override
  Future<void> install(
    CatalogModel model, {
    required void Function(int percent) onProgress,
    String? huggingFaceToken,
  }) async {
    throw error;
  }
}

Future<ProviderContainer> _containerWith(FailingInstallService installer) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final store = await SettingsStore.open();
  final container = ProviderContainer(
    overrides: [
      settingsStoreProvider.overrideWithValue(store),
      modelInstallServiceProvider.overrideWithValue(installer),
    ],
  );

  // ModelController.refresh() is kicked off from the constructor; wait until
  // it settles on needsSetup before exercising download().
  container.read(modelControllerProvider);
  await pumpEventQueue();
  expect(
    container.read(modelControllerProvider).phase,
    ModelPhase.needsSetup,
  );
  return container;
}

void main() {
  test('download returns to needsSetup when install throws InstallException',
      () async {
    final container = await _containerWith(
      FailingInstallService(const InstallException('Not enough free space')),
    );
    addTearDown(container.dispose);

    await container
        .read(modelControllerProvider.notifier)
        .download(ModelCatalog.defaultModel);

    final state = container.read(modelControllerProvider);
    expect(state.phase, ModelPhase.needsSetup);
    expect(state.downloadingId, isNull);
    expect(state.error, 'Not enough free space');
  });

  test('download recovers from unexpected non-InstallException errors',
      () async {
    final container = await _containerWith(
      FailingInstallService(StateError('native FGS failed')),
    );
    addTearDown(container.dispose);

    await container
        .read(modelControllerProvider.notifier)
        .download(ModelCatalog.defaultModel);

    final state = container.read(modelControllerProvider);
    expect(state.phase, ModelPhase.needsSetup);
    expect(state.downloadingId, isNull);
    expect(state.error, contains('native FGS failed'));
  });
}
