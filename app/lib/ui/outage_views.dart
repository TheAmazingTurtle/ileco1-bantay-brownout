import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../logic/relevance.dart';
import '../models/outage.dart';
import 'app_state.dart';

Future<void> openLink(String url) async {
  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

({Color bg, Color fg, IconData icon}) _look(Status s) => switch (s) {
      Status.affected => (bg: const Color(0xFFB3261E), fg: Colors.white, icon: Icons.power_off),
      Status.maybeAffected => (bg: const Color(0xFFF2B705), fg: Colors.black, icon: Icons.help_outline),
      Status.notAffected => (bg: const Color(0xFF2E7D32), fg: Colors.white, icon: Icons.check),
    };

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, this.kind, {super.key});

  final Status status;
  final OutageKind kind;

  @override
  Widget build(BuildContext context) {
    final l = _look(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: l.bg, borderRadius: BorderRadius.circular(16)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(l.icon, size: 16, color: l.fg),
        const SizedBox(width: 4),
        Text(strings.status(status, kind),
            style: TextStyle(color: l.fg, fontWeight: FontWeight.w600, fontSize: 13)),
      ]),
    );
  }
}

/// One line per followed town in the notice: "Guimbal · Nanga is not one of ...".
class _MyTowns extends StatelessWidget {
  const _MyTowns(this.relevances, this.kind);

  final List<Relevance> relevances;
  final OutageKind kind;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final r in relevances)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 3, right: 8),
              child: Icon(Icons.circle, size: 10, color: _look(r.status).bg),
            ),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${r.municipality}: ', style: const TextStyle(fontWeight: FontWeight.w600)),
                TextSpan(text: '${strings.status(r.status, kind)}. ${strings.why(r)}'),
              ]), style: text.bodyMedium),
            ),
          ]),
        ),
    ]);
  }
}

class OutageCard extends StatelessWidget {
  const OutageCard(this.outage, {super.key});

  final Outage outage;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final rs = relevancesFor(outage, state.follows, state.areas);
    final status = overall(rs);
    final text = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => OutageDetailScreen(outage)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(strings.kind(outage.kind), style: text.titleMedium)),
              if (status != null) StatusChip(status, outage.kind),
            ]),
            const SizedBox(height: 4),
            Text(strings.when(outage), style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
            _MyTowns(rs, outage.kind),
            if (outage.reason case final reason?) ...[
              const SizedBox(height: 8),
              Text('${strings.reason}: $reason', style: text.bodyMedium, maxLines: 3, overflow: TextOverflow.ellipsis),
            ],
            Row(children: [
              if (outage.url case final url?)
                TextButton.icon(
                  onPressed: () => openLink(url),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: Text(strings.viewOnFacebook),
                ),
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => OutageDetailScreen(outage)),
                ),
                child: Text(strings.details),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// The whole notice: time, reason, my status and every listed area.
class OutageDetailScreen extends StatelessWidget {
  const OutageDetailScreen(this.outage, {super.key});

  final Outage outage;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final rs = relevancesFor(outage, state.follows, state.areas);
    final status = overall(rs);
    final text = Theme.of(context).textTheme;
    final mine = state.towns;
    final unmatched = {for (final r in rs) ...r.unmatched}.toList();
    final areas = [
      ...outage.areas.where((a) => mine.contains(a.municipality)),
      ...outage.areas.where((a) => !mine.contains(a.municipality)),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(strings.kind(outage.kind))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (status != null) Align(alignment: Alignment.centerLeft, child: StatusChip(status, outage.kind)),
        const SizedBox(height: 8),
        Text(strings.when(outage), style: text.titleLarge),
        if (outage.postedAt case final t?) Text(strings.postedOn(t), style: text.bodySmall),
        _MyTowns(rs, outage.kind),
        if (unmatched.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(strings.unmatched(unmatched), style: text.bodySmall),
        ],
        if (outage.reason case final reason?) ...[
          const SizedBox(height: 16),
          Text(strings.reason, style: text.titleMedium),
          Text(reason, style: text.bodyLarge),
        ],
        const SizedBox(height: 16),
        Text(strings.affectedAreas, style: text.titleMedium),
        for (final a in areas) ...[
          const SizedBox(height: 8),
          Text('${a.municipality} — ${strings.scope(a.scope)}',
              style: text.bodyLarge?.copyWith(fontWeight: mine.contains(a.municipality) ? FontWeight.w700 : null)),
          for (final b in a.barangays)
            Padding(
              padding: const EdgeInsets.only(left: 16, top: 2),
              child: Text('• ${b.name}${b.portion ? ' ${strings.partOf}' : ''}', style: text.bodyMedium),
            ),
        ],
        const SizedBox(height: 16),
        if (outage.url case final url?)
          FilledButton.icon(
            onPressed: () => openLink(url),
            icon: const Icon(Icons.open_in_new),
            label: Text(strings.viewOnFacebook),
          ),
      ]),
    );
  }
}
