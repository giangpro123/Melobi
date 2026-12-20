import 'package:flutter/material.dart';
import 'package:sfizz_engine/sfizz_engine.dart';

import 'instruments.dart';

void main() => runApp(const MaterialApp(home: ProofPage()));

/// Plain test page, not the Melobi design. Silent until a button is pressed.
class ProofPage extends StatefulWidget {
  const ProofPage({super.key});

  @override
  State<ProofPage> createState() => _ProofPageState();
}

class _ProofPageState extends State<ProofPage> {
  SfizzEngine? _engine;
  String _status = 'Sound is off.';

  Future<void> _turnOn() async {
    setState(() => _status = 'Loading…');
    try {
      final path = await unpackInstruments();
      final engine = SfizzEngine.open();
      for (final (slot, (id, _, _)) in instruments.indexed) {
        await engine.load(slot, '$path/$id.sfz');
      }
      engine.start();
      if (!mounted) return engine.close();
      setState(() {
        _engine = engine;
        _status = 'Ready. Press and hold an instrument.';
      });
    } on Object catch (e) {
      if (mounted) setState(() => _status = '$e');
    }
  }

  @override
  void dispose() {
    _engine?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final engine = _engine;
    return Scaffold(
      appBar: AppBar(title: const Text('sfizz test')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(_status),
          const SizedBox(height: 12),
          if (engine == null)
            FilledButton(
                onPressed: _turnOn, child: const Text('Turn sound on'))
          else ...[
            for (final (slot, (_, name, note)) in instruments.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Listener(
                  onPointerDown: (_) => engine.noteOn(slot, note, 100),
                  onPointerUp: (_) => engine.noteOff(slot, note),
                  onPointerCancel: (_) => engine.noteOff(slot, note),
                  child: FilledButton.tonal(
                      onPressed: () {}, child: Text(name)),
                ),
              ),
            TextButton(
              onPressed: () => setState(() => _status = '${engine.stats}'),
              child: const Text('Show engine status'),
            ),
          ],
        ],
      ),
    );
  }
}
