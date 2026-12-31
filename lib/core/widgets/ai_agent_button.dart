import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../features/ai/data/ai_api.dart';
import '../../features/ai/presentation/ai_chat_screen.dart';
import '../../features/auth/data/auth_provider.dart';
import '../l10n/locale_provider.dart';
import '../theme/app_theme.dart';
import 'in_app_notifier.dart';

/// Draggable AI agent shortcut shown across all signed-in screens.
class AiAgentOverlay extends StatefulWidget {
  final Widget child;
  const AiAgentOverlay({super.key, required this.child});

  @override
  State<AiAgentOverlay> createState() => _AiAgentOverlayState();
}

class _AiAgentOverlayState extends State<AiAgentOverlay>
    with WidgetsBindingObserver {
  static const double _width = 76;
  static const double _height = 48;
  static const double _margin = 12;

  late final AiApi _ai = context.read<AiApi>();
  late final AuthProvider _auth = context.read<AuthProvider>();
  Timer? _timer;
  bool _signedIn = false;

  Offset? _position;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ai.enabled.addListener(_onEnabledChanged);
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _auth.removeListener(_onAuthChanged);
    _ai.enabled.removeListener(_onEnabledChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_signedIn) return;
    if (state == AppLifecycleState.resumed) {
      _watch();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  void _onEnabledChanged() {
    if (mounted) setState(() {});
  }

  /// Asks again for each person who signs in; the answer can differ.
  void _onAuthChanged() {
    final signedIn =
        _auth.isAuthenticated &&
        !_auth.needsPasswordChange &&
        !_auth.holdLoginRoute;
    if (signedIn == _signedIn) return;
    _signedIn = signedIn;
    _timer?.cancel();
    _ai.enabled.value = null;
    if (signedIn) _watch();
  }

  /// Checks now and every minute, so the button follows the Super Admin switch.
  void _watch() {
    _timer?.cancel();
    _ai.checkEnabled();
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _ai.checkEnabled(),
    );
  }

  Future<void> _openChat() async {
    if (_open) return;
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    HapticFeedback.selectionClick();
    setState(() => _open = true);
    try {
      await nav.push(
        MaterialPageRoute<void>(
          builder: (_) => const AiChatScreen(),
          fullscreenDialog: true,
        ),
      );
    } finally {
      if (mounted) setState(() => _open = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final l = context.watch<LocaleProvider>();
    final media = MediaQuery.of(context);
    final visible =
        _ai.enabled.value == true &&
        auth.isAuthenticated &&
        !auth.needsPasswordChange &&
        !auth.holdLoginRoute &&
        media.viewInsets.bottom == 0 &&
        !_open;

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final minTop = media.padding.top + 8;
        final minBottom = media.padding.bottom + 72 + 22 + 8;
        final maxLeft = math.max(_margin, size.width - _width - _margin);
        final maxTop = math.max(minTop, size.height - _height - minBottom);

        Offset clamp(Offset p) => Offset(
          p.dx.clamp(_margin, maxLeft).toDouble(),
          p.dy.clamp(minTop, maxTop).toDouble(),
        );

        // Start above the bottom navigation and any fixed Save/Update bars.
        final current = clamp(
          _position ??
              Offset(
                maxLeft,
                size.height - _height - media.padding.bottom - 200,
              ),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (visible)
              Positioned(
                left: current.dx,
                top: current.dy,
                width: _width,
                height: _height,
                child: Semantics(
                  button: true,
                  label: l.t('Msaidizi wa AI', 'AI Agent'),
                  child: GestureDetector(
                    onPanStart: (_) => _position = current,
                    onPanUpdate: (details) {
                      setState(() {
                        _position = clamp(
                          (_position ?? current) + details.delta,
                        );
                      });
                    },
                    onPanEnd: (_) {
                      final p = _position ?? current;
                      setState(() {
                        _position = Offset(
                          p.dx + _width / 2 < size.width / 2
                              ? _margin
                              : maxLeft,
                          p.dy,
                        );
                      });
                    },
                    child: Material(
                      color: AppColors.primary,
                      elevation: 6,
                      shape: const StadiumBorder(
                        side: BorderSide(color: Colors.white, width: 2),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _openChat,
                        child: const ExcludeSemantics(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'AI',
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
