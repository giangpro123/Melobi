import 'package:flutter_test/flutter_test.dart';
import 'package:melobi/ui/character/character_motion.dart';

void main() {
  test('idle is calm: no bob, no squash', () {
    final m = CharacterMotion();
    final f = m.frame(1.0);
    expect(f.bob, 0);
    expect(f.squash, 0);
    expect(f.pose, CharacterPose.rest);
    expect(f.breathe.abs(), lessThanOrEqualTo(1));
  });

  test('note goes strike, follow-through, rest', () {
    final m = CharacterMotion(bpm: 100)..onNote(2.0);
    expect(m.poseAt(2.02), CharacterPose.strike);
    expect(m.poseAt(2.15), CharacterPose.followThrough);
    expect(m.poseAt(2.40), CharacterPose.rest);
    expect(m.noteActive(2.1), isTrue);
    expect(m.noteActive(3.0), isFalse);
  });

  test('note squashes at first', () {
    final m = CharacterMotion()..onNote(0);
    expect(m.frame(0.01).squash, greaterThan(0.5));
  });

  test('faster tempo shortens the reaction', () {
    final slow = CharacterMotion(bpm: 80)..onNote(0);
    final fast = CharacterMotion(bpm: 160)..onNote(0);
    expect(slow.poseAt(0.15), CharacterPose.followThrough);
    expect(fast.poseAt(0.15), CharacterPose.followThrough);
    expect(slow.poseAt(0.35), CharacterPose.rest);
    expect(fast.poseAt(0.22), CharacterPose.rest);
  });

  test('beat bob follows steps and fades after they stop', () {
    final m = CharacterMotion(bpm: 120); // 125 ms per step
    m.onStep(2, 1.0); // middle of a beat
    expect(m.frame(1.0 + m.stepSeconds / 2).bob, greaterThan(0.5));
    expect(m.frame(5.0).bob, 0);
  });

  test('steps at beat starts squash a little', () {
    final m = CharacterMotion(bpm: 120)..onStep(4, 1.0);
    expect(m.frame(1.0).squash, greaterThan(0.1));
  });
}
