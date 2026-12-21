import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../core/backend.dart';
import '../../l10n/app_localizations.dart';
import '../settings/settings_scope.dart';
import '../settings/settings_store.dart';
import '../theme/tokens.dart';

class AdultScreen extends StatelessWidget {
  const AdultScreen({super.key});

  /// The Max `key` menu: C D E F G A B.
  static const keyNames = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = SettingsScope.of(context);
    final t = context.tokens;
    final scaleNames = {
      ScaleId.bac: l.scaleBac,
      ScaleId.nam: l.scaleNam,
      ScaleId.tayNguyen: l.scaleTayNguyen,
      ScaleId.unlocked: l.scaleUnlocked,
    };

    Widget slider(
      String label,
      int value,
      int min,
      int max,
      Key k,
      ValueChanged<int> on,
    ) {
      return ListTile(
        title: Text('$label: $value'),
        subtitle: Slider(
          key: k,
          value: value.toDouble().clamp(min.toDouble(), max.toDouble()),
          min: min.toDouble(),
          max: max.toDouble(),
          onChanged: (v) => on(v.round()),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListView(
        padding: EdgeInsets.all(t.spaceMd),
        children: [
          ListTile(
            title: Text(l.language),
            trailing: SegmentedButton<String>(
              key: const Key('language-switch'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 'vi', label: Text(l.languageVi)),
                ButtonSegment(value: 'en', label: Text(l.languageEn)),
              ],
              selected: {s.language},
              onSelectionChanged: (v) => s.setLanguage(v.first),
            ),
          ),
          slider(
            l.tempo,
            s.tempo,
            SettingsStore.tempoMin,
            SettingsStore.tempoMax,
            const Key('adult-tempo'),
            s.setTempo,
          ),
          ListTile(
            title: Text(l.key),
            trailing: DropdownButton<int>(
              key: const Key('adult-key'),
              value: s.key,
              items: [
                for (var i = 0; i < keyNames.length; i++)
                  DropdownMenuItem(value: i, child: Text(keyNames[i])),
              ],
              onChanged: (v) => s.setKey(v ?? 0),
            ),
          ),
          ListTile(
            title: Text(l.scale),
            trailing: DropdownButton<ScaleId>(
              key: const Key('adult-scale'),
              value: s.scale,
              items: [
                for (final id in ScaleId.values)
                  DropdownMenuItem(value: id, child: Text(scaleNames[id]!)),
              ],
              onChanged: (v) => s.setScale(v ?? ScaleId.bac),
            ),
          ),
          slider(
            l.reverb,
            s.reverb,
            0,
            SettingsStore.levelMax,
            const Key('adult-reverb'),
            s.setReverb,
          ),
          slider(
            l.master,
            s.master,
            0,
            SettingsStore.levelMax,
            const Key('adult-master'),
            s.setMaster,
          ),
          for (final id in InstrumentId.values)
            slider(
              '${l.volume} ${instrumentNames[id]}',
              s.volume(id),
              0,
              SettingsStore.levelMax,
              Key('adult-volume-${id.name}'),
              (v) => s.setVolume(id, v),
            ),
          // The browser cannot talk to Max (no UDP), so no link there.
          if (!kIsWeb) ...[
            const Divider(),
            Text(
              l.maxConnection,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            SizedBox(height: t.spaceSm),
            _HostField(
              initial: s.maxHost,
              onSaved: s.setMaxHost,
              label: l.maxHost,
              saveLabel: l.save,
            ),
          ],
        ],
      ),
    );
  }
}

class _HostField extends StatefulWidget {
  const _HostField({
    required this.initial,
    required this.onSaved,
    required this.label,
    required this.saveLabel,
  });
  final String initial;
  final String label;
  final String saveLabel;
  final ValueChanged<String> onSaved;

  @override
  State<_HostField> createState() => _HostFieldState();
}

class _HostFieldState extends State<_HostField> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: const Key('adult-host'),
    controller: _c,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(
      labelText: widget.label,
      border: const OutlineInputBorder(),
      suffixIcon: IconButton(
        key: const Key('adult-host-save'),
        tooltip: widget.saveLabel,
        icon: const Icon(Icons.check),
        onPressed: () => widget.onSaved(_c.text),
      ),
    ),
    // Saved on submit, not per keystroke: each saved value restarts the Max
    // link, and a half-typed address is not one.
    onSubmitted: widget.onSaved,
  );
}
