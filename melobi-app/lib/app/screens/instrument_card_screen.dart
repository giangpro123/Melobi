import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/audio/mascot_voice.dart';
import '../../core/backend.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/character/animated_character.dart';
import '../../ui/instruments/instrument_surface.dart';
import '../../ui/print/print_widgets.dart';
import '../adaptive_scaffold.dart';
import '../backend/backend_controller.dart';
import '../settings/settings_scope.dart';
import '../theme/tokens.dart';

/// An instrument's card: its real picture framed like a print, its player,
/// where it comes from, one short fact (Melobi reads it aloud), and a seal
/// that plays a few notes on it.
class InstrumentCardScreen extends StatefulWidget {
  const InstrumentCardScreen({super.key, required this.id});
  final InstrumentId id;

  @override
  State<InstrumentCardScreen> createState() => _InstrumentCardScreenState();
}

class _InstrumentCardScreenState extends State<InstrumentCardScreen> {
  late final InstrumentSurface _surface = InstrumentSurface.of(widget.id);
  final CharacterController _char = CharacterController();
  MelobiBackend? _listening;
  StreamSubscription<BackendEvent>? _events;
  final List<Timer> _demo = [];
  bool _playing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final backend = BackendScope.maybeOf(context)?.backend;
    if (!identical(backend, _listening)) {
      _events?.cancel();
      _listening = backend;
      _events = backend?.events.listen((e) {
        if (e is NoteEvent && e.instrument == widget.id && e.velocity > 0) {
          _char.note();
        }
      });
    }
  }

  @override
  void dispose() {
    _stopDemo();
    _events?.cancel();
    _char.dispose();
    super.dispose();
  }

  void _stopDemo() {
    for (final t in _demo) {
      t.cancel();
    }
    _demo.clear();
    _listening?.touch(widget.id, const TouchPoint(4, TouchPhase.up, 0, 0));
  }

  /// Taps the instrument's own marks: up the scale and back down, like a
  /// player trying it out. Works the same on the device and on Max.
  void _listen() {
    _stopDemo();
    final marks = _surface.marks;
    if (marks.isEmpty) return;
    final upTo = math.min(marks.length, 6);
    final order = [
      for (var i = 0; i < upTo; i++) i,
      for (var i = upTo - 2; i >= 0; i--) i,
    ];
    const step = Duration(milliseconds: 300);
    setState(() => _playing = true);
    for (var n = 0; n < order.length; n++) {
      final c = _surface.toCanonical(marks[order[n]]);
      if (c == null) continue;
      _demo.add(Timer(step * n, () {
        final b = _listening;
        if (b == null) {
          _char.note();
        } else {
          b.touch(widget.id, TouchPoint(4, TouchPhase.down, c.dx, c.dy));
        }
      }));
      _demo.add(Timer(step * n + const Duration(milliseconds: 220), () {
        _listening?.touch(widget.id, TouchPoint(4, TouchPhase.up, c.dx, c.dy));
      }));
    }
    _demo.add(Timer(step * order.length, () {
      if (mounted) setState(() => _playing = false);
    }));
  }

  void _read(String factKey) {
    MascotVoice.instance?.say(SettingsScope.of(context).language, factKey);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final id = widget.id;
    final (fact, factKey, region) = switch (id) {
      InstrumentId.bau => (l.factBau, 'factBau', l.regionBau),
      InstrumentId.tranh => (l.factTranh, 'factTranh', l.regionTranh),
      InstrumentId.sao => (l.factSao, 'factSao', l.regionSao),
      InstrumentId.trung => (l.factTrung, 'factTrung', l.regionTrung),
      InstrumentId.trong => (l.factTrong, 'factTrong', l.regionTrong),
      InstrumentId.gong => (l.factGong, 'factGong', l.regionGong),
    };
    return LandscapeLock(
      child: Material(
        color: t.paper,
        child: LayoutBuilder(builder: (context, box) {
          final insets = MediaQuery.paddingOf(context);
          final size = box.biggest;
          final pad = math.max(12.0, size.width * 0.02);
          final barH = math.max(64.0, size.height * 0.11);
          final right = math.min(size.width * 0.40, 520.0);
          return Stack(
            children: [
              const Positioned.fill(
                child: Image(
                  image: ExactAssetImage('assets/art/stage/paper.webp',
                      scale: 2),
                  repeat: ImageRepeat.repeat,
                  excludeFromSemantics: true,
                ),
              ),
              const Positioned.fill(
                child: Image(
                  image: AssetImage('assets/art/stage/pond.webp'),
                  fit: BoxFit.cover,
                  alignment: Alignment.bottomCenter,
                  excludeFromSemantics: true,
                ),
              ),
              // The instrument, framed like a print on the left.
              Positioned(
                left: insets.left + pad,
                top: insets.top + barH + pad * 0.5,
                bottom: math.max(insets.bottom, pad),
                right: insets.right + right + pad * 2,
                child: Center(
                  // The frame hugs the picture (a flute is long and thin).
                  child: AspectRatio(
                    aspectRatio: _surface.imageSize.aspectRatio,
                    child: _PrintFrame(
                      child: Padding(
                        padding: EdgeInsets.all(pad),
                        child: Image.asset(
                          _surface.image,
                          fit: BoxFit.contain,
                          semanticLabel: instrumentNames[id],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // The right column: player, name, region, fact, listen.
              Positioned(
                right: insets.right + pad,
                top: insets.top + pad,
                bottom: math.max(insets.bottom, pad),
                width: right,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        SizedBox(
                          height: size.height * 0.26,
                          width: size.height * 0.24,
                          child: GestureDetector(
                            onTap: _listen,
                            child: AnimatedCharacter(
                              id: id.name,
                              controller: _char,
                              bpm: SettingsScope.of(context).tempo.toDouble(),
                            ),
                          ),
                        ),
                        SizedBox(width: t.spaceSm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              NameCartouche(name: instrumentNames[id]!),
                              SizedBox(height: t.spaceSm),
                              _RegionTag(text: region),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: t.spaceMd),
                    Flexible(
                      child: _FactPanel(
                        text: fact,
                        readLabel: l.cardReadFact,
                        onRead: () => _read(factKey),
                      ),
                    ),
                    SizedBox(height: t.spaceMd),
                    _ListenSeal(
                      label: l.cardListen,
                      playing: _playing,
                      onPressed: _listen,
                    ),
                  ],
                ),
              ),
              Positioned(
                left: insets.left + 12,
                top: insets.top + 8,
                child: SealButton(
                  key: const Key('back'),
                  icon: Icons.arrow_back_rounded,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  color: t.sonRed,
                  onPressed: () => Navigator.maybePop(context),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

/// A print's frame: paper mat, double carved line, red block off register.
class _PrintFrame extends StatelessWidget {
  const _PrintFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.paper.withValues(alpha: 0.92),
        border: Border.all(color: t.printInk, width: 4),
        boxShadow: [BoxShadow(color: t.sonRed, offset: const Offset(8, 8))],
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: t.printInk, width: 1.5),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _RegionTag extends StatelessWidget {
  const _RegionTag({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.leaf,
        border: Border.all(color: t.printInk, width: 2.5),
        borderRadius: BorderRadius.circular(40),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 16, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.place_rounded, color: t.paper, size: 22),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                style: TextStyle(
                  fontFamily: MelobiTokens.displayFont,
                  fontVariations: MelobiTokens.displayWeight(700),
                  fontSize: 18,
                  color: t.paper,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The fact on paper, with a small seal that has Melobi read it aloud.
class _FactPanel extends StatelessWidget {
  const _FactPanel({
    required this.text,
    required this.readLabel,
    required this.onRead,
  });

  final String text;
  final String readLabel;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.paper,
        border: Border.all(color: t.printInk, width: 3),
        borderRadius: BorderRadius.circular(t.radiusSm),
        boxShadow: [BoxShadow(color: t.hoe, offset: const Offset(5, 5))],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(t.spaceMd, t.spaceSm, t.spaceSm, t.spaceSm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Text(
                  text,
                  style: TextStyle(
                    fontFamily: MelobiTokens.displayFont,
                    fontVariations: MelobiTokens.displayWeight(600),
                    fontSize: 21,
                    height: 1.35,
                    color: t.printInk,
                  ),
                ),
              ),
            ),
            SealButton(
              key: const Key('card-read'),
              icon: Icons.record_voice_over_rounded,
              tooltip: readLabel,
              color: t.leaf,
              onPressed: onRead,
            ),
          ],
        ),
      ),
    );
  }
}

/// The big listen seal: a carved red button with a note.
class _ListenSeal extends StatelessWidget {
  const _ListenSeal({
    required this.label,
    required this.playing,
    required this.onPressed,
  });

  final String label;
  final bool playing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: t.sonRed,
        shape: StadiumBorder(side: BorderSide(color: t.printInk, width: 3)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('card-listen'),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 26, 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedRotation(
                  turns: playing ? 0.05 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Icon(Icons.music_note_rounded, color: t.paper, size: 34),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: MelobiTokens.displayFont,
                    fontVariations: MelobiTokens.displayWeight(800),
                    fontSize: 24,
                    color: t.paper,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
