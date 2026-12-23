import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';

/// Root navigator key (shared with the router) so non-UI code such as
/// providers can show an in-app banner and navigate from it.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class InAppNotifier {
  static OverlayEntry? _entry;
  static Timer? _timer;

  /// Shows a heads-up banner at the top of the screen (Android shade style).
  /// [route] is opened when the banner is tapped.
  static void show({
    required String title,
    String message = '',
    String? route,
    IconData icon = Icons.notifications_active_rounded,
    String appName = 'ShuleXpert',
  }) {
    // Prefer the root overlay so banners sit above bottom sheets / pickers.
    final overlay = appNavigatorKey.currentState?.overlay;
    if (overlay == null) return;
    dismiss();
    HapticFeedback.mediumImpact();

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Banner(
        appName: appName,
        title: title,
        message: message,
        icon: icon,
        onTap: () {
          dismiss();
          final ctx = appNavigatorKey.currentContext;
          if (route != null && ctx != null) ctx.push(route);
        },
        onDismiss: dismiss,
      ),
    );
    _entry = entry;
    overlay.insert(entry);
    _timer = Timer(const Duration(seconds: 6), dismiss);
  }

  static void dismiss() {
    _timer?.cancel();
    _timer = null;
    final entry = _entry;
    _entry = null;
    if (entry == null) return;
    // Defer removal so InheritedWidget dependents can detach cleanly.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (entry.mounted) entry.remove();
    });
  }
}

class _Banner extends StatefulWidget {
  final String appName;
  final String title;
  final String message;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _Banner({
    required this.appName,
    required this.title,
    required this.message,
    required this.icon,
    required this.onTap,
    required this.onDismiss,
  });

  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> {
  bool _in = false;
  final _dismissKey = UniqueKey();

  String get _time {
    final n = DateTime.now();
    return '${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _in = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: AnimatedSlide(
        offset: _in ? Offset.zero : const Offset(0, -1.2),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, top + 8, 12, 0),
          child: Dismissible(
            key: _dismissKey,
            direction: DismissDirection.up,
            onDismissed: (_) => widget.onDismiss(),
            child: Material(
              color: Colors.transparent,
              child: GestureDetector(
                onTap: widget.onTap,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 10, 12),
                      decoration: BoxDecoration(
                        color: const Color(0xE6282828),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Icon(
                                  widget.icon,
                                  color: Colors.white,
                                  size: 13,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                widget.appName,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white.withValues(alpha: 0.92),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _time,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 11,
                                  color: Colors.white.withValues(alpha: 0.55),
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                Icons.expand_more_rounded,
                                size: 18,
                                color: Colors.white.withValues(alpha: 0.55),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          if (widget.message.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.message,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12.5,
                                color: Colors.white.withValues(alpha: 0.82),
                                height: 1.3,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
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
