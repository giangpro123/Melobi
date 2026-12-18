import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/settings/settings_scope.dart';
import '../../core/audio/mascot_voice.dart';
import '../character/mascot_figure.dart';
import 'speech_bubble.dart';

/// Melobi, the music-note mascot, who talks to the child.
///
/// Touch it and it hops and says the next of its [lines] in a printed speech
/// bubble. The screen can also make it speak with [TalkingMascotState.say]
/// (a greeting on arrival, a hint when the stage is empty). The bubble opens
/// up and to the left, so the mascot can sit in a bottom-right corner.
class TalkingMascot extends StatefulWidget {
  const TalkingMascot({
    super.key,
    required this.height,
    required this.lines,
    required this.name,
    this.mood = MascotMood.happy,
  });

  /// Melobi's face (story mode reacts with it).
  final MascotMood mood;

  final double height;

  /// What it says on each touch, in turn: (l10n key, text). The key picks
  /// the recorded voice line.
  final List<(String, String)> lines;

  /// Its name for screen readers.
  final String name;

  @override
  State<TalkingMascot> createState() => TalkingMascotState();
}

class TalkingMascotState extends State<TalkingMascot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  String? _text;
  int _next = 0;
  Timer? _hide;

  /// Says [text] for a few seconds (longer lines stay longer), out loud too
  /// when line [voice] was recorded.
  void say(String text, {String? voice}) {
    _hide?.cancel();
    if (voice != null) {
      MascotVoice.instance?.say(SettingsScope.of(context).language, voice);
    }
    setState(() => _text = text);
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _hop.forward(from: 0);
    }
    final ms = 1800 + text.length * 60;
    _hide = Timer(Duration(milliseconds: ms), () {
      if (mounted) setState(() => _text = null);
    });
  }

  void _touched() {
    if (widget.lines.isEmpty) return;
    final (key, text) = widget.lines[_next % widget.lines.length];
    say(text, voice: key);
    _next++;
  }

  @override
  void dispose() {
    _hide?.cancel();
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    final bubbleW = math.max(200.0, h * 1.5);
    return SizedBox(
      width: h * 0.8,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Semantics(
              button: true,
              label: widget.name,
              child: GestureDetector(
                key: const Key('mascot'),
                behavior: HitTestBehavior.opaque,
                onTap: _touched,
                child: AnimatedBuilder(
                  animation: _hop,
                  builder: (context, child) {
                    final v = _hop.value;
                    final y = v == 0 || v == 1
                        ? 0.0
                        : math.sin(v * math.pi * 2).abs();
                    return Transform.translate(
                      offset: Offset(0, -y * h * 0.12),
                      child: child,
                    );
                  },
                  child: ExcludeSemantics(child: MascotFigure(height: h, mood: widget.mood)),
                ),
              ),
            ),
          ),
          Positioned(
            right: h * 0.55,
            bottom: h * 0.72,
            width: bubbleW,
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (child, a) => ScaleTransition(
                  scale: a,
                  alignment: Alignment.bottomRight,
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: _text == null
                    ? const SizedBox.shrink()
                    : Align(
                        key: ValueKey(_text),
                        alignment: Alignment.bottomRight,
                        child: Semantics(
                          liveRegion: true,
                          child: SpeechBubble(text: _text!),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

