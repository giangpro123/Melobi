import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';

/// A round printed seal with one icon: back, card, listen.
class SealButton extends StatelessWidget {
  const SealButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: color,
      shape: CircleBorder(side: BorderSide(color: t.printInk, width: 3)),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: tooltip,
        iconSize: 32,
        color: t.paper,
        constraints:
            BoxConstraints.tightFor(width: t.childTouch, height: t.childTouch),
        icon: Icon(icon),
        onPressed: onPressed,
      ),
    );
  }
}

/// The instrument's name in a carved paper cartouche.
class NameCartouche extends StatelessWidget {
  const NameCartouche({super.key, required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.paper,
        border: Border.all(color: t.printInk, width: 3),
        borderRadius: BorderRadius.circular(t.radiusSm),
        boxShadow: [BoxShadow(color: t.printInk.withValues(alpha: 0.18), offset: const Offset(0, 4), blurRadius: 8)],
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: t.spaceLg, vertical: 2),
        child: Semantics(
          header: true,
          child: Text(
            name,
            style: TextStyle(
              fontFamily: MelobiTokens.displayFont,
              fontVariations: MelobiTokens.displayWeight(800),
              fontSize: t.textTitle,
              height: 1.3,
              color: t.printInk,
            ),
          ),
        ),
      ),
    );
  }
}

