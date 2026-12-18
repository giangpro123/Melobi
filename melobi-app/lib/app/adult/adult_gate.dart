import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../routes.dart';
import '../theme/tokens.dart';
import 'hold_ring.dart';
import 'pin_dialog.dart';

/// The Adult Mode entry: hold 3 s (ring fills), then PIN, then the screen.
class AdultGate extends StatelessWidget {
  const AdultGate({super.key, this.holdDuration = const Duration(seconds: 3)});
  final Duration holdDuration;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        HoldRing(
          duration: holdDuration,
          onCompleted: () async {
            final nav = Navigator.of(context);
            final ok = await showPinGate(context);
            if (ok) nav.pushNamed(Routes.adult);
          },
          child: Icon(Icons.lock_outline, size: 36, color: t.ink),
        ),
        SizedBox(height: t.spaceSm),
        Text(l.adultMode, style: Theme.of(context).textTheme.titleMedium),
        Text(l.adultHoldHint),
      ],
    );
  }
}
