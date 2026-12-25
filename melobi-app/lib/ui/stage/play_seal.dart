import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';

/// The band's play button, drawn as a carved red seal printed on the paper.
///
/// The hòe-yellow block is printed slightly off register under the red one,
/// as in a real woodblock print. While the band plays, the ring of carved
/// petals turns slowly (not with reduced motion) and the triangle becomes a
/// square.
class PlaySeal extends StatefulWidget {
  const PlaySeal({
    super.key,
    required this.diameter,
    required this.playing,
    required this.onPressed,
    required this.label,
  });

  final double diameter;
  final bool playing;
  final VoidCallback onPressed;
  final String label;

  @override
  State<PlaySeal> createState() => _PlaySealState();
}

class _PlaySealState extends State<PlaySeal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  bool _down = false;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _sync();
  }

  @override
  void didUpdateWidget(PlaySeal old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.playing && !_reduced) {
      if (!_turn.isAnimating) _turn.repeat();
    } else {
      _turn.stop();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final d = widget.diameter;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onPressed(),
          ),
        },
        child: Builder(builder: (context) {
          final focused = Focus.of(context).hasFocus;
          return GestureDetector(
            onTapDown: (_) => setState(() => _down = true),
            onTapCancel: () => setState(() => _down = false),
            onTapUp: (_) => setState(() => _down = false),
            onTap: widget.onPressed,
            child: AnimatedScale(
              scale: _down ? 0.93 : 1,
              duration: const Duration(milliseconds: 90),
              curve: Curves.easeOut,
              child: SizedBox.square(
                dimension: d,
                child: AnimatedBuilder(
                  animation: _turn,
                  builder: (context, _) => CustomPaint(
                    painter: _SealPainter(
                      tokens: t,
                      playing: widget.playing,
                      turn: _turn.value,
                      focused: focused,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _SealPainter extends CustomPainter {
  _SealPainter({
    required this.tokens,
    required this.playing,
    required this.turn,
    required this.focused,
  });

  final MelobiTokens tokens;
  final bool playing;
  final double turn;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    final ink = tokens.printInk;
    final line = math.max(2.0, r * 0.035);

    // A soft shadow, like a sticker lifted off the page.
    canvas.drawShadow(
      Path()..addOval(Rect.fromCircle(center: c, radius: r * 0.95)),
      ink.withValues(alpha: 0.6),
      r * 0.06,
      false,
    );
    // White sticker rim with a ring of coloured beads.
    canvas.drawCircle(c, r * 0.95, Paint()..color = tokens.white);
    canvas.drawCircle(
      c,
      r * 0.95,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = line * 1.4
        ..color = ink,
    );
    final petal = Paint()..color = tokens.leaf;
    final petalLine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line * 0.7
      ..color = ink;
    const n = 12;
    for (var i = 0; i < n; i++) {
      final a = (i / n + turn) * 2 * math.pi;
      final p = c + Offset(math.cos(a), math.sin(a)) * r * 0.835;
      final rect = Rect.fromCenter(center: p, width: r * 0.13, height: r * 0.13);
      canvas.drawOval(rect, i.isEven ? (Paint()..color = tokens.hoe) : petal);
      canvas.drawOval(rect, petalLine);
    }
    // Red seal.
    canvas.drawCircle(c, r * 0.70, Paint()..color = tokens.sonRed);
    canvas.drawCircle(
      c,
      r * 0.70,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = line * 1.4
        ..color = ink,
    );
    canvas.drawCircle(
      c,
      r * 0.62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = line * 0.6
        ..color = tokens.paper.withValues(alpha: 0.7),
    );

    // Paper-coloured mark, carved out of the red.
    final mark = Path();
    if (playing) {
      mark.addRRect(RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: r * 0.52, height: r * 0.52),
        Radius.circular(r * 0.06),
      ));
    } else {
      final s = r * 0.36;
      mark
        ..moveTo(c.dx - s * 0.62, c.dy - s)
        ..lineTo(c.dx + s * 1.02, c.dy)
        ..lineTo(c.dx - s * 0.62, c.dy + s)
        ..close();
    }
    canvas.drawPath(mark, Paint()..color = tokens.paper);
    canvas.drawPath(
      mark,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = line
        ..color = ink,
    );

    if (focused) {
      canvas.drawCircle(
        c,
        r * 1.0,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = tokens.ink,
      );
    }
  }

  @override
  bool shouldRepaint(_SealPainter old) =>
      old.playing != playing || old.turn != turn || old.focused != focused;
}
