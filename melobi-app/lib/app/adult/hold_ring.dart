import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Wraps [child]; it must be held for [duration] and a ring fills while held.
class HoldRing extends StatefulWidget {
  const HoldRing({
    super.key,
    required this.onCompleted,
    required this.child,
    this.duration = const Duration(seconds: 3),
    this.size = 96,
  });

  final VoidCallback onCompleted;
  final Widget child;
  final Duration duration;
  final double size;

  @override
  State<HoldRing> createState() => _HoldRingState();
}

class _HoldRingState extends State<HoldRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) {
            widget.onCompleted();
            _c.value = 0;
          }
        });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _cancel() {
    if (_c.status != AnimationStatus.completed) _c.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Listener(
      onPointerDown: (_) => _c.forward(),
      onPointerUp: (_) => _cancel(),
      onPointerCancel: (_) => _cancel(),
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: _c,
              builder: (_, _) => SizedBox.expand(
                child: CircularProgressIndicator(
                  key: const Key('hold-ring'),
                  value: _c.value,
                  strokeWidth: 8,
                  color: t.turmeric,
                  backgroundColor: t.ink.withValues(alpha: 0.12),
                ),
              ),
            ),
            widget.child,
          ],
        ),
      ),
    );
  }
}
