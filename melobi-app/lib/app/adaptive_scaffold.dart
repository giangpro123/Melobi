import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Phone vs tablet by the shortest side (same rule for both orientations).
bool isTablet(BuildContext context) =>
    MediaQuery.sizeOf(context).shortestSide >= 600;

/// Common page frame: slim top bar, content centred with a readable max width
/// on tablets and full width on phones.
class AdaptiveScaffold extends StatelessWidget {
  const AdaptiveScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.backgroundColor,
    this.foregroundColor,
    this.maxContentWidth = 900,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double maxContentWidth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: Text(title),
        actions: actions,
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        toolbarHeight: isTablet(context) ? 64 : 56,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxContentWidth),
            child: body,
          ),
        ),
      ),
    );
  }
}

/// Locks the screen to landscape while mounted, then restores all orientations.
class LandscapeLock extends StatefulWidget {
  const LandscapeLock({super.key, required this.child});
  final Widget child;

  @override
  State<LandscapeLock> createState() => _LandscapeLockState();
}

class _LandscapeLockState extends State<LandscapeLock> {
  // Counted, so popping one locked screen (an instrument) off another (the
  // stage) does not unlock the one underneath.
  static int _holders = 0;

  @override
  void initState() {
    super.initState();
    if (_holders++ == 0) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  @override
  void dispose() {
    if (--_holders == 0) SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
