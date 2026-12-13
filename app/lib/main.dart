import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data/store.dart';
import 'l10n/strings.dart';
import 'services/push.dart';
import 'ui/app_state.dart';
import 'ui/home.dart';
import 'ui/town_setup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Push.init();
  final store = Store();
  final areas = await loadAreas();
  final follows = await store.follows();
  final state = AppState(store: store, areas: areas, follows: follows);
  if (follows.isNotEmpty) {
    // Re-subscribe on every start: cheap, and repairs a failed earlier attempt.
    unawaited(Push.syncTopics(follows, areas, store));
  }
  runApp(BantayApp(state: state));
}

class BantayApp extends StatelessWidget {
  const BantayApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: strings.appTitle,
        theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F5FA8))),
        home: state.follows.isEmpty ? const TownSetupScreen(firstRun: true) : const HomeShell(),
      ),
    );
  }
}
