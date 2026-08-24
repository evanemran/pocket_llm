import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'data/app_settings.dart';
import 'data/settings_store.dart';
import 'providers/core_providers.dart';
import 'providers/model_providers.dart';
import 'services/llm_service.dart';
import 'ui/shell/app_shell.dart';
import 'ui/theme/app_colors.dart';
import 'ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await SettingsStore.open();
  final token = store.load().huggingFaceToken;

  // flutter_gemma throws if any API is used before this. ModelController
  // lists installed models as soon as the first widget watches it, so
  // the engine must be registered before runApp().
  await LlmService.initializeEngine(
    huggingFaceToken: token.isEmpty ? null : token,
  );

  runApp(
    ProviderScope(
      overrides: [settingsStoreProvider.overrideWithValue(store)],
      child: const PocketLlmApp(),
    ),
  );
}

class PocketLlmApp extends ConsumerWidget {
  const PocketLlmApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final accent =
        AppColors.accentChoices[settings.accentName] ?? AppColors.accent;
    final scale = settings.fontSize.scale;

    return MaterialApp(
      title: 'Pocket LLM',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode.flutterMode,
      theme: AppTheme.light(accent: accent, textScale: scale),
      darkTheme: AppTheme.dark(accent: accent, textScale: scale),
      home: const _LifecycleGate(child: AppShell()),
    );
  }
}

/// Releases the model when the app is detached or the OS reports memory
/// pressure, and holds the screen awake while generating if the user asked for
/// it. A ~600 MB model is the first thing Android reclaims, so letting go
/// cleanly avoids a hard kill.
class _LifecycleGate extends ConsumerStatefulWidget {
  const _LifecycleGate({required this.child});

  final Widget child;

  @override
  ConsumerState<_LifecycleGate> createState() => _LifecycleGateState();
}

class _LifecycleGateState extends ConsumerState<_LifecycleGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );
    // Apply the persisted value once; the listener in build() handles changes.
    WakelockPlus.toggle(
      enable: ref.read(settingsProvider).keepScreenOn,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.detached) {
      ref.read(modelControllerProvider.notifier).releaseForBackground();
      WakelockPlus.disable();
    }
  }

  @override
  void didHaveMemoryPressure() {
    ref.read(modelControllerProvider.notifier).releaseForBackground();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      settingsProvider.select((s) => s.keepScreenOn),
      (_, keepAwake) => WakelockPlus.toggle(enable: keepAwake),
    );
    return widget.child;
  }
}
