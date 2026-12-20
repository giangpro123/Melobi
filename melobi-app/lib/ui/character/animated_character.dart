import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'character_motion.dart';
import 'character_painter.dart';
import 'character_sprites.dart';

/// Lets code outside the widget tree trigger a note reaction.
class CharacterController {
  final StreamController<void> _notes = StreamController<void>.broadcast(
    sync: true,
  );

  Stream<void> get notes => _notes.stream;

  /// The character plays a note: squash, strike pose, follow-through, rest.
  void note() => _notes.add(null);

  void dispose() => _notes.close();
}

/// A chibi player that bobs to the band, breathes and sways when idle, and
/// squashes and swaps pose on each note.
///
/// Inputs: [steps] (16th steps 0..31 from the clock), [notes] and/or a
/// [controller] for note events, and [bpm] so timing follows the tempo.
/// With reduced motion (`MediaQuery.disableAnimations`) nothing is warped and
/// no ticker runs: only the pose swap remains.
class AnimatedCharacter extends StatefulWidget {
  const AnimatedCharacter({
    super.key,
    required this.id,
    this.steps,
    this.notes,
    this.controller,
    this.bpm = 100,
    this.sprites,
  });

  /// One of bau, tranh, sao, trung, trong, gong.
  final String id;
  final Stream<int>? steps;
  final Stream<void>? notes;
  final CharacterController? controller;
  final double bpm;

  /// Pre-decoded images (tests, previews). Loaded from assets when null.
  final CharacterSprites? sprites;

  @override
  State<AnimatedCharacter> createState() => AnimatedCharacterState();
}

class AnimatedCharacterState extends State<AnimatedCharacter>
    with SingleTickerProviderStateMixin {
  final CharacterMotion _motion = CharacterMotion();
  final ValueNotifier<int> _repaint = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _now = Duration.zero;
  CharacterSprites? _sprites;
  CharacterPainter? _painter;
  bool _reduced = false;
  StreamSubscription<int>? _stepSub;
  StreamSubscription<void>? _noteSub;
  StreamSubscription<void>? _ctlSub;

  // Reduced-motion pose swap (no ticker).
  CharacterPose _staticPose = CharacterPose.rest;
  Timer? _poseTimer1;
  Timer? _poseTimer2;

  double get _t => _now.inMicroseconds / 1e6;

  /// Current pose, for tests.
  CharacterPose get debugPose => _reduced ? _staticPose : _motion.poseAt(_t);

  bool get debugTickerActive => _ticker.isActive;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _motion.bpm = widget.bpm;
    _subscribe();
    _loadSprites();
  }

  void _loadSprites() {
    final given = widget.sprites;
    if (given != null) {
      _sprites = given;
      return;
    }
    CharacterSprites.load(widget.id).then((s) {
      if (!mounted) return;
      setState(() => _sprites = s);
    });
  }

  void _subscribe() {
    _stepSub = widget.steps?.listen((s) => _motion.onStep(s, _t));
    _noteSub = widget.notes?.listen((_) => _onNote());
    _ctlSub = widget.controller?.notes.listen((_) => _onNote());
  }

  void _unsubscribe() {
    _stepSub?.cancel();
    _noteSub?.cancel();
    _ctlSub?.cancel();
    _stepSub = _noteSub = _ctlSub = null;
  }

  void _onNote() {
    if (_reduced) {
      _poseTimer1?.cancel();
      _poseTimer2?.cancel();
      _setStatic(CharacterPose.strike);
      _poseTimer1 = Timer(
        const Duration(milliseconds: 100),
        () => _setStatic(CharacterPose.followThrough),
      );
      _poseTimer2 = Timer(
        const Duration(milliseconds: 260),
        () => _setStatic(CharacterPose.rest),
      );
    } else {
      _motion.onNote(_t);
    }
  }

  void _setStatic(CharacterPose p) {
    _staticPose = p;
    _repaint.value++;
  }

  void _onTick(Duration elapsed) {
    _now = elapsed;
    _repaint.value++;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced != _reduced) {
      _reduced = reduced;
      _painter?.dispose();
      _painter = null;
    }
    _syncTicker();
  }

  void _syncTicker() {
    if (_reduced) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(AnimatedCharacter oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion.bpm = widget.bpm;
    if (oldWidget.steps != widget.steps ||
        oldWidget.notes != widget.notes ||
        oldWidget.controller != widget.controller) {
      _unsubscribe();
      _subscribe();
    }
    if (oldWidget.id != widget.id || oldWidget.sprites != widget.sprites) {
      _sprites = null;
      _painter?.dispose();
      _painter = null;
      _loadSprites();
    }
  }

  @override
  void dispose() {
    _unsubscribe();
    _poseTimer1?.cancel();
    _poseTimer2?.cancel();
    _ticker.dispose();
    _repaint.dispose();
    _painter?.dispose();
    super.dispose();
  }

  CharacterFrame _frame() => _reduced
      ? CharacterFrame(pose: _staticPose)
      : _motion.frame(_t);

  @override
  Widget build(BuildContext context) {
    final sprites = _sprites;
    if (sprites == null) return const SizedBox.shrink();
    if (_painter == null || _painter!.sprites != sprites || _painter!.warp == _reduced) {
      _painter?.dispose();
      _painter = CharacterPainter(
        sprites: sprites,
        frameOf: _frame,
        repaint: _repaint,
        warp: !_reduced,
      );
    }
    return RepaintBoundary(
      child: AspectRatio(
        aspectRatio: sprites.aspect,
        child: CustomPaint(painter: _painter, isComplex: false),
      ),
    );
  }
}
