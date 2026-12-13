import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../models/areas.dart';
import '../services/push.dart';
import 'app_state.dart';
import 'home.dart';

/// Step 1: pick towns. Step 2: optionally a barangay in each.
/// Used for first-run onboarding and later from Settings.
class TownSetupScreen extends StatefulWidget {
  const TownSetupScreen({super.key, this.firstRun = false});

  final bool firstRun;

  @override
  State<TownSetupScreen> createState() => _TownSetupScreenState();
}

class _TownSetupScreenState extends State<TownSetupScreen> {
  /// Town name -> chosen barangay PSGC code (null: not set).
  Map<String, String?>? _initial;
  Map<String, String?> get _chosen => _initial!;
  int _step = 0;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _initial ??= {for (final f in AppScope.of(context).follows) f.municipality: f.barangayPsgc};
  }

  Future<void> _save() async {
    final state = AppScope.of(context);
    setState(() => _saving = true);
    final follows = [
      for (final m in state.areas.municipalities)
        if (_chosen.containsKey(m.name)) Follow(m.name, _chosen[m.name]),
    ];
    await state.setFollows(follows);
    if (widget.firstRun) await Push.requestPermission();
    if (!mounted) return;
    if (widget.firstRun) {
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const HomeShell()));
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _pickBarangay(Municipality town) async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => BarangayPicker(town: town, selected: _chosen[town.name])),
    );
    if (result == null) return; // backed out
    setState(() => _chosen[town.name] = result.isEmpty ? null : result);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final towns = state.areas.municipalities;

    final Widget body;
    final List<Widget> buttons;
    if (_step == 0) {
      body = ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(strings.pickTownsTitle, style: text.titleLarge),
              const SizedBox(height: 8),
              Text(strings.pickTownsBody, style: text.bodyMedium),
            ]),
          ),
          for (final m in towns)
            CheckboxListTile(
              title: Text(m.name),
              value: _chosen.containsKey(m.name),
              onChanged: (on) => setState(() {
                if (on ?? false) {
                  _chosen[m.name] = null;
                } else {
                  _chosen.remove(m.name);
                }
              }),
            ),
        ],
      );
      buttons = [
        if (!widget.firstRun)
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(
          onPressed: _chosen.isEmpty ? null : () => setState(() => _step = 1),
          child: Text(strings.next),
        ),
      ];
    } else {
      body = ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(strings.pickBarangaysTitle, style: text.titleLarge),
              const SizedBox(height: 8),
              Text(strings.pickBarangaysBody, style: text.bodyMedium),
            ]),
          ),
          for (final m in towns)
            if (_chosen.containsKey(m.name))
              ListTile(
                title: Text(m.name),
                subtitle: Text(m.barangay(_chosen[m.name])?.name ?? strings.barangayNotSet),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickBarangay(m),
              ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(strings.barangaySource, style: text.bodySmall),
          ),
        ],
      );
      buttons = [
        TextButton(onPressed: _saving ? null : () => setState(() => _step = 0), child: Text(strings.back)),
        FilledButton(onPressed: _saving ? null : _save, child: Text(strings.save)),
      ];
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.firstRun ? strings.appTitle : strings.myTowns)),
      body: body,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [for (final b in buttons) Padding(padding: const EdgeInsets.only(left: 8), child: b)],
          ),
        ),
      ),
    );
  }
}

/// Searchable list of a town's barangays. Pops the chosen PSGC code, "" for
/// "no barangay", or null when the user backs out.
class BarangayPicker extends StatefulWidget {
  const BarangayPicker({super.key, required this.town, this.selected});

  final Municipality town;
  final String? selected;

  @override
  State<BarangayPicker> createState() => _BarangayPickerState();
}

class _BarangayPickerState extends State<BarangayPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final matches = [
      for (final b in widget.town.barangays)
        if (q.isEmpty || b.name.toLowerCase().contains(q) || b.aliases.any((a) => a.toLowerCase().contains(q))) b,
    ];
    return Scaffold(
      appBar: AppBar(title: Text('${widget.town.name}: ${strings.barangay}')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            autofocus: false,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: strings.searchBarangay,
              border: const OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: ListView(children: [
            if (q.isEmpty)
              ListTile(
                leading: Icon(widget.selected == null ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                title: Text(strings.clearBarangay),
                onTap: () => Navigator.of(context).pop(''),
              ),
            for (final b in matches)
              ListTile(
                leading: Icon(b.psgc == widget.selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                title: Text(b.name),
                subtitle: b.aliases.isEmpty ? null : Text(b.aliases.join(', ')),
                onTap: () => Navigator.of(context).pop(b.psgc),
              ),
            if (matches.isEmpty)
              Padding(padding: const EdgeInsets.all(16), child: Text(strings.noBarangayMatches)),
          ]),
        ),
      ]),
    );
  }
}
