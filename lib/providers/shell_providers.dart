import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Index of the selected bottom-navigation tab (0 chat, 1 models, 2 settings).
///
/// Lives outside the shell widget so the drawer and other screens can navigate
/// between tabs without importing the shell.
final shellTabProvider = StateProvider<int>((ref) => 0);
