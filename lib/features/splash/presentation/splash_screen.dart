import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';

/// Kept small on purpose: only the seconds that are shown, as WebP.
const _splashImage = 'assets/images/splash_screen.webp';

/// True while the launch animation is covering the app (system biometric must wait).
class SplashStatus extends ChangeNotifier {
  SplashStatus._();
  static final instance = SplashStatus._();

  bool _active = true;
  bool get active => _active;

  void finish() {
    if (!_active) return;
    _active = false;
    notifyListeners();
  }
}

/// Full-screen animated splash shown once at process start.
class SplashGate extends StatefulWidget {
  final Widget child;
  const SplashGate({super.key, required this.child});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _show = true;
  bool _fade = false;
  bool _closing = false;

  /// Brand splash: long enough to read, short enough not to stall launch.
  static const _hold = Duration(seconds: 5);
  static const _fadeFor = Duration(milliseconds: 380);

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _restoreSystemUi() {
    return SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> _run() async {
    if (!mounted) return;
    await Future<void>.delayed(_hold);
    await _close();
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    setState(() => _fade = true);
    await Future<void>.delayed(_fadeFor);
    await _restoreSystemUi();
    if (!mounted) return;
    setState(() => _show = false);
    SplashStatus.instance.finish();
  }

  @override
  void dispose() {
    _restoreSystemUi();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        AnimatedOpacity(
          opacity: _fade ? 0 : 1,
          duration: _fadeFor,
          curve: Curves.easeOut,
          child: const IgnorePointer(child: SplashScreen()),
        ),
      ],
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.primary,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: ColoredBox(
        color: AppColors.primary,
        child: SizedBox.expand(
          child: Image.asset(
            _splashImage,
            fit: BoxFit.fill,
            alignment: Alignment.center,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ),
    );
  }
}
