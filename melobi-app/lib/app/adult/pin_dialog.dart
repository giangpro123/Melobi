import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../settings/settings_scope.dart';
import '../settings/settings_store.dart';
import '../theme/tokens.dart';

/// Asks for the PIN (or creates one on first use). Resolves true on success.
Future<bool> showPinGate(
  BuildContext context, {
  bool forceCreate = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => PinDialog(forceCreate: forceCreate),
  );
  return ok ?? false;
}

enum _Step { enter, create, confirm }

class PinDialog extends StatefulWidget {
  const PinDialog({super.key, this.forceCreate = false});

  /// Set a new PIN even if one exists (used by "change PIN" after unlock).
  final bool forceCreate;

  @override
  State<PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<PinDialog> {
  String _pin = '';
  String _first = '';
  String? _error;
  _Step? _step;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final store = SettingsScope.of(context);
    final t = context.tokens;
    _step ??= (widget.forceCreate || !store.hasPin)
        ? _Step.create
        : _Step.enter;
    final title = switch (_step!) {
      _Step.enter => l.pinEnter,
      _Step.create => l.pinCreate,
      _Step.confirm => l.pinConfirm,
    };

    void press(String d) {
      if (_pin.length >= 4) return;
      setState(() {
        _pin += d;
        _error = null;
      });
      if (_pin.length == 4) _submit(store, l);
    }

    return AlertDialog(
      scrollable: true,
      title: Text(title, textAlign: TextAlign.center),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    key: Key('pin-dot-$i'),
                    margin: EdgeInsets.all(t.spaceSm),
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _pin.length ? t.ink : Colors.transparent,
                      border: Border.all(color: t.ink, width: 2),
                    ),
                  ),
              ],
            ),
            SizedBox(
              height: 28,
              child: Text(
                _error ?? '',
                key: const Key('pin-error'),
                style: const TextStyle(color: Color(0xFFC8321F)),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: t.spaceSm,
              runSpacing: t.spaceSm,
              children: [
                for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
                  _key(d, () => press(d), Key('pin-key-$d')),
                _key('', null, null),
                _key('0', () => press('0'), const Key('pin-key-0')),
                _key('⌫', () {
                  if (_pin.isNotEmpty) {
                    setState(() => _pin = _pin.substring(0, _pin.length - 1));
                  }
                }, const Key('pin-key-del')),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l.close),
        ),
      ],
    );
  }

  Widget _key(String label, VoidCallback? onTap, Key? key) {
    return SizedBox(
      width: 80,
      height: 56, // compact so the pad fits a landscape phone
      child: label.isEmpty
          ? null
          : OutlinedButton(
              key: key,
              onPressed: onTap,
              child: Text(label, style: const TextStyle(fontSize: 24)),
            ),
    );
  }

  Future<void> _submit(SettingsStore store, AppLocalizations l) async {
    final entered = _pin;
    switch (_step!) {
      case _Step.enter:
        if (store.verifyPin(entered)) {
          Navigator.pop(context, true);
        } else {
          setState(() {
            _pin = '';
            _error = l.pinWrong;
          });
        }
      case _Step.create:
        setState(() {
          _first = entered;
          _pin = '';
          _step = _Step.confirm;
        });
      case _Step.confirm:
        if (entered == _first) {
          await store.setPin(entered);
          if (mounted) Navigator.pop(context, true);
        } else {
          setState(() {
            _pin = '';
            _first = '';
            _step = _Step.create;
            _error = l.pinMismatch;
          });
        }
    }
  }
}
