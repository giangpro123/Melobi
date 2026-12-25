import 'package:flutter/widgets.dart';

/// Melobi, the smiling music-note mascot from the logo, with a slow idle
/// bob. Static when reduced motion is on.
///
/// By default Melobi is a die-cut sticker showing a [MascotMood] (from the
/// expression sheet in `art/brand`). With [color] it is instead the plain
/// note shape from the logo, tinted that colour (white on the coral splash).
enum MascotMood {
  happy, tired, surprised, sad, proud, calm, dizzy, love, angry, cheer,
  sleepy, shy,
}

class MascotFigure extends StatefulWidget {
  const MascotFigure({
    super.key,
    this.height = 120,
    this.color,
    this.mood = MascotMood.happy,
  });

  final double height;

  /// Plain tinted note shape instead of a mood sticker.
  final Color? color;

  final MascotMood mood;

  @override
  State<MascotFigure> createState() => _MascotFigureState();
}

class _MascotFigureState extends State<MascotFigure>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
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
    final tint = widget.color;
    final Widget image = tint != null
        ? Image.asset(
            'assets/art/mascot.webp',
            height: widget.height,
            filterQuality: FilterQuality.medium,
            color: tint,
            colorBlendMode: BlendMode.srcIn,
            semanticLabel: 'Melobi',
          )
        : AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            child: Image.asset(
              'assets/art/mascot_${widget.mood.name}.webp',
              key: ValueKey(widget.mood),
              height: widget.height,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              semanticLabel: 'Melobi',
            ),
          );
    return AnimatedBuilder(
      animation: _c,
      child: image,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..translateByDouble(0, -widget.height * 0.05 * t, 0, 1)
            ..scaleByDouble(1 - 0.02 * t, 1 + 0.03 * t, 1, 1),
          child: child,
        );
      },
    );
  }
}
