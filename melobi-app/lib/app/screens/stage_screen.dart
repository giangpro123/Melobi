import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../core/backend.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/character/animated_character.dart';
import '../../ui/stage/pattern_strip.dart';
import '../../ui/stage/play_seal.dart';
import '../../ui/stage/stage_layout.dart';
import '../../ui/stage/talking_mascot.dart';
import '../adaptive_scaffold.dart';
import '../backend/backend_controller.dart';
import '../routes.dart';
import '../settings/settings_store.dart';
import '../story/lesson_hud.dart';
import '../../ui/character/mascot_figure.dart';
import '../settings/settings_scope.dart';
import '../theme/tokens.dart';

/// The band stage, printed like a Đông Hồ woodblock picture.
///
/// Players wait in a row along the bottom. Drag one up onto the stage to put
/// it in the band, or back down to take it out; touch one to play its
/// instrument. The red seal plays and stops the band: only the players on
/// the stage play. Nothing on the screen needs reading.
class StageScreen extends StatefulWidget {
  const StageScreen({super.key});

  @override
  State<StageScreen> createState() => _StageScreenState();
}

class _StageScreenState extends State<StageScreen>
    with SingleTickerProviderStateMixin {
  // Used only when there is no backend (tests of the shell alone).
  bool _localPlaying = false;
  final Set<InstrumentId> _localStage = {InstrumentId.bau, InstrumentId.tranh};

  final Map<InstrumentId, LoopSource> _localSources = {
    for (final id in InstrumentId.values) id: LoopSource.a,
  };

  final GlobalKey _stackKey = GlobalKey();
  final StreamController<int> _steps = StreamController<int>.broadcast();
  final Map<InstrumentId, CharacterController> _chars = {
    for (final id in InstrumentId.values) id: CharacterController(),
  };
  MelobiBackend? _listening;
  final GlobalKey<TalkingMascotState> _mascot = GlobalKey();
  Timer? _greeting;

  // --- Story: "help the musicians" --------------------------------------

  /// Melobi's face on the stage.
  MascotMood _mood = MascotMood.happy;
  Timer? _moodTimer, _storyTimer;

  /// What the stage was last synced to (story done set + finished).
  String? _storySync;

  /// Who just finished a lesson and walks up to the stage (a slow move).
  InstrumentId? _walking;

  SettingsStore get _settings => SettingsScope.of(context);
  bool get _story => !_settings.storyFinished;

  /// Melobi says line [key] (l10n and voice), optionally with a face.
  void _melobi(
    String key, {
    MascotMood? mood,
    Duration hold = const Duration(seconds: 3),
  }) {
    final l = AppLocalizations.of(context);
    _mascot.currentState?.say(melobiLine(l, key), voice: key);
    if (mood != null) {
      _moodTimer?.cancel();
      setState(() => _mood = mood);
      _moodTimer = Timer(hold, () {
        if (mounted) setState(() => _mood = MascotMood.happy);
      });
    }
  }

  static String _helpKey(InstrumentId id) => switch (id) {
    InstrumentId.bau => 'storyHelpBau',
    InstrumentId.tranh => 'storyHelpTranh',
    InstrumentId.sao => 'storyHelpSao',
    InstrumentId.trung => 'storyHelpTrung',
    InstrumentId.trong => 'storyHelpTrong',
    InstrumentId.gong => 'storyHelpGong',
  };

  /// Melobi asks for the next musician, who hops.
  void _askNext() {
    if (!mounted || !_story) return;
    final next = _settings.storyNext;
    if (next == null) return;
    _melobi(_helpKey(next), mood: MascotMood.surprised);
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _hop.forward(from: 0);
    }
  }

  /// In the story the stage holds exactly the musicians already helped.
  void _syncStoryStage() {
    if (_ctl == null) return;
    final key = '${_settings.storyFinished}:${_settings.storyDoneSet}';
    if (key == _storySync) return;
    _storySync = key;
    if (!_story) return;
    final done = _settings.storyDoneSet;
    // Not during this build: moving players notifies the backend scope.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final id in InstrumentId.values) {
        if (_stage.contains(id) != done.contains(id)) {
          _setOnStage(id, done.contains(id));
        }
      }
    });
  }

  Future<void> _openPlayer(InstrumentId id) async {
    final s = _settings;
    if (!_story || s.storyDone(id)) {
      Navigator.pushNamed(context, Routes.instrument(id));
      return;
    }
    _storyTimer?.cancel();
    if (_playing) _ctl?.setBandPlaying(false);
    final result = await Navigator.pushNamed<Object?>(
      context,
      Routes.lesson(id),
    );
    if (!mounted || result is! int) return;
    await s.completeStory(id, result);
    if (!mounted) return;
    // Back on the stage: the musician walks up, then the band plays the
    // song again from the beginning with the new part.
    setState(() => _walking = id);
    _setOnStage(id, true);
    final all = s.storyDoneSet.length == InstrumentId.values.length;
    _storyTimer = Timer(const Duration(milliseconds: 1100), () {
      if (!mounted) return;
      setState(() => _walking = null);
      final c = _ctl;
      c?.setBandPlaying(false);
      c?.setBandPlaying(true);
      if (all) {
        _melobi(
          'storyConcert',
          mood: MascotMood.cheer,
          hold: const Duration(seconds: 6),
        );
        // The concert: the whole song a few times, then free play.
        _storyTimer = Timer(const Duration(seconds: 16), () async {
          if (!mounted) return;
          await _settings.finishStory();
          if (!mounted) return;
          _melobi(
            'storyFreePlay',
            mood: MascotMood.love,
            hold: const Duration(seconds: 5),
          );
        });
      } else {
        _melobi('storyReplay', mood: MascotMood.cheer);
        _storyTimer = Timer(const Duration(seconds: 8), _askNext);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    // Melobi says hello shortly after the stage appears.
    _greeting = Timer(const Duration(milliseconds: 700), () {
      final m = _mascot.currentState;
      if (m == null || !mounted) return;
      if (_story) {
        _melobi(
          _settings.storyDoneSet.isEmpty ? 'storyStart' : 'storyReplay',
          mood: MascotMood.happy,
        );
        _storyTimer = Timer(const Duration(seconds: 4), _askNext);
      } else {
        m.say(AppLocalizations.of(context).mascotHello, voice: 'mascotHello');
      }
    });
  }

  StreamSubscription<BackendEvent>? _events;

  InstrumentId? _dragId;
  Offset _dragPos = Offset.zero;

  /// Set for one frame after a drop, so the player starts its move to its
  /// spot from where the finger let go.
  ({InstrumentId id, Offset feet, double height})? _landing;

  /// A small hop of the waiting players and the mascot: "drag us up!", when
  /// the seal is pressed with nobody on the stage.
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final backend = BackendScope.maybeOf(context)?.backend;
    _syncStoryStage();
    if (!identical(backend, _listening)) {
      _events?.cancel();
      _listening = backend;
      _events = backend?.events.listen(_onEvent);
    }
  }

  void _onEvent(BackendEvent e) {
    switch (e) {
      case StepEvent(:final step):
        _steps.add(step);
      case NoteEvent(:final instrument):
        _chars[instrument]!.note();
      default:
    }
  }

  @override
  void dispose() {
    _greeting?.cancel();
    _storyTimer?.cancel();
    _moodTimer?.cancel();
    _events?.cancel();
    _steps.close();
    for (final c in _chars.values) {
      c.dispose();
    }
    _hop.dispose();
    super.dispose();
  }

  BackendController? get _ctl => BackendScope.maybeOf(context);
  bool get _playing => _ctl?.playing ?? _localPlaying;
  Set<InstrumentId> get _stage => _ctl?.onStage ?? _localStage;

  void _setOnStage(InstrumentId id, bool on) {
    final c = _ctl;
    if (c != null) {
      c.setOnStage(id, on);
    } else {
      setState(() => on ? _localStage.add(id) : _localStage.remove(id));
    }
  }

  void _toggleBand() {
    final on = !_playing;
    if (on && _stage.isEmpty) {
      if (_story) {
        _askNext();
        return;
      }
      _mascot.currentState?.say(
        AppLocalizations.of(context).mascotDrag,
        voice: 'mascotDrag',
      );
      if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
        _hop.forward(from: 0);
      }
      return;
    }
    final c = _ctl;
    if (c != null) {
      c.setBandPlaying(on);
    } else {
      setState(() => _localPlaying = on);
    }
  }

  Offset _local(Offset global) {
    final box = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(global) ?? global;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final tempo = SettingsScope.of(context).tempo.toDouble();
    final playing = _playing;
    final stage = _stage;
    return LandscapeLock(
      child: Material(
        color: t.paper,
        child: LayoutBuilder(
          builder: (context, box) {
            final insets = MediaQuery.paddingOf(context);
            final lay = StageLayout(box.biggest, insets: insets);
            final dragOverStage = _dragId != null && lay.isOnStage(_dragPos);
            return Semantics(
              label: l.stageTitle,
              hint: l.stageHint,
              explicitChildNodes: true,
              child: Stack(
                key: _stackKey,
                clipBehavior: Clip.hardEdge,
                children: [
                  // The painted pavilion and its deck.
                  Positioned.fromRect(
                    rect: lay.plateRect,
                    child: const Image(
                      image: AssetImage('assets/art/stage/backdrop.webp'),
                      fit: BoxFit.fill,
                      excludeFromSemantics: true,
                    ),
                  ),
                  // A soft shade under the deck's front edge, so the waiting
                  // row reads as the ground in front of the stage.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: lay.stageHeight,
                    height: 18,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            t.printInk.withValues(alpha: 0.16),
                            t.printInk.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Story: a bouncing arrow over the musician to help next.
                  if (_story && _settings.storyNext != null && _dragId == null)
                    _NextPointer(
                      feet: lay.waitFeet(_settings.storyNext!),
                      height: lay.waitPlayerHeight,
                    ),
                  // The logo.
                  Positioned.fromRect(
                    rect: lay.scrollRect,
                    child: _TitleScroll(text: l.appName),
                  ),
                  // Where the dragged player will land.
                  if (dragOverStage)
                    _spot(lay, lay.stageFeet(_dragId!), lay.stagePlayerHeight),
                  // Ghosts in the waiting row for the players on stage.
                  for (final id in InstrumentId.values)
                    if (stage.contains(id) || _dragId == id)
                      _place(
                        feet: lay.waitFeet(id),
                        height: lay.waitPlayerHeight,
                        width: lay.waitSpacing,
                        child: _Ghost(id: id, color: t.printInk),
                      ),
                  // Players, back row (stage) first.
                  for (final id in StageLayout.stageOrder)
                    if (stage.contains(id))
                      _player(
                        lay,
                        id,
                        onStage: true,
                        playing: playing,
                        tempo: tempo,
                        l: l,
                      ),
                  for (final id in InstrumentId.values)
                    if (!stage.contains(id))
                      _player(
                        lay,
                        id,
                        onStage: false,
                        playing: false,
                        tempo: tempo,
                        l: l,
                      ),
                  // Which pattern each player on the stage plays.
                  for (final id in StageLayout.stageOrder)
                    if (stage.contains(id) && _dragId != id)
                      _patternSeal(lay, id, l),
                  // The play seal.
                  Positioned(
                    left: lay.sealCenter.dx - lay.sealDiameter / 2,
                    top: lay.sealCenter.dy - lay.sealDiameter / 2,
                    child: PlaySeal(
                      key: const Key('band-toggle'),
                      diameter: lay.sealDiameter,
                      playing: playing,
                      label: playing ? l.bandStop : l.bandPlay,
                      onPressed: _toggleBand,
                    ),
                  ),
                  // Mascot, bottom right.
                  Positioned(
                    right: insets.right + box.maxWidth * 0.015,
                    bottom: math.max(insets.bottom, box.maxHeight * 0.02),
                    child: TalkingMascot(
                      key: _mascot,
                      height: lay.mascotHeight,
                      name: l.mascotName,
                      mood: _mood,
                      lines: _story && _settings.storyNext != null
                          ? [
                              (
                                _helpKey(_settings.storyNext!),
                                melobiLine(l, _helpKey(_settings.storyNext!)),
                              ),
                            ]
                          : [
                              ('mascotHello', l.mascotHello),
                              ('mascotDrag', l.mascotDrag),
                              ('mascotPlay', l.mascotPlay),
                              ('mascotTouch', l.mascotTouch),
                            ],
                    ),
                  ),
                  // Settings, top right on the curtain.
                  Positioned(
                    top: insets.top + 10,
                    right: insets.right + 12,
                    child: _SettingsSeal(
                      tooltip: l.settings,
                      onPressed: () =>
                          Navigator.pushNamed(context, Routes.settings),
                    ),
                  ),
                  // The player being dragged, under the finger.
                  if (_dragId != null)
                    _place(
                      follow: true,
                      feet: _dragFeet(lay),
                      height: _dragHeight(lay),
                      width: lay.waitSpacing,
                      child: IgnorePointer(
                        child: Transform.scale(
                          scale: 1.06,
                          alignment: Alignment.bottomCenter,
                          child: _Figure(
                            id: _dragId!,
                            shadow: t.printInk.withValues(alpha: 0.18),
                            child: AnimatedCharacter(
                              id: _dragId!.name,
                              controller: _chars[_dragId!],
                              bpm: tempo,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _player(
    StageLayout lay,
    InstrumentId id, {
    required bool onStage,
    required bool playing,
    required double tempo,
    required AppLocalizations l,
  }) {
    final t = context.tokens;
    final land = _landing?.id == id ? _landing : null;
    final feet = land?.feet ?? (onStage ? lay.stageFeet(id) : lay.waitFeet(id));
    final height =
        land?.height ??
        (onStage ? lay.stagePlayerHeight : lay.waitPlayerHeight);
    final width = onStage ? lay.stageSpacing : lay.waitSpacing;
    final name = instrumentNames[id]!;
    Widget figure = _Figure(
      id: id,
      // A soft printed ink shadow; no glow (the user's call).
      shadow: t.printInk.withValues(alpha: playing ? 0.24 : 0.14),
      child: AnimatedCharacter(
        id: id.name,
        steps: playing ? _steps.stream : null,
        controller: _chars[id],
        bpm: tempo,
      ),
    );
    final next = _story ? _settings.storyNext : null;
    if (!onStage && (next == null || next == id)) {
      figure = _Hop(hop: _hop, lift: height * 0.08, child: figure);
    }
    // While dragged, the player stays in the tree (it owns the gesture) but
    // is hidden; the copy under the finger is drawn on top.
    if (_dragId == id) figure = Opacity(opacity: 0, child: figure);
    return _place(
      key: ValueKey('slot-${id.name}'),
      jump: land != null,
      slow: _walking == id,
      feet: feet,
      height: height,
      width: width,
      child: Semantics(
        button: true,
        label: name,
        value: onStage ? l.onStage : null,
        hint: l.openInstrument,
        customSemanticsActions: {
          CustomSemanticsAction(
            label: onStage ? l.leaveBand : l.joinBand,
          ): () =>
              _setOnStage(id, !onStage),
        },
        child: GestureDetector(
          key: Key('player-${id.name}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _openPlayer(id),
          // In the story the musicians go up by being helped, not dragged.
          onPanStart: _story
              ? null
              : (d) => setState(() {
                  _dragId = id;
                  _dragPos = _local(d.globalPosition);
                }),
          onPanUpdate: _story
              ? null
              : (d) => setState(() => _dragPos = _local(d.globalPosition)),
          onPanEnd: _story ? null : (_) => _drop(lay),
          onPanCancel: _story ? null : () => setState(() => _dragId = null),
          child: figure,
        ),
      ),
    );
  }

  /// The rhythm strip in front of a stage player's feet: its loop's beats,
  /// lit in time while the band plays; touch to switch pattern. Its own hit
  /// target, drawn above the player, so it never starts a drag or opens the
  /// instrument.
  Widget _patternSeal(StageLayout lay, InstrumentId id, AppLocalizations l) {
    final w = math.max(lay.stageSpacing * 0.96, 96.0);
    const h = 48.0;
    final feet = lay.stageFeet(id);
    final c = _ctl;
    final source = c?.sourceOf(id) ?? _localSources[id]!;
    final name = switch (source) {
      LoopSource.a => l.patternA,
      LoopSource.b => l.patternB,
      LoopSource.mine => l.patternMine,
    };
    return Positioned(
      key: ValueKey('pattern-slot-${id.name}'),
      left: feet.dx - w / 2,
      top: feet.dy - h * 0.2,
      width: w,
      height: h,
      child: PatternStrip(
        key: Key('pattern-${id.name}'),
        id: id,
        pattern: c?.patternOf(id, source) ?? List.filled(32, false),
        steps: _playing ? _steps.stream : null,
        label: l.changePattern,
        value: name,
        onPressed: () {
          if (c != null) {
            c.cycleSource(id);
          } else {
            setState(
              () => _localSources[id] = switch (source) {
                LoopSource.a => LoopSource.b,
                _ => LoopSource.a,
              },
            );
          }
        },
      ),
    );
  }

  void _drop(StageLayout lay) {
    final id = _dragId;
    if (id == null) return;
    final on = lay.isOnStage(_dragPos);
    setState(() {
      _dragId = null;
      _landing = (id: id, feet: _dragFeet(lay), height: _dragHeight(lay));
    });
    _setOnStage(id, on);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _landing = null);
    });
  }

  Offset _dragFeet(StageLayout lay) =>
      _dragPos + Offset(0, lay.stagePlayerHeight * 0.45);

  double _dragHeight(StageLayout lay) =>
      lay.isOnStage(_dragPos) ? lay.stagePlayerHeight : lay.waitPlayerHeight;

  /// Places [child] in a box whose bottom centre is [feet]. The touch box is
  /// [width] wide so neighbours do not steal each other's touches; the
  /// figure itself may be wider.
  Widget _place({
    Key? key,
    bool jump = false,
    bool slow = false,
    bool follow = false,
    required Offset feet,
    required double height,
    required double width,
    required Widget child,
  }) {
    final w = math.max(width * 0.94, 56.0);
    final box = OverflowBox(
      maxWidth: height * 1.2,
      alignment: Alignment.bottomCenter,
      child: child,
    );
    // Under the finger: no easing at all, it must not lag.
    if (follow) {
      return Positioned(
        left: feet.dx - w / 2,
        top: feet.dy - height,
        width: w,
        height: height,
        child: box,
      );
    }
    return AnimatedPositioned(
      key: key,
      duration: jump
          ? Duration.zero
          : Duration(milliseconds: slow ? 1000 : 320),
      curve: slow ? Curves.easeInOutCubic : Curves.easeOutBack,
      left: feet.dx - w / 2,
      top: feet.dy - height,
      width: w,
      height: height,
      child: box,
    );
  }

  Widget _spot(StageLayout lay, Offset feet, double height) {
    final t = context.tokens;
    final w = math.min(height * 0.8, lay.stageSpacing * 1.1);
    return Positioned(
      left: feet.dx - w / 2,
      top: feet.dy - w * 0.14,
      width: w,
      height: w * 0.28,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: t.hoe.withValues(alpha: 0.55),
            shape: OvalBorder(side: BorderSide(color: t.printInk, width: 2.5)),
          ),
        ),
      ),
    );
  }
}

/// A player standing on a printed ellipse.
class _Figure extends StatelessWidget {
  const _Figure({required this.id, required this.shadow, required this.child});
  final InstrumentId id;
  final Color shadow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final h = box.maxHeight;
        return Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              bottom: -h * 0.03,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: h * 0.62,
                height: h * 0.11,
                decoration: ShapeDecoration(
                  color: shadow,
                  shape: const OvalBorder(),
                ),
              ),
            ),
            Positioned.fill(
              child: Align(alignment: Alignment.bottomCenter, child: child),
            ),
          ],
        );
      },
    );
  }
}

/// The print a player leaves in the waiting row while on the stage.
class _Ghost extends StatelessWidget {
  const _Ghost({required this.id, required this.color});
  final InstrumentId id;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Image.asset(
          'assets/art/player_${id.name}.webp',
          color: color.withValues(alpha: 0.05),
          colorBlendMode: BlendMode.srcIn,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}

/// The Melobi logo, cut out with a white die-cut edge like the players'
/// stickers, straight on the painting.
class _TitleScroll extends StatelessWidget {
  const _TitleScroll({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    label: text,
    excludeSemantics: true,
    child: const Image(
      image: AssetImage('assets/art/stage/logo.webp'),
      fit: BoxFit.contain,
    ),
  );
}

/// Settings: a small hòe-yellow seal on the curtain. Adults go on to the
/// long-press gate from there.
class _SettingsSeal extends StatelessWidget {
  const _SettingsSeal({required this.tooltip, required this.onPressed});
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.hoe,
      shape: CircleBorder(side: BorderSide(color: t.printInk, width: 3)),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        key: const Key('open-settings'),
        tooltip: tooltip,
        iconSize: 30,
        color: t.printInk,
        constraints: BoxConstraints.tightFor(
          width: t.childTouch,
          height: t.childTouch,
        ),
        icon: const Icon(Icons.settings),
        onPressed: onPressed,
      ),
    );
  }
}

/// Lifts its child once along a hop curve each time [hop] runs.
class _Hop extends StatelessWidget {
  const _Hop({required this.hop, required this.lift, required this.child});
  final Animation<double> hop;
  final double lift;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: hop,
      child: child,
      builder: (context, child) {
        final v = hop.value;
        final y = v == 0 || v == 1 ? 0.0 : math.sin(v * math.pi * 2).abs();
        return Transform.translate(offset: Offset(0, -y * lift), child: child);
      },
    );
  }
}

/// The arrow that bounces over the musician Melobi asks the child to help.
class _NextPointer extends StatefulWidget {
  const _NextPointer({required this.feet, required this.height});
  final Offset feet;
  final double height;

  @override
  State<_NextPointer> createState() => _NextPointerState();
}

class _NextPointerState extends State<_NextPointer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    const d = 46.0;
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
      left: widget.feet.dx - d / 2,
      top: widget.feet.dy - widget.height - d - 4,
      width: d,
      height: d,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, -10 * Curves.easeInOut.transform(_c.value)),
            child: child,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: t.sonRed,
              shape: BoxShape.circle,
              border: Border.all(color: t.white, width: 3),
              boxShadow: [
                BoxShadow(
                  color: t.printInk.withValues(alpha: 0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(Icons.arrow_downward_rounded, color: t.white, size: 28),
          ),
        ),
      ),
    );
  }
}
