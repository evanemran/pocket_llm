import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/model_providers.dart';
import '../../providers/shell_providers.dart';
import '../chat/chat_screen.dart';
import '../models/models_screen.dart';
import '../setup/setup_screen.dart';
import '../settings/settings_screen.dart';
import '../widgets/app_drawer.dart';

/// Hosts the drawer and the three tabs. An [IndexedStack] keeps each tab's
/// scroll position and lets a reply keep streaming while the user browses
/// Models or Settings.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modelState = ref.watch(modelControllerProvider);
    final tab = ref.watch(shellTabProvider);

    if (modelState.phase == ModelPhase.checking) {
      return const Scaffold(
        body: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    // Until something is installed there is nothing to chat with, so the setup
    // flow owns the whole screen — including while the first model downloads.
    // Gating only on needsSetup used to drop SetupScreen the moment download
    // began (phase flips to downloading), which hid progress and made the
    // transfer look stuck.
    if (modelState.installedIds.isEmpty &&
        modelState.phase != ModelPhase.checking) {
      return const SetupScreen();
    }

    return Scaffold(
      drawer: const AppDrawer(),
      body: IndexedStack(
        index: tab,
        children: const [ChatScreen(), ModelsScreen(), SettingsScreen()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) =>
            ref.read(shellTabProvider.notifier).state = i,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.view_in_ar_outlined),
            selectedIcon: Icon(Icons.view_in_ar),
            label: 'Models',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
