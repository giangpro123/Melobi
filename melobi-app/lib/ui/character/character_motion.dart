import 'dart:math' as math;

/// Which of the three framed images to show.
enum CharacterPose { rest, strike, followThrough }

/// One frame of warp parameters. All values are unitless; the painter turns
/// them into pixels relative to the character's size.
class CharacterFrame {
  const CharacterFrame({
    this.bob = 0,
    this.squash = 0,
    this.lean = 0,
    this.breathe = 0,
    this.sway = 0,
    this.pose = CharacterPose.rest,
  });

  /// 0..1 hop height, driven by the band beat.
  final double bob;

  /// Positive squashes (shorter, wider), negative stretches. Beat + note.
  final double squash;

  /// Sideways flick of the upper body after a note, about -1..1.
  final double lean;

  /// -1..1 slow breathing.
  final double breathe;

  /// -1..1 slow idle sway.
  final double sway;

  final CharacterPose pose;

  static const CharacterFrame still = CharacterFrame();
}

/// Pure timing model for a character: no Flutter, no allocation beyond the
/// returned frame. Feed it steps (16ths, 0..31) and notes, ask for a frame.
class CharacterMotion {
  CharacterMotion({this.bpm = 100});

  double bpm;

  int _lastStep = 0;
  double? _lastStepTime;
  double? _noteTime;

  /// Seconds per 16th step.
  double get stepSeconds => 15 / bpm.clamp(40, 240);

  /// Notes at faster tempos play out faster (1.0 at 100 bpm).
  double get _speed => (bpm / 100).clamp(0.75, 1.6);

  void onStep(int step, double t) {
    _lastStep = step;
    _lastStepTime = t;
  }

  void onNote(double t) => _noteTime = t;

  /// True while an animation (note reaction) is still running.
  bool noteActive(double t) {
    final n = _noteTime;
    return n != null && (t - n) * _speed < _noteLength;
  }

  static const double _noteLength = 0.6;
  static const double _strikeEnd = 0.10;
  static const double _followEnd = 0.26;

  CharacterPose poseAt(double t) {
    final n = _noteTime;
    if (n == null) return CharacterPose.rest;
    final a = (t - n) * _speed;
    if (a < 0) return CharacterPose.rest;
    if (a < _strikeEnd) return CharacterPose.strike;
    if (a < _followEnd) return CharacterPose.followThrough;
    return CharacterPose.rest;
  }

  CharacterFrame frame(double t) {
    // Idle: slow breathing and sway, always on.
    final breathe = math.sin(2 * math.pi * t / 3.2);
    final sway = math.sin(2 * math.pi * t / 4.7 + 1.3);

    // Beat bob: only while steps are arriving, fades out after they stop.
    var bob = 0.0;
    var squash = 0.0;
    final st = _lastStepTime;
    if (st != null) {
      final age = t - st;
      final fade = ((stepSeconds * 4 + 0.4 - age) / 0.4).clamp(0.0, 1.0);
      if (fade > 0) {
        // Hop once a bar: up and down during beat 1, still for beats 2-4.
        final sub = (age / stepSeconds).clamp(0.0, 1.0);
        final inBar = _lastStep % 16;
        if (inBar < 4) {
          final phase = (inBar + sub) / 4; // 0..1 across beat 1
          bob = fade * math.sin(math.pi * phase);
          squash += fade * 0.25 * math.exp(-phase * 10);
        }
      }
    }

    // Note reaction: a damped spring, squash then a small stretch.
    var lean = 0.0;
    final n = _noteTime;
    if (n != null) {
      final a = (t - n) * _speed;
      if (a >= 0 && a < _noteLength) {
        final fade = 1 - a / _noteLength;
        squash += math.exp(-14 * a) * fade;
        lean = math.exp(-10 * a) * math.sin(math.min(a * 18, math.pi));
      }
    }

    return CharacterFrame(
      bob: bob,
      squash: squash,
      lean: lean,
      breathe: breathe,
      sway: sway,
      pose: poseAt(t),
    );
  }
}
