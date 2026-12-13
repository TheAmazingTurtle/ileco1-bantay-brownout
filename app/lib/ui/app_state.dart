import 'package:material_ui/material_ui.dart';

import '../data/feed.dart';
import '../data/store.dart';
import '../models/areas.dart';
import '../services/push.dart';

/// The user's towns and the shared services, for all screens.
class AppState extends ChangeNotifier {
  AppState({required this.store, required this.areas, required this._follows, FeedRepository? feed})
      : feed = feed ?? FeedRepository(store);

  final Store store;
  final AreaDirectory areas;
  final FeedRepository feed;
  List<Follow> _follows;

  List<Follow> get follows => _follows;
  Set<String> get towns => {for (final f in _follows) f.municipality};

  Future<void> setFollows(List<Follow> follows) async {
    _follows = follows;
    await store.setFollows(follows);
    notifyListeners();
    await Push.syncTopics(follows, areas, store);
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
