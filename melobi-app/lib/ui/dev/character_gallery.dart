import 'dart:async';

import 'package:flutter/material.dart';

import '../character/animated_character.dart';
import '../character/character_sprites.dart';
import '../character/mascot_figure.dart';

/// Dev-only: all six characters on a fake beat, each with a Note button.
/// Not wired into main; run it with a throwaway `runApp(const MaterialApp(
/// home: CharacterGallery()))`.
class CharacterGallery extends StatefulWidget {
  const CharacterGallery({super.key});

  @override
  State<CharacterGallery> createState() => _CharacterGalleryState();
}

class _CharacterGalleryState extends State<CharacterGallery> {
  final StreamController<int> _steps = StreamController<int>.broadcast();
  final Map<String, CharacterController> _ctl = {
    for (final id in CharacterSprites.ids) id: CharacterController(),
  };
  Timer? _timer;
  double _bpm = 100;
  bool _playing = true;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  void _restart() {
    _timer?.cancel();
    if (!_playing) return;
    final ms = (15000 / _bpm).round();
    _timer = Timer.periodic(Duration(milliseconds: ms), (_) {
      _steps.add(_step);
      _step = (_step + 1) % 32;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _steps.close();
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Characters')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const MascotFigure(height: 56),
                Switch(
                  value: _playing,
                  onChanged: (v) => setState(() {
                    _playing = v;
                    _restart();
                  }),
                ),
                Text('${_bpm.round()} bpm'),
                Expanded(
                  child: Slider(
                    min: 60,
                    max: 160,
                    value: _bpm,
                    onChanged: (v) => setState(() {
                      _bpm = v;
                      _restart();
                    }),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.count(
              crossAxisCount: 3,
              childAspectRatio: 0.62,
              children: [
                for (final id in CharacterSprites.ids)
                  Column(
                    children: [
                      Expanded(
                        child: AnimatedCharacter(
                          id: id,
                          steps: _steps.stream,
                          controller: _ctl[id],
                          bpm: _bpm,
                        ),
                      ),
                      FilledButton(
                        onPressed: _ctl[id]!.note,
                        child: Text('Note $id'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
