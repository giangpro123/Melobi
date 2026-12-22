import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui/stage/viet_pattern.dart';

import '../../core/backend.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/character/animated_character.dart';
import '../adaptive_scaffold.dart';
import '../backend/backend_controller.dart';
import '../routes.dart';
import '../settings/settings_scope.dart';
import '../theme/tokens.dart';

/// The band screen: six friends in a row, each a sticker card.
///
/// Tap a friend to play their instrument. "Tham gia" puts them in the band,
/// the A/B chip picks which tune they play. At the bottom: play the band and
/// the metronome. Everything technical lives in Cài đặt.
class StageScreen extends StatefulWidget {
  const StageScreen({super.key});

  @override
  State<StageScreen> createState() => _StageScreenState();
}

class _StageScreenState extends State<StageScreen> {
  final StreamController<int> _steps = StreamController<int>.broadcast();
  final Map<InstrumentId, CharacterController> _chars = {
    for (final id in InstrumentId.values) id: CharacterController(),
  };
  MelobiBackend? _listening;
  StreamSubscription<BackendEvent>? _events;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final backend = BackendScope.maybeOf(context)?.backend;
    if (!identical(backend, _listening)) {
      _events?.cancel();
      _listening = backend;
      _events = backend?.events.listen((e) {
        switch (e) {
          case StepEvent(:final step):
            _steps.add(step);
          case NoteEvent(:final instrument, :final velocity) when velocity > 0:
            _chars[instrument]!.note();
          default:
        }
      });
    }
  }

  @override
  void dispose() {
    _events?.cancel();
    _steps.close();
    for (final c in _chars.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final c = BackendScope.maybeOf(context);
    final tempo = SettingsScope.of(context).tempo.toDouble();
    final playing = c?.playing ?? false;
    final stage = c?.onStage ?? const <InstrumentId>{};
    return LandscapeLock(
      child: Material(
        color: t.paper,
        child: VietPattern(
          color: t.sonRed.withValues(alpha: 0.11),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Column(
                children: [
                  // Title and settings.
                  SizedBox(
                    height: 52,
                    child: Row(
                      children: [
                        Image.asset(
                          'assets/art/logo.webp',
                          height: 48,
                          semanticLabel: 'Melobi',
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            l.appSubtitle,
                            overflow: TextOverflow.ellipsis,
                            style: _font(18, 600, t.sonRed),
                          ),
                        ),
                        const Spacer(),
                        KidButton(
                          key: const Key('open-settings'),
                          icon: Icons.settings_rounded,
                          label: l.settings,
                          color: Colors.white,
                          textColor: t.printInk,
                          onPressed: () =>
                              Navigator.pushNamed(context, Routes.settings),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  // The band.
                  Expanded(
                    child: Row(
                      children: [
                        for (final id in _bandOrder)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              child: _FriendCard(
                                id: id,
                                joined: stage.contains(id),
                                source: c?.sourceOf(id) ?? LoopSource.a,
                                steps: playing && stage.contains(id)
                                    ? _steps.stream
                                    : null,
                                controller: _chars[id]!,
                                tempo: tempo,
                                onOpen: () => Navigator.pushNamed(
                                  context,
                                  Routes.instrument(id),
                                ),
                                onJoin: () =>
                                    c?.setOnStage(id, !stage.contains(id)),
                                onSource: () => c?.cycleSource(id),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Play band and metronome.
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      KidButton(
                        key: const Key('band-toggle'),
                        big: true,
                        icon: playing
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded,
                        label: playing ? l.stopBand : l.playBand,
                        color: playing
                            ? const Color(0xFFBFE8CB)
                            : const Color(0xFFFFD6CC),
                        textColor: playing
                            ? const Color(0xFF1E6B3A)
                            : t.printInk,
                        onPressed: c == null
                            ? null
                            : () => c.setBandPlaying(!playing),
                      ),
                      const SizedBox(width: 16),
                      KidButton(
                        key: const Key('metronome-toggle'),
                        big: true,
                        icon: Icons.av_timer_rounded,
                        label: l.metronome,
                        color: (c?.metronome ?? false) ? t.hoe : Colors.white,
                        textColor: t.printInk,
                        onPressed: c == null
                            ? null
                            : () => c.setMetronome(!c.metronome),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Boy, girl, boy, girl… so cồng chiêng (boy) comes before trống cơm (girl).
const _bandOrder = [
  InstrumentId.bau,
  InstrumentId.tranh,
  InstrumentId.sao,
  InstrumentId.trung,
  InstrumentId.gong,
  InstrumentId.trong,
];

TextStyle _font(double size, double weight, Color color) => TextStyle(
  fontFamily: MelobiTokens.displayFont,
  fontVariations: MelobiTokens.displayWeight(weight),
  fontSize: size,
  height: 1.1,
  color: color,
);

/// One friend: sticker, name, Join and A/B.
class _FriendCard extends StatelessWidget {
  const _FriendCard({
    required this.id,
    required this.joined,
    required this.source,
    required this.steps,
    required this.controller,
    required this.tempo,
    required this.onOpen,
    required this.onJoin,
    required this.onSource,
  });

  final InstrumentId id;
  final bool joined;
  final LoopSource source;
  final Stream<int>? steps;
  final CharacterController controller;
  final double tempo;
  final VoidCallback onOpen, onJoin, onSource;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = AppLocalizations.of(context);
    final field = t.fieldOf(id);
    final srcLabel = switch (source) {
      LoopSource.a => 'A',
      LoopSource.b => 'B',
      LoopSource.mine => '',
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: joined ? field : t.printInk.withValues(alpha: 0.12),
          width: joined ? 5 : 3,
        ),
        boxShadow: [
          BoxShadow(
            color: (joined ? field : t.printInk).withValues(alpha: 0.22),
            blurRadius: joined ? 16 : 6,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
      child: Column(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: instrumentNames[id],
              child: GestureDetector(
                key: Key('open-${id.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: onOpen,
                child: SizedBox.expand(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: joined ? 1 : 0.6,
                    child: AnimatedCharacter(
                      id: id.name,
                      steps: steps,
                      controller: controller,
                      bpm: tempo,
                    ),
                  ),
                ),
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              instrumentNames[id]!,
              style: _font(20, 800, t.printInk),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _Pill(
                  key: Key('join-${id.name}'),
                  semantics: joined ? l.joined : l.join,
                  label: '',
                  icon: joined ? Icons.check_rounded : Icons.add_rounded,
                  color: joined ? t.leaf : t.paper,
                  textColor: joined ? Colors.white : t.printInk,
                  onTap: onJoin,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 46,
                child: _Pill(
                  key: Key('source-${id.name}'),
                  label: srcLabel,
                  icon: source == LoopSource.mine ? Icons.star_rounded : null,
                  color: t.hoe,
                  textColor: t.printInk,
                  glow: true,
                  onTap: onSource,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.label,
    required this.color,
    required this.textColor,
    required this.onTap,
    this.icon,
    this.glow = false,
    this.semantics,
  });

  final String? semantics;
  final String label;
  final IconData? icon;
  final Color color, textColor;
  final bool glow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: semantics,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 44,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: t.printInk.withValues(alpha: 0.25),
            width: 2,
          ),
          boxShadow: glow
              ? [BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: 10)]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null)
                        Icon(
                          icon,
                          size: label.isEmpty ? 30 : 20,
                          color: textColor,
                        ),
                      if (icon != null && label.isNotEmpty)
                        const SizedBox(width: 2),
                      if (label.isNotEmpty)
                        Text(label, style: _font(17, 800, textColor)),
                    ],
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

/// A big round, chunky button used across the app.
class KidButton extends StatelessWidget {
  const KidButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
    this.textColor = Colors.white,
    this.big = false,
  });

  final IconData icon;
  final String label;
  final Color color, textColor;
  final bool big;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final h = big ? 62.0 : 46.0;
    return Semantics(
      button: true,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: h,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(h / 2),
          border: Border.all(
            color: t.printInk.withValues(alpha: 0.2),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: t.printInk.withValues(alpha: 0.25),
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(h / 2),
            onTap: onPressed,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: big ? 26 : 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: textColor, size: big ? 34 : 26),
                  const SizedBox(width: 8),
                  Text(label, style: _font(big ? 24 : 19, 800, textColor)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
