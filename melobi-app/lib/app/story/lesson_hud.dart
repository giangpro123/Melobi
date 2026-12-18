import 'package:flutter/material.dart';

import '../../core/audio/mascot_voice.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/character/mascot_figure.dart';
import '../../ui/stage/speech_bubble.dart';
import '../settings/settings_scope.dart';
import '../theme/tokens.dart';
import 'lesson_run.dart';

/// The text of one of Melobi's lines (its l10n key is also its voice key).
String melobiLine(AppLocalizations l, String key) => switch (key) {
  'lessonStart' => l.lessonStart,
  'lessonGood' => l.lessonGood,
  'lessonOops' => l.lessonOops,
  'lessonInTimeOffer' => l.lessonInTimeOffer,
  'lessonInTimeStart' => l.lessonInTimeStart,
  'lessonDone' => l.lessonDone,
  'storyStart' => l.storyStart,
  'storyHelpBau' => l.storyHelpBau,
  'storyHelpTranh' => l.storyHelpTranh,
  'storyHelpSao' => l.storyHelpSao,
  'storyHelpTrung' => l.storyHelpTrung,
  'storyHelpTrong' => l.storyHelpTrong,
  'storyHelpGong' => l.storyHelpGong,
  'storyReplay' => l.storyReplay,
  'storyConcert' => l.storyConcert,
  'storyFreePlay' => l.storyFreePlay,
  'storyWait' => l.storyWait,
  _ => '',
};

/// Melobi on the instrument screen during a lesson: its mood, what it says
/// (aloud too), the beads of the segment filling up, and the stars panel at
/// the end of each round.
class LessonHud extends StatefulWidget {
  const LessonHud({
    super.key,
    required this.run,
    required this.melobiHeight,
    required this.onFinished,
  });

  final LessonRun run;
  final double melobiHeight;

  /// The lesson is over: go back to the stage with the stars.
  final void Function(int stars) onFinished;

  @override
  State<LessonHud> createState() => _LessonHudState();
}

class _LessonHudState extends State<LessonHud> {
  int _spoken = -1;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    widget.run.addListener(_changed);
  }

  @override
  void dispose() {
    widget.run.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final r = widget.run;
    if (r.lineSerial != _spoken && r.line != null) {
      _spoken = r.lineSerial;
      MascotVoice.instance?.say(SettingsScope.of(context).language, r.line!);
    }
    // Done: a moment to see the stars, then back to the stage by itself.
    if (r.phase == LessonPhase.done && !_leaving) {
      _leaving = true;
      Future.delayed(const Duration(milliseconds: 3200), () {
        if (mounted) widget.onFinished(r.stars);
      });
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.run;
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final text = r.line == null ? null : melobiLine(l, r.line!);
    final panel =
        r.phase == LessonPhase.offerInTime || r.phase == LessonPhase.done;
    return Stack(
      children: [
        // Melobi top right, its bubble to the left.
        Positioned(
          top: 4,
          right: 28,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (text != null && text.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: widget.melobiHeight * 0.18),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Semantics(
                        key: ValueKey(r.lineSerial),
                        liveRegion: true,
                        child: SpeechBubble(text: text),
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 4),
              MascotFigure(
                key: const Key('lesson-melobi'),
                height: widget.melobiHeight,
                mood: r.mood,
              ),
            ],
          ),
        ),
        // Beads: how much of the segment is played.
        Positioned(
          top: 12,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: _Beads(
                count: r.segment.length,
                filled: (r.progress * r.segment.length).round(),
                colour: t.sonRed,
              ),
            ),
          ),
        ),
        if (panel)
          Positioned.fill(
            child: ColoredBox(
              color: t.printInk.withValues(alpha: 0.25),
              child: Center(
                child: _StarsPanel(
                  stars: r.phase == LessonPhase.done
                      ? r.stars
                      : (r.followStars ?? 1),
                  offer: r.phase == LessonPhase.offerInTime,
                  onInTime: r.playInTime,
                  onStage: () {
                    r.finish();
                  },
                  inTimeLabel: l.lessonPlayInTime,
                  stageLabel: l.lessonSkipInTime,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Beads extends StatelessWidget {
  const _Beads({
    required this.count,
    required this.filled,
    required this.colour,
  });
  final int count, filled;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: t.printInk.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < filled ? colour : t.paper,
                  border: Border.all(
                    color: t.printInk.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StarsPanel extends StatelessWidget {
  const _StarsPanel({
    required this.stars,
    required this.offer,
    required this.onInTime,
    required this.onStage,
    required this.inTimeLabel,
    required this.stageLabel,
  });

  final int stars;
  final bool offer;
  final VoidCallback onInTime, onStage;
  final String inTimeLabel, stageLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget button(
      String label,
      IconData icon,
      Color c,
      VoidCallback f,
      Key k,
    ) => Material(
      color: c,
      shape: StadiumBorder(side: BorderSide(color: t.white, width: 3)),
      elevation: 2,
      child: InkWell(
        key: k,
        customBorder: const StadiumBorder(),
        onTap: f,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: t.childTouch),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 22, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: t.white, size: 30),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: MelobiTokens.displayFont,
                    fontVariations: MelobiTokens.displayWeight(800),
                    fontSize: 22,
                    color: t.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.white,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: t.printInk.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 20, 28, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: '$stars / 3',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++)
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: Duration(milliseconds: 350 + 220 * i),
                      curve: Curves.easeOutBack,
                      builder: (context, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: Icon(
                        Icons.star_rounded,
                        size: i == 1 ? 84 : 66,
                        color: i < stars ? t.hoe : t.paper,
                        shadows: [
                          Shadow(
                            color: t.printInk.withValues(alpha: 0.25),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (offer) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  button(
                    inTimeLabel,
                    Icons.music_note_rounded,
                    t.sonRed,
                    onInTime,
                    const Key('lesson-in-time'),
                  ),
                  button(
                    stageLabel,
                    Icons.arrow_upward_rounded,
                    t.leaf,
                    onStage,
                    const Key('lesson-to-stage'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
