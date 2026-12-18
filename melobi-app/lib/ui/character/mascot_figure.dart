import 'package:flutter/widgets.dart';

/// Melobi, the smiling music-note mascot from the logo, with a slow idle
/// bob. Static when reduced motion is on.
///
/// The sprite is a white shape with the face cut out, tinted [color]: the
/// brand coral on light backgrounds (the default), white on coral.
class MascotFigure extends StatefulWidget {
  const MascotFigure({super.key, this.height = 120, this.color});

  final double height;

  /// Defaults to the brand coral.
  final Color? color;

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
      color: widget.color ?? const Color(0xFFFF8772),
      colorBlendMode: BlendMode.srcIn,
      semanticLabel: 'Melobi',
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
