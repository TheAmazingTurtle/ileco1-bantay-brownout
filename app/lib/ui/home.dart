import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/feed.dart';
import '../data/store.dart';
import '../l10n/strings.dart';
import '../logic/relevance.dart';
import '../logic/timeline.dart';
import '../models/outage.dart';
import '../services/notifications.dart';
import '../services/push.dart';
import 'app_state.dart';
import 'outage_views.dart';
import 'town_setup.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  StreamSubscription<String>? _taps;

  @override
  void initState() {
    super.initState();
    _taps = LocalNotifications.taps.stream.listen(_openAlert);
    final launch = Push.launchAlertId;
    if (launch != null) {
      Push.launchAlertId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openAlert(launch));
    }
  }

  @override
  void dispose() {
    _taps?.cancel();
    super.dispose();
  }

  /// Opens the notice behind a tapped alert.
  Future<void> _openAlert(String id) async {
    final alerts = await AppScope.of(context).store.inbox();
    final alert = alerts.where((a) => a.id == id).firstOrNull;
    if (alert == null || !mounted) return;
    setState(() => _tab = 1);
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OutageDetailScreen(alert.outage)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.appTitle),
        actions: [
          IconButton(
            tooltip: strings.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TownSetupScreen())),
          ),
        ],
      ),
      body: IndexedStack(index: _tab, children: const [InterruptionsTab(), AlertsTab()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.power_outlined), label: strings.tabInterruptions),
          NavigationDestination(icon: const Icon(Icons.notifications_outlined), label: strings.tabAlerts),
        ],
      ),
    );
  }
}

/// A plain notice strip at the top of a list.
class InfoBanner extends StatelessWidget {
  const InfoBanner(this.message, {super.key, this.icon = Icons.info_outline, this.warning = false, this.action});

  final String message;
  final IconData icon;
  final bool warning;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = warning ? const Color(0xFFFFF4CE) : cs.surfaceContainerHighest;
    final fg = warning ? const Color(0xFF4D3A00) : cs.onSurface;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: fg),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(message, style: TextStyle(color: fg)),
            ?action,
          ]),
        ),
      ]),
    );
  }
}

class InterruptionsTab extends StatefulWidget {
  const InterruptionsTab({super.key});

  @override
  State<InterruptionsTab> createState() => _InterruptionsTabState();
}

class _InterruptionsTabState extends State<InterruptionsTab> {
  OutageFeed? _feed;
  FeedResult? _last;
  bool? _notificationsAllowed;
  bool _started = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_start());
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final saved = await AppScope.of(context).feed.cached();
    if (mounted && saved != null && _feed == null) setState(() => _feed = saved);
    await _refresh();
  }

  Future<void> _refresh() async {
    final repo = AppScope.of(context).feed;
    final result = await repo.refresh();
    final allowed = await Push.notificationsAllowed();
    if (!mounted) return;
    setState(() {
      _last = result;
      _feed = result.feed ?? _feed;
      _notificationsAllowed = allowed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final feed = _feed;
    final timeline = buildTimeline(forTowns(feed?.outages ?? const [], state.towns), now);

    Widget header(String title) =>
        Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text(title, style: text.titleMedium));

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (!Push.available)
            InfoBanner(strings.pushNotConfigured)
          else if (_notificationsAllowed == false)
            InfoBanner(strings.notificationsDenied, icon: Icons.notifications_off_outlined, warning: true),
          if (feed != null && isStale(feed, now, limit: staleAfter))
            InfoBanner(
              strings.staleFeed,
              icon: Icons.warning_amber_rounded,
              warning: true,
              action: TextButton(onPressed: () => openLink(ilecoFacebookPage), child: Text(strings.openIlecoFacebook)),
            ),
          if (_last?.failed ?? false)
            InfoBanner(_last!.fromCache ? strings.loadFailedShowingSaved : strings.loadFailed,
                icon: Icons.cloud_off_outlined),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              feed?.updated != null ? strings.lastUpdated(feed!.updated!) : strings.notLoadedYet,
              style: text.bodySmall,
            ),
          ),
          if (timeline.ongoing.isNotEmpty) ...[
            header(strings.happeningNow),
            for (final o in timeline.ongoing) OutageCard(o, key: ValueKey('on-${o.postId}')),
          ],
          header(strings.upcoming),
          if (timeline.upcoming.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(strings.nothingUpcoming)),
          for (final o in timeline.upcoming) OutageCard(o, key: ValueKey('up-${o.postId}')),
          if (timeline.past.isNotEmpty)
            ExpansionTile(
              title: Text(strings.past(timeline.past.length), style: text.titleMedium),
              children: [for (final o in timeline.past) OutageCard(o, key: ValueKey('past-${o.postId}'))],
            ),
        ],
      ),
    );
  }
}

/// Every push received for the user's towns, including ones that did not
/// raise an alert because the user's barangay is not affected.
class AlertsTab extends StatefulWidget {
  const AlertsTab({super.key});

  @override
  State<AlertsTab> createState() => _AlertsTabState();
}

class _AlertsTabState extends State<AlertsTab> {
  List<ReceivedAlert> _alerts = const [];
  late final AppLifecycleListener _lifecycle;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    Push.inboxChanged.addListener(_load);
    // Alerts saved by the background handler while the app was not open.
    _lifecycle = AppLifecycleListener(onResume: _load);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    Push.inboxChanged.removeListener(_load);
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final alerts = await AppScope.of(context).store.inbox();
    if (mounted) setState(() => _alerts = alerts);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    if (_alerts.isEmpty) {
      return Center(
        child: Padding(padding: const EdgeInsets.all(24), child: Text(strings.alertsEmpty, textAlign: TextAlign.center)),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _alerts.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final a = _alerts[i];
          final o = a.outage;
          final follow = state.follows.where((f) => f.municipality == a.municipality).firstOrNull;
          final area = o.areaFor(a.municipality);
          final r = (follow != null && area != null) ? relevanceFor(o, area, follow, state.areas) : null;
          return ListTile(
            title: Text('${strings.kind(o.kind)}: ${a.municipality}'),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(strings.when(o)),
              if (r != null) Text(strings.why(r)),
              Text(strings.receivedOn(a.receivedAt), style: text.bodySmall),
            ]),
            isThreeLine: true,
            trailing: r == null ? null : StatusChip(r.status, o.kind),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OutageDetailScreen(o))),
          );
        },
      ),
    );
  }
}
