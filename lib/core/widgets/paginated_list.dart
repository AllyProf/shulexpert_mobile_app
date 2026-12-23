import 'package:flutter/material.dart';

/// Client-side page window for long in-memory lists (messages, students, etc.).
class PaginatedListView extends StatefulWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Future<void> Function()? onRefresh;
  final Widget? empty;
  final int pageSize;
  final EdgeInsetsGeometry padding;
  final IndexedWidgetBuilder? separatorBuilder;

  const PaginatedListView({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.onRefresh,
    this.empty,
    this.pageSize = 30,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 24),
    this.separatorBuilder,
  });

  @override
  State<PaginatedListView> createState() => _PaginatedListViewState();
}

class _PaginatedListViewState extends State<PaginatedListView> {
  int _visible = 0;

  @override
  void initState() {
    super.initState();
    _visible = widget.pageSize;
  }

  @override
  void didUpdateWidget(covariant PaginatedListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemCount != widget.itemCount) {
      _visible = widget.pageSize;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.itemCount == 0) {
      final empty = widget.empty ?? const SizedBox.shrink();
      if (widget.onRefresh == null) return empty;
      return RefreshIndicator(
        onRefresh: widget.onRefresh!,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.sizeOf(context).height * 0.25),
            empty,
          ],
        ),
      );
    }

    final show = widget.itemCount.clamp(0, _visible);
    final hasMore = show < widget.itemCount;
    final count = show + (hasMore ? 1 : 0);

    Widget list = ListView.separated(
      padding: widget.padding,
      itemCount: count,
      separatorBuilder:
          widget.separatorBuilder ?? (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        if (i >= show) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: TextButton.icon(
                onPressed: () => setState(() => _visible += widget.pageSize),
                icon: const Icon(Icons.expand_more_rounded),
                label: Text('Show more (${widget.itemCount - show})'),
              ),
            ),
          );
        }
        return widget.itemBuilder(context, i);
      },
    );

    if (widget.onRefresh != null) {
      list = RefreshIndicator(onRefresh: widget.onRefresh!, child: list);
    }
    return list;
  }
}
