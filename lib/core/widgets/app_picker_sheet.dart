import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class AppPickerOption {
  final String id;
  final String label;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBg;
  final Widget? leading;
  final bool selected;

  const AppPickerOption({
    this.leading,
    this.selected = false,
    required this.id,
    required this.label,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.iconBg,
  });
}

/// Bottom sheet picker styled like the bank selector:
/// title + close, search field, optional icon + label rows.
/// Rises with the keyboard when search is focused.
Future<AppPickerOption?> showAppPickerSheet({
  required BuildContext context,
  required String title,
  required List<AppPickerOption> options,
  String searchHint = 'Search',
}) {
  return showModalBottomSheet<AppPickerOption>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AppPickerSheetBody(
      title: title,
      options: options,
      searchHint: searchHint,
    ),
  );
}

/// Bottom sheet with live API search (debounce). Type [minChars]+ to query.
Future<AppPickerOption?> showAsyncSearchPickerSheet({
  required BuildContext context,
  required String title,
  required Future<List<AppPickerOption>> Function(String query) onSearch,
  String searchHint = 'Search',
  int minChars = 2,
  String emptyHint = 'Type to search',
  Duration debounce = const Duration(milliseconds: 350),
}) {
  return showModalBottomSheet<AppPickerOption>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AsyncSearchPickerBody(
      title: title,
      searchHint: searchHint,
      minChars: minChars,
      emptyHint: emptyHint,
      debounce: debounce,
      onSearch: onSearch,
    ),
  );
}

class _AppPickerSheetBody extends StatefulWidget {
  final String title;
  final List<AppPickerOption> options;
  final String searchHint;

  const _AppPickerSheetBody({
    required this.title,
    required this.options,
    required this.searchHint,
  });

  @override
  State<_AppPickerSheetBody> createState() => _AppPickerSheetBodyState();
}

class _AppPickerSheetBodyState extends State<_AppPickerSheetBody> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  bool _searchFocused = false;

  void _onFocusChanged() {
    if (!mounted) return;
    setState(() => _searchFocused = _focus.hasFocus);
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    // Dispose after the sheet route finishes tearing down so TextField
    // dependents are gone (avoids InheritedWidget _dependents.isEmpty).
    final query = _query;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      query.dispose();
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.options
        : widget.options
              .where(
                (o) =>
                    o.label.toLowerCase().contains(q) ||
                    (o.subtitle?.toLowerCase().contains(q) ?? false),
              )
              .toList();

    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final baseHeight =
        media.size.height * (_searchFocused || keyboard > 0 ? 0.92 : 0.72);
    final anyIcons = filtered.any((o) => o.icon != null || o.leading != null);
    final sheet = context.palette.sheet;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        height: baseHeight,
        decoration: BoxDecoration(
          color: sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.palette.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  const SizedBox(width: 40),
                  Expanded(
                    child: Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.palette.text,
                      ),
                    ),
                  ),
                  Material(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(context),
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: TextField(
                controller: _query,
                focusNode: _focus,
                onChanged: (_) => setState(() {}),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  color: context.palette.text,
                  fontWeight: FontWeight.w600,
                ),
                cursorColor: AppColors.primary,
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  hintStyle: TextStyle(
                    fontFamily: 'Century Gothic',
                    color: context.palette.muted,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.primary,
                  ),
                  filled: true,
                  fillColor: context.palette.chip,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 1.4,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        'No results',
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          color: context.palette.muted,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        indent: anyIcons ? 72 : 16,
                        endIndent: 16,
                        color: context.palette.divider,
                      ),
                      itemBuilder: (context, i) {
                        final opt = filtered[i];
                        final color = opt.iconColor ?? AppColors.primary;
                        final palette = context.palette;
                        return Material(
                          color: palette.sheet,
                          child: ListTile(
                            onTap: () => Navigator.pop(context, opt),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            leading:
                                opt.leading ??
                                (opt.icon == null
                                    ? null
                                    : CircleAvatar(
                                        radius: 22,
                                        backgroundColor:
                                            opt.iconBg ??
                                            color.withValues(alpha: 0.12),
                                        child: Icon(
                                          opt.icon,
                                          color: color,
                                          size: 22,
                                        ),
                                      )),
                            trailing: opt.selected
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.primary,
                                  )
                                : null,
                            title: Text(
                              opt.label,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: palette.text,
                              ),
                            ),
                            subtitle: opt.subtitle == null
                                ? null
                                : Text(
                                    opt.subtitle!,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 12,
                                      color: palette.muted,
                                    ),
                                  ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AsyncSearchPickerBody extends StatefulWidget {
  final String title;
  final String searchHint;
  final String emptyHint;
  final int minChars;
  final Duration debounce;
  final Future<List<AppPickerOption>> Function(String query) onSearch;

  const _AsyncSearchPickerBody({
    required this.title,
    required this.searchHint,
    required this.emptyHint,
    required this.minChars,
    required this.debounce,
    required this.onSearch,
  });

  @override
  State<_AsyncSearchPickerBody> createState() => _AsyncSearchPickerBodyState();
}

class _AsyncSearchPickerBodyState extends State<_AsyncSearchPickerBody> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  bool _searchFocused = false;
  bool _loading = false;
  String? _error;
  List<AppPickerOption> _results = const [];
  int _token = 0;

  void _onFocusChanged() {
    if (!mounted) return;
    setState(() => _searchFocused = _focus.hasFocus);
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
    _query.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focus.removeListener(_onFocusChanged);
    _query.removeListener(_onQueryChanged);
    _focus.dispose();
    final query = _query;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      query.dispose();
    });
    super.dispose();
  }

  void _onQueryChanged() {
    _debounce?.cancel();
    final q = _query.text.trim();
    if (q.length < widget.minChars) {
      setState(() {
        _results = const [];
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(widget.debounce, () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    final token = ++_token;
    try {
      final list = await widget.onSearch(q);
      if (!mounted || token != _token) return;
      setState(() {
        _results = list;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || token != _token) return;
      setState(() {
        _results = const [];
        _loading = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim();
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final baseHeight =
        media.size.height * (_searchFocused || keyboard > 0 ? 0.92 : 0.72);
    final anyIcons = _results.any((o) => o.icon != null);

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator(strokeWidth: 2));
    } else if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              color: AppColors.error,
            ),
          ),
        ),
      );
    } else if (q.length < widget.minChars) {
      body = Center(
        child: Text(
          widget.emptyHint,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            color: context.palette.muted,
          ),
        ),
      );
    } else if (_results.isEmpty) {
      body = Center(
        child: Text(
          'No results',
          style: TextStyle(
            fontFamily: 'Century Gothic',
            color: context.palette.muted,
          ),
        ),
      );
    } else {
      body = ListView.separated(
        itemCount: _results.length,
        separatorBuilder: (_, _) => Divider(
          height: 1,
          indent: anyIcons ? 72 : 16,
          endIndent: 16,
          color: context.palette.divider,
        ),
        itemBuilder: (context, i) {
          final opt = _results[i];
          final color = opt.iconColor ?? AppColors.primary;
          return Material(
            color: context.palette.sheet,
            child: ListTile(
              onTap: () => Navigator.pop(context, opt),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: opt.icon == null
                  ? null
                  : CircleAvatar(
                      radius: 22,
                      backgroundColor:
                          opt.iconBg ?? color.withValues(alpha: 0.12),
                      child: Icon(opt.icon, color: color, size: 22),
                    ),
              title: Text(
                opt.label,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: context.palette.text,
                ),
              ),
              subtitle: opt.subtitle == null
                  ? null
                  : Text(
                      opt.subtitle!,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                    ),
            ),
          );
        },
      );
    }

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        height: baseHeight,
        decoration: BoxDecoration(
          color: context.palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.palette.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  const SizedBox(width: 40),
                  Expanded(
                    child: Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.palette.text,
                      ),
                    ),
                  ),
                  Material(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(context),
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: TextField(
                controller: _query,
                focusNode: _focus,
                autofocus: true,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  color: context.palette.text,
                  fontWeight: FontWeight.w600,
                ),
                cursorColor: AppColors.primary,
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  hintStyle: TextStyle(
                    fontFamily: 'Century Gothic',
                    color: context.palette.muted,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.primary,
                  ),
                  filled: true,
                  fillColor: context.palette.chip,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 1.4,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
