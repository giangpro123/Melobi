import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';

/// A paper speech bubble with a carved outline and an off-register red block
/// behind it. Its tail points down to the speaker, at the bottom right
/// ([tailRight]) or bottom left.
class SpeechBubble extends StatelessWidget {
  const SpeechBubble({super.key, required this.text, this.tailRight = true});
  final String text;
  final bool tailRight;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return CustomPaint(
      painter: _BubblePainter(t, tailRight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 26),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: MelobiTokens.displayFont,
            fontVariations: MelobiTokens.displayWeight(700),
            fontSize: 22,
            height: 1.2,
            color: t.printInk,
          ),
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter(this.t, this.tailRight);
  final MelobiTokens t;
  final bool tailRight;

  Path _shape(Size s) {
    const tail = 16.0;
    final body = RRect.fromLTRBR(
        0, 0, s.width, s.height - tail, const Radius.circular(20));
    double x(double fromRight) => tailRight ? s.width - fromRight : fromRight;
    final tip = Path()
      ..moveTo(x(54), s.height - tail - 2)
      ..lineTo(x(18), s.height)
      ..lineTo(x(26), s.height - tail - 2)
      ..close();
    return Path.combine(PathOperation.union, Path()..addRRect(body), tip);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _shape(size);
    canvas.drawPath(path.shift(const Offset(5, 5)), Paint()..color = t.sonRed);
    canvas.drawPath(path, Paint()..color = t.paper);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = t.printInk,
    );
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.tailRight != tailRight;
}
