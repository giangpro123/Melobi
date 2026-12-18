import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';
import '../../core/backend.dart';

/// What a stage player plays, shown as its real rhythm: a printed strip of
/// the loop's two bars (16 eighth-note cells), a filled bead where a note
/// falls. While the band plays, the cell under the playhead lights up, so a
/// child sees the beat move. Touch the strip to give the player its other
/// pattern; the beads change to the new rhythm.
class PatternStrip extends StatefulWidget {
  const PatternStrip({
    super.key,
    required this.id,
    required this.pattern,
    required this.steps,
    required this.label,
    required this.value,
    required this.onPressed,
  });

  final InstrumentId id;

  /// 32 sixteenth steps of the loop now selected; true where a note falls.
  final List<bool> pattern;

  /// The band's 16th steps (0..31) while it plays; null when stopped.
  final Stream<int>? steps;

  final String label, value;
  final VoidCallback onPressed;

  @override
  State<PatternStrip> createState() => _PatternStripState();
}

class _PatternStripState extends State<PatternStrip>
    with SingleTickerProviderStateMixin {
  int? _step;
  StreamSubscription<int>? _sub;
  bool _down = false;
  late final AnimationController _swap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(PatternStrip old) {
    super.didUpdateWidget(old);
    if (old.steps != widget.steps) _listen();
    if (!_same(old.pattern, widget.pattern) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _swap.forward(from: 0);
    }
  }

  static bool _same(List<bool> a, List<bool> b) {
    for (var i = 0; i < 32; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _listen() {
    _sub?.cancel();
    _step = null;
    _sub = widget.steps?.listen((s) {
      if (mounted) setState(() => _step = s);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _swap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: widget.label,
      value: widget.value,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _down ? 0.94 : 1,
          duration: const Duration(milliseconds: 90),
          child: Center(
            child: AspectRatio(
              aspectRatio: 4.2,
              child: AnimatedBuilder(
                animation: _swap,
                builder: (context, _) => CustomPaint(
                  painter: _StripPainter(
                    tokens: t,
                    field: MelobiTokens.fields[widget.id]!,
                    pattern: widget.pattern,
                    step: _step,
                    swap: _swap.isAnimating ? _swap.value : 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter({
    required this.tokens,
    required this.field,
    required this.pattern,
    required this.step,
    required this.swap,
  });

  final MelobiTokens tokens;
  final Color field;
  final List<bool> pattern;
  final int? step;
  final double swap; // 0..1 while the beads drop in after a change

  @override
  void paint(Canvas canvas, Size size) {
    final ink = tokens.printInk;
    final r = size.height / 2;
    final body = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(r));
    canvas.drawRRect(
        body.shift(const Offset(0, 3)),
        Paint()..color = tokens.printInk.withValues(alpha: 0.16));
    canvas.drawRRect(body, Paint()..color = tokens.paper);
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = ink,
    );

    const cells = 16;
    final pad = r * 0.7;
    final w = (size.width - pad * 2) / cells;
    final cy = size.height / 2;
    // Bar line between the two bars.
    canvas.drawLine(
      Offset(pad + w * 8, size.height * 0.22),
      Offset(pad + w * 8, size.height * 0.78),
      Paint()
        ..strokeWidth = 1.5
        ..color = ink.withValues(alpha: 0.5),
    );
    final now = step == null ? null : step! ~/ 2;
    for (var c = 0; c < cells; c++) {
      final x = pad + w * (c + 0.5);
      final on = pattern[c * 2] || pattern[c * 2 + 1];
      if (c == now) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset(x, cy), width: w * 0.95, height: size.height * 0.72),
            Radius.circular(w * 0.3),
          ),
          Paint()..color = tokens.hoe,
        );
      }
      if (on) {
        // Beads drop in one after another when the pattern changes.
        final k = ((swap * 1.6) - c / cells * 0.6).clamp(0.0, 1.0);
        final rad = math.min(w * 0.36, size.height * 0.26) *
            Curves.easeOutBack.transform(k);
        if (rad <= 0) continue;
        canvas.drawCircle(Offset(x, cy), rad, Paint()..color = field);
        canvas.drawCircle(
          Offset(x, cy),
          rad,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = ink,
        );
      } else {
        canvas.drawCircle(
            Offset(x, cy), 1.6, Paint()..color = ink.withValues(alpha: 0.45));
      }
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.step != step || old.swap != swap || old.pattern != pattern;
}
