import 'package:flutter/widgets.dart';

/// Mai, the yellow music-note mascot, with a slow idle bob. Static when
/// reduced motion is on.
class MascotFigure extends StatefulWidget {
  const MascotFigure({super.key, this.height = 120});

  final double height;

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
    final image = Image.asset(
      'assets/art/mascot.webp',
      height: widget.height,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Mai',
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
