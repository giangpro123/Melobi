import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../ui/stage/viet_pattern.dart';
import 'package:flutter/scheduler.dart';

import '../../core/audio/mascot_voice.dart';
import '../../core/backend.dart';
import '../../core/music/touch_maps.dart' show surfaceHeight;
import '../../l10n/app_localizations.dart';
import '../../ui/character/animated_character.dart';
import '../../ui/instruments/instrument_surface.dart';
import '../../ui/print/print_widgets.dart';
import '../../ui/stage/speech_bubble.dart';
import '../adaptive_scaffold.dart';
import '../backend/backend_controller.dart';
import '../routes.dart';
import '../settings/settings_scope.dart';
import '../theme/tokens.dart';

/// One instrument, played on its real picture over the printed lotus pond.
///
/// The picture is as large as the screen allows; touches on it are turned
/// into canonical [TouchPoint]s by the instrument's [InstrumentSurface]. The
/// player sits in a corner and reacts to every note. The free-scale switch,
/// the card and the way back are small printed seals along the top.
class InstrumentScreen extends StatefulWidget {
  const InstrumentScreen({super.key, required this.id});
  final InstrumentId id;

  @override
  State<InstrumentScreen> createState() => _InstrumentScreenState();
}

class _InstrumentScreenState extends State<InstrumentScreen>
    with SingleTickerProviderStateMixin {
  late final InstrumentSurface _surface = InstrumentSurface.of(widget.id);
  bool? _showHint;

  /// Rec state from the engine: 0 idle, 1 waiting, 2 count-in, 3-4 recording.
  int _recState = 0;
  int _count = 0;
  int _step = 0;

  final CharacterController _char = CharacterController();
  MelobiBackend? _listening;
  StreamSubscription<BackendEvent>? _events;

  /// Pointer id -> finger number 0..4, and whether it is on the rod.
  final Map<int, int> _fingers = {};
  final Set<int> _onRod = {};
  final List<SurfaceHit> _hits = [];
  final ValueNotifier<int> _repaint = ValueNotifier(0);
  late final Ticker _ticker;
  final Stopwatch _clock = Stopwatch()..start();
  double? _rodStartY;
  double _rodOffset = 0; // screen px, for the arrow

  double get _now => _clock.elapsedMicroseconds / 1e6;

  /// Until when the marks pulse to show where to touch.
  double _helpUntil = 0;
  String? _say;
  Timer? _sayTimer;

  /// The player says [text] in a bubble for a few seconds.
  void _speak(String text, String voice) {
    _sayTimer?.cancel();
    MascotVoice.instance?.say(SettingsScope.of(context).language, voice);
    setState(() => _say = text);
    _sayTimer = Timer(Duration(milliseconds: 2200 + text.length * 60), () {
      if (mounted) setState(() => _say = null);
    });
  }

  /// Touching the player: light up the places to touch.
  void _help() {
    _helpUntil = _now + 4.5;
    _speak(AppLocalizations.of(context).playerShowWhere, 'playerShowWhere');
    setState(() => _showHint = true);
    _wake();
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _tick());
  }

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
        } else if (e is RecStateEvent && e.instrument == widget.id) {
          setState(() => _recState = e.state);
        } else if (e is CountEvent && e.instrument == widget.id) {
          setState(() => _count = e.count);
        } else if (e is StepEvent && _recState >= 3) {
          setState(() => _step = e.step);
        }
      });
    }
  }

  @override
  void dispose() {
    _sayTimer?.cancel();
    _releaseAll();
    _events?.cancel();
    _char.dispose();
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _tick() {
    final now = _now;
    _hits.removeWhere((h) => now - h.time > 1.2);
    _repaint.value++;
    if (_hits.isEmpty && _onRod.isEmpty && now > _helpUntil) _ticker.stop();
  }

  void _wake() {
    if (!_ticker.isActive) _ticker.start();
  }

  int _fingerFor(int pointer) {
    final used = _fingers.values.toSet();
    var f = 0;
    while (used.contains(f) && f < 4) {
      f++;
    }
    return _fingers[pointer] = f;
  }

  // --- touch -------------------------------------------------------------

  void _pointer(PointerEvent e, _Fit fit, TouchPhase phase) {
    final backend = _listening;
    final p = fit.toPicture(e.localPosition);
    if (phase == TouchPhase.down) {
      final rod = _surface.rodRect;
      if (rod != null && rod.contains(p)) {
        _onRod.add(e.pointer);
        _fingerFor(e.pointer);
        _rodStartY = e.localPosition.dy;
        _rodOffset = 0;
        backend?.rod(_rodPoint(e, fit, phase));
        _wake();
        return;
      }
    }
    final finger = phase == TouchPhase.down
        ? _fingerFor(e.pointer)
        : _fingers[e.pointer];
    if (finger == null) return;
    if (_onRod.contains(e.pointer)) {
      if (phase == TouchPhase.move) {
        _rodOffset = e.localPosition.dy - (_rodStartY ?? e.localPosition.dy);
      }
      backend?.rod(_rodPoint(e, fit, phase));
      if (phase == TouchPhase.up) {
        _onRod.remove(e.pointer);
        _fingers.remove(e.pointer);
        _rodOffset = 0;
      }
      _repaint.value++;
      return;
    }
    final c = _surface.toCanonical(p);
    if (phase == TouchPhase.up) {
      _fingers.remove(e.pointer);
      backend?.touch(
        widget.id,
        TouchPoint(finger, phase, c?.dx ?? 0, c?.dy ?? 0),
      );
      return;
    }
    if (c == null) return;
    backend?.touch(widget.id, TouchPoint(finger, phase, c.dx, c.dy));
    if (phase == TouchPhase.down || _nearestMark(p) != _lastMark[e.pointer]) {
      final m = _nearestMark(p);
      _lastMark[e.pointer] = m;
      _hits.add(SurfaceHit(p, _now, mark: m));
      if (backend == null) _char.note(); // shell without sound: still react
      _wake();
    }
  }

  final Map<int, int?> _lastMark = {};

  int? _nearestMark(Offset p) {
    final marks = _surface.marks;
    int? best;
    var bestD = double.infinity;
    for (var i = 0; i < marks.length; i++) {
      final d = (marks[i] - p).distance;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  /// The rod bends by how far the finger moved from where it touched:
  /// `nc.bend` maps 90 canonical pixels to a full bend; here that is a fifth
  /// of the screen height, so a child's small drag already bends.
  TouchPoint _rodPoint(PointerEvent e, _Fit fit, TouchPhase phase) {
    final travel = fit.screen.height * 0.2;
    final moved = e.localPosition.dy - (_rodStartY ?? e.localPosition.dy);
    final y = 0.5 + moved / travel * 90 / surfaceHeight;
    return TouchPoint(_fingers[e.pointer] ?? 0, phase, 0.5, y);
  }

  void _releaseAll() {
    final backend = _listening;
    for (final entry in _fingers.entries) {
      final up = TouchPoint(entry.value, TouchPhase.up, 0, 0);
      if (_onRod.contains(entry.key)) {
        backend?.rod(up);
      } else {
        backend?.touch(widget.id, up);
      }
    }
    _fingers.clear();
    _onRod.clear();
  }

  // --- build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final s = SettingsScope.of(context);
    final id = widget.id;
    if (_showHint == null) {
      // Show the hint for this visit and remember it was seen, even if the
      // child never dismisses it.
      _showHint = !s.hintSeen(id);
      if (_showHint!) {
        WidgetsBinding.instance.addPostFrameCallback((_) => s.markHintSeen(id));
      }
    }
    final name = instrumentNames[id]!;
    return LandscapeLock(
      child: Material(
        color: t.paper,
        child: VietPattern(
          color: t.sonRed.withValues(alpha: 0.11),
          child: LayoutBuilder(
            builder: (context, box) {
              final insets = MediaQuery.paddingOf(context);
              final size = box.biggest;
              final barH = math.max(56.0, size.height * 0.10);
              // The fact panel on the right; everything else fits beside it.
              final panelW = math.min(320.0, size.width * 0.25);
              final rightEdge = size.width - insets.right - panelW - 12;
              // The player gets its own strip at the side of its corner, so the
              // instrument never covers it and it never covers the instrument.
              final playerH = size.height * 0.24;
              final strip = playerH * 0.9;
              final left = _surface.playerCorner.x < 0;
              final area = Rect.fromLTRB(
                insets.left + 8 + (left ? strip : 0),
                insets.top + barH + 4,
                rightEdge - 8 - (left ? 0 : strip),
                size.height - math.max(insets.bottom, 6),
              );
              final fit = _Fit(_surface.imageSize, area, size);
              final playerBox = Rect.fromLTRB(
                left ? insets.left + 4 : area.right,
                area.top,
                left ? area.left : rightEdge - 4,
                area.bottom,
              );
              final playerTop =
                  playerBox.top +
                  (playerBox.height - playerH) *
                      (_surface.playerCorner.y + 1) /
                      2;
              return Stack(
                children: [
                  // The instrument and its touch surface.
                  Positioned.fromRect(
                    rect: fit.picture,
                    child: Image.asset(
                      _surface.image,
                      fit: BoxFit.fill,
                      excludeFromSemantics: true,
                    ),
                  ),
                  Positioned.fill(
                    child: Semantics(
                      label: name,
                      hint: l.hintSwipe,
                      child: Listener(
                        key: const Key('play-surface'),
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (e) => _pointer(e, fit, TouchPhase.down),
                        onPointerMove: (e) => _pointer(e, fit, TouchPhase.move),
                        onPointerUp: (e) => _pointer(e, fit, TouchPhase.up),
                        onPointerCancel: (e) => _pointer(e, fit, TouchPhase.up),
                        child: CustomPaint(
                          painter: _FeedbackPainter(
                            surface: _surface,
                            fit: fit,
                            hits: _hits,
                            now: () => _now,
                            rodActive: () => _onRod.isNotEmpty,
                            rodOffset: () => _rodOffset,
                            helpUntil: () => _helpUntil,
                            tokens: t,
                            repaint: _repaint,
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Player, in its own strip, in front. Touch it for help.
                  Positioned(
                    left: playerBox.left,
                    width: playerBox.width,
                    top: playerTop,
                    height: playerH,
                    child: Semantics(
                      button: true,
                      label: l.playerHelpLabel,
                      child: GestureDetector(
                        key: const Key('player-help'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _help,
                        child: AnimatedCharacter(
                          id: id.name,
                          controller: _char,
                          bpm: s.tempo.toDouble(),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: left ? playerBox.right - 24 : null,
                    right: left ? null : size.width - playerBox.left - 24,
                    // Beside the player: above its shoulder when it sits low, at
                    // its side when it sits at the top (clear of the top bar).
                    top: _surface.playerCorner.y < 0
                        ? playerTop + playerH * 0.25
                        : null,
                    bottom: _surface.playerCorner.y < 0
                        ? null
                        : size.height - playerTop - playerH * 0.35,
                    child: IgnorePointer(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutBack,
                        transitionBuilder: (child, a) => ScaleTransition(
                          scale: a,
                          alignment: left
                              ? Alignment.bottomLeft
                              : Alignment.bottomRight,
                          child: FadeTransition(opacity: a, child: child),
                        ),
                        child: _say == null
                            ? const SizedBox.shrink()
                            : ConstrainedBox(
                                key: ValueKey(_say),
                                constraints: const BoxConstraints(
                                  maxWidth: 300,
                                ),
                                child: Semantics(
                                  liveRegion: true,
                                  child: SpeechBubble(
                                    text: _say!,
                                    tailRight: !left,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                  // Top: back, name, card, free scale.
                  Positioned(
                    left: insets.left + 12,
                    right: insets.right + 12,
                    top: insets.top + 8,
                    height: barH - 8,
                    child: Row(
                      children: [
                        SealButton(
                          key: const Key('back'),
                          icon: Icons.arrow_back_rounded,
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).backButtonTooltip,
                          color: t.sonRed,
                          onPressed: () => Navigator.maybePop(context),
                        ),
                        SizedBox(width: t.spaceMd),
                        // Name and card button shrink together on small phones.
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                NameCartouche(name: name),
                                SizedBox(width: t.spaceSm),
                                _CardPill(
                                  label: l.openCard,
                                  onPressed: () => Navigator.pushNamed(
                                    context,
                                    Routes.card(id),
                                  ),
                                ),
                                SizedBox(width: t.spaceMd),
                                ..._controls(context, l, t),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: t.spaceSm),
                        _FreeScale(
                          label: l.freeScale,
                          value: s.freeScale(id) || s.scale == ScaleId.unlocked,
                          // The global Unlocked scale already frees every
                          // instrument, so the switch then shows on and cannot
                          // be changed. The backend follows the store.
                          onChanged: s.scale == ScaleId.unlocked
                              ? null
                              : (v) => s.setFreeScale(id, v),
                        ),
                      ],
                    ),
                  ),
                  // Did you know? Where it comes from and one fact.
                  Positioned(
                    right: insets.right + 8,
                    width: panelW,
                    top: insets.top + barH + 4,
                    bottom: math.max(insets.bottom, 8),
                    child: _FactSide(id: id),
                  ),
                  if (_recState > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: insets.top + barH + 6,
                      child: IgnorePointer(
                        child: Center(child: _recBanner(l, t)),
                      ),
                    ),
                  if (_showHint!)
                    _Hint(
                      surface: _surface,
                      fit: fit,
                      label: l.hintSwipe,
                      onDismiss: () => setState(() => _showHint = false),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

extension on _InstrumentScreenState {
  /// A / B / mine, Rec and Join, in the top bar. The chosen tune glows.
  List<Widget> _controls(
    BuildContext context,
    AppLocalizations l,
    MelobiTokens t,
  ) {
    final c = BackendScope.maybeOf(context);
    final id = widget.id;
    final src = c?.sourceOf(id) ?? LoopSource.a;
    final joined = c?.onStage.contains(id) ?? false;
    final rec = _recState > 0;
    Widget chip(String label, LoopSource s) => _Chip(
      key: Key('src-${s.name}'),
      label: label,
      on: src == s,
      onColor: t.hoe,
      onTap: () => c?.setSource(id, s),
    );
    return [
      chip('A', LoopSource.a),
      const SizedBox(width: 6),
      chip('B', LoopSource.b),
      const SizedBox(width: 6),
      chip(l.patternMine, LoopSource.mine),
      SizedBox(width: t.spaceMd),
      _Chip(
        key: const Key('rec'),
        label: rec ? l.recordStop : l.record,
        on: rec,
        onColor: t.sonRed,
        onTap: () => c?.backend.setRecord(id, !rec),
      ),
      const SizedBox(width: 6),
      _Chip(
        key: const Key('join'),
        label: joined ? l.joined : l.join,
        on: joined,
        onColor: t.leaf,
        onTap: () => c?.setOnStage(id, !joined),
      ),
    ];
  }

  /// Waiting, the big 4-3-2-1, then a bar filling over the two bars.
  Widget _recBanner(AppLocalizations l, MelobiTokens t) {
    final style = TextStyle(
      fontFamily: MelobiTokens.displayFont,
      fontVariations: MelobiTokens.displayWeight(800),
      color: Colors.white,
    );
    final Widget inner;
    if (_recState == 2 && _count > 0) {
      inner = Text('$_count', style: style.copyWith(fontSize: 64, height: 1));
    } else if (_recState >= 3) {
      final done = ((_recState - 3) * 16 + _step % 16 + 1) / 32;
      inner = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.recNow, style: style.copyWith(fontSize: 22)),
          const SizedBox(width: 12),
          SizedBox(
            width: 220,
            child: Row(
              children: [
                for (var bar = 0; bar < 2; bar++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          minHeight: 16,
                          value: ((done * 2) - bar).clamp(0.0, 1.0),
                          color: t.hoe,
                          backgroundColor: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    } else {
      inner = Text(l.recWaiting, style: style.copyWith(fontSize: 22));
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
      decoration: BoxDecoration(
        color: t.sonRed,
        borderRadius: BorderRadius.circular(40),
        boxShadow: [
          BoxShadow(
            color: t.printInk.withValues(alpha: 0.3),
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: inner,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.label,
    required this.on,
    required this.onColor,
    required this.onTap,
  });

  final String label;
  final bool on;
  final Color onColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dark = onColor.computeLuminance() < 0.5;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      constraints: BoxConstraints(
        minHeight: t.childTouch,
        minWidth: t.childTouch,
      ),
      decoration: BoxDecoration(
        color: on ? onColor : Colors.white,
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: t.printInk, width: 3),
        boxShadow: on
            ? [BoxShadow(color: onColor.withValues(alpha: 0.8), blurRadius: 14)]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(40),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: MelobiTokens.displayFont,
                  fontVariations: MelobiTokens.displayWeight(800),
                  fontSize: 22,
                  color: on && dark ? Colors.white : t.printInk,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Picture <-> screen: the picture fitted (contain) into the play area.
class _Fit {
  _Fit(Size image, Rect area, this.screen) {
    final s = math.min(area.width / image.width, area.height / image.height);
    scale = s;
    picture = Rect.fromCenter(
      center: area.center,
      width: image.width * s,
      height: image.height * s,
    );
  }

  final Size screen;
  late final double scale;
  late final Rect picture;

  Offset toPicture(Offset screenPoint) =>
      (screenPoint - picture.topLeft) / scale;
}

class _FeedbackPainter extends CustomPainter {
  _FeedbackPainter({
    required this.surface,
    required this.fit,
    required this.hits,
    required this.now,
    required this.rodActive,
    required this.rodOffset,
    required this.helpUntil,
    required this.tokens,
    required super.repaint,
  });

  final double Function() helpUntil;

  final InstrumentSurface surface;
  final _Fit fit;
  final List<SurfaceHit> hits;
  final double Function() now;
  final bool Function() rodActive;
  final double Function() rodOffset;
  final MelobiTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final t = now();
    canvas.save();
    canvas.translate(fit.picture.left, fit.picture.top);
    canvas.scale(fit.scale);
    final ink = tokens.printInk;
    final lineW = 2.5 / fit.scale;

    // Printed marks on the zones; a mark flashes yellow when played.
    final marks = surface.marks;
    for (var i = 0; i < marks.length; i++) {
      var flash = 0.0;
      for (final h in hits) {
        if (h.mark == i) flash = math.max(flash, 1 - (t - h.time) / 0.5);
      }
      flash = flash.clamp(0.0, 1.0);
      // While helping, the marks pulse one after another, left to right.
      final help = t < helpUntil() ? math.sin(t * 6 - i * 0.6).abs() : 0.0;
      final r = surface.markRadius * (1 + 0.25 * flash + 0.45 * help);
      canvas.drawCircle(
        marks[i],
        r,
        Paint()
          ..color = Color.lerp(
            tokens.hoe.withValues(alpha: 0.55),
            tokens.hoe.withValues(alpha: 0.95),
            math.max(flash, help),
          )!,
      );
      canvas.drawCircle(
        marks[i],
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = lineW
          ..color = ink.withValues(alpha: 0.75),
      );
    }

    surface.paintFeedback(canvas, hits, t);

    // A ring printed outward from each touch.
    for (final h in hits) {
      final age = t - h.time;
      if (age > 0.7) continue;
      final k = age / 0.7;
      canvas.drawCircle(
        h.at,
        18 + 70 * Curves.easeOut.transform(k),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (5 * (1 - k) + 1) / fit.scale
          ..color = tokens.sonRed.withValues(alpha: 0.8 * (1 - k)),
      );
    }

    // The rod: a carved double arrow beside it while it is held.
    final rod = surface.rodRect;
    if (rod != null) {
      final active = rodActive();
      final c = Offset(rod.left + 10, rod.center.dy);
      final dy = active ? rodOffset() / fit.scale : 0.0;
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 7 / fit.scale * (active ? 1.4 : 1)
        ..color = (active ? tokens.sonRed : ink).withValues(
          alpha: active ? 1 : 0.55,
        );
      final top = c + Offset(0, -110 + dy * 0.3);
      final bottom = c + Offset(0, 110 + dy * 0.3);
      canvas.drawLine(top, bottom, p);
      for (final (tip, dir) in [(top, 1.0), (bottom, -1.0)]) {
        canvas.drawLine(tip, tip + Offset(-22, 26 * dir), p);
        canvas.drawLine(tip, tip + Offset(22, 26 * dir), p);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FeedbackPainter old) => true;
}

/// The way to the instrument's card: a leaf-green printed pill with its name.
class _CardPill extends StatelessWidget {
  const _CardPill({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.leaf,
      shape: StadiumBorder(side: BorderSide(color: t.printInk, width: 3)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('open-card'),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: t.childTouch),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 18, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_stories_rounded, color: t.paper, size: 28),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: MelobiTokens.displayFont,
                    fontVariations: MelobiTokens.displayWeight(800),
                    fontSize: 20,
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

/// Free scale: a printed switch with a music note and its name.
class _FreeScale extends StatelessWidget {
  const _FreeScale({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.paper,
        border: Border.all(color: t.printInk, width: 3),
        borderRadius: BorderRadius.circular(40),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 14, right: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.music_note_rounded, color: t.sonRed, size: 28),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: MelobiTokens.displayFont,
                fontVariations: MelobiTokens.displayWeight(700),
                fontSize: 18,
                color: t.printInk,
              ),
            ),
            Semantics(
              label: label,
              child: Switch(
                key: const Key('free-scale'),
                value: value,
                onChanged: onChanged,
                activeThumbColor: t.paper,
                activeTrackColor: t.leaf,
                inactiveThumbColor: t.paper,
                inactiveTrackColor: t.printInk.withValues(alpha: 0.35),
                trackOutlineColor: WidgetStatePropertyAll(t.printInk),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// First visit: a pointing hand pulses on the first zone (and an arrow on the
/// rod). Any touch dismisses it.
class _Hint extends StatefulWidget {
  const _Hint({
    required this.surface,
    required this.fit,
    required this.label,
    required this.onDismiss,
  });

  final InstrumentSurface surface;
  final _Fit fit;
  final String label;
  final VoidCallback onDismiss;

  @override
  State<_Hint> createState() => _HintState();
}

class _HintState extends State<_Hint> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
      _pulse.value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final f = widget.fit;
    final marks = widget.surface.marks;
    final at = marks.isNotEmpty
        ? f.picture.topLeft + marks[marks.length ~/ 2] * f.scale
        : f.picture.center;
    final rod = widget.surface.rodRect;
    return Positioned.fill(
      // A raw listener, not a tap detector: it must not win the gesture
      // from what lies under it (the first touch also plays).
      child: Listener(
        key: const Key('gesture-hint'),
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => widget.onDismiss(),
        child: Semantics(
          label: widget.label,
          button: true,
          child: Stack(
            children: [
              _pointer(t, at, Icons.touch_app_rounded),
              if (rod != null)
                _pointer(
                  t,
                  f.picture.topLeft + rod.center * f.scale,
                  Icons.swipe_vertical_rounded,
                ),
              // Invisible but reachable for screen readers and tests.
              Positioned(
                right: 0,
                bottom: 0,
                child: Opacity(
                  opacity: 0,
                  child: TextButton(
                    key: const Key('hint-dismiss'),
                    onPressed: widget.onDismiss,
                    child: const SizedBox.square(dimension: 1),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pointer(MelobiTokens t, Offset at, IconData icon) {
    const d = 84.0;
    return Positioned(
      left: at.dx - d / 2,
      top: at.dy - d * 0.15,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, -10 * _pulse.value),
            child: child,
          ),
          child: Container(
            width: d,
            height: d,
            decoration: ShapeDecoration(
              color: t.hoe,
              shape: CircleBorder(
                side: BorderSide(color: t.printInk, width: 3),
              ),
            ),
            child: Icon(icon, size: 48, color: t.printInk),
          ),
        ),
      ),
    );
  }
}

/// The side panel: region, one short fact, and a button to hear it read.
/// Who took each photo in the fact panel (Wikimedia Commons).
const _photoCredit = {
  InstrumentId.bau: 'Davidlohr Bueso, CC BY 2.0',
  InstrumentId.tranh: 'Duongdangninh, CC BY-SA 4.0',
  InstrumentId.sao: 'Violetbonmua, CC BY-SA 4.0',
  InstrumentId.trung: 'Daderot, CC0',
  InstrumentId.gong: 'Bùi Thụy Đào Nguyên, CC BY-SA 3.0',
  InstrumentId.trong: 'Trúc Đồng, CC BY-SA 4.0',
};

class _FactSide extends StatelessWidget {
  const _FactSide({required this.id});
  final InstrumentId id;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final (fact, factKey, region) = switch (id) {
      InstrumentId.bau => (l.factBau, 'factBau', l.regionBau),
      InstrumentId.tranh => (l.factTranh, 'factTranh', l.regionTranh),
      InstrumentId.sao => (l.factSao, 'factSao', l.regionSao),
      InstrumentId.trung => (l.factTrung, 'factTrung', l.regionTrung),
      InstrumentId.trong => (l.factTrong, 'factTrong', l.regionTrong),
      InstrumentId.gong => (l.factGong, 'factGong', l.regionGong),
    };
    TextStyle font(double size, double w, Color c) => TextStyle(
      fontFamily: MelobiTokens.displayFont,
      fontVariations: MelobiTokens.displayWeight(w),
      fontSize: size,
      height: 1.25,
      color: c,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: t.fieldOf(id), width: 4),
        boxShadow: [
          BoxShadow(
            color: t.printInk.withValues(alpha: 0.18),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lightbulb_rounded, color: t.hoe, size: 26),
              const SizedBox(width: 6),
              Flexible(
                child: Text(l.didYouKnow, style: font(21, 800, t.printInk)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: t.paper,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.place_rounded, size: 18, color: t.sonRed),
                const SizedBox(width: 4),
                Flexible(child: Text(region, style: font(15, 700, t.printInk))),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                // Photo and text grow and shrink with the screen: the photo
                // takes at most 45% of the space so the fact stays readable.
                final photoH = math.min(
                  box.maxWidth / 1.6,
                  box.maxHeight * 0.45,
                );
                final textSize = (box.maxHeight / 14).clamp(13.0, 18.0);
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(
                          height: photoH,
                          width: double.infinity,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                'assets/art/facts/${id.name}.webp',
                                fit: BoxFit.cover,
                                alignment: const Alignment(0, -0.6),
                                semanticLabel: region,
                              ),
                              Align(
                                alignment: Alignment.bottomRight,
                                child: Container(
                                  color: const Color(0x8C000000),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    'Ảnh: ${_photoCredit[id]}',
                                    style: font(9, 500, Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(fact, style: font(textSize, 600, t.printInk)),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('read-fact'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFFD6CC),
                foregroundColor: t.printInk,
                minimumSize: const Size(0, 46),
                shape: const StadiumBorder(),
              ),
              onPressed: () => MascotVoice.instance?.say(
                SettingsScope.of(context).language,
                factKey,
              ),
              icon: const Icon(Icons.volume_up_rounded),
              label: Text(l.cardReadFact, style: font(17, 800, t.printInk)),
            ),
          ),
        ],
      ),
    );
  }
}
