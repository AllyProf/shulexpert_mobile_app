import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';

String mt(BuildContext context, String sw, String en) =>
    context.read<LocaleProvider>().t(sw, en);

Color mathAccent(BuildContext context) =>
    context.palette.isDark ? const Color(0xFFFF8A80) : AppColors.primary;

TextStyle mathText(
  BuildContext context, {
  double size = 14,
  FontWeight weight = FontWeight.w600,
  Color? color,
}) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: size,
  fontWeight: weight,
  color: color ?? context.palette.text,
  height: 1.3,
);

class MathPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final ScrollController? scrollController;

  const MathPage({
    this.scrollController,
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.actions = const [],
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: title,
      subtitle: subtitle,
      showBack: true,
      onBack:
          onBack ??
          () {
            final navigator = Navigator.of(context);
            if (navigator.canPop()) {
              navigator.pop();
            } else if (GoRouter.of(context).canPop()) {
              GoRouter.of(context).pop();
            }
          },
      actions: actions,
      body: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Century Gothic'),
        child: ListView(
          controller: scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
          children: children,
        ),
      ),
    );
  }
}

class MathCard extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final List<Widget> children;
  const MathCard({
    super.key,
    this.title,
    this.trailing,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border, width: 0.8),
        boxShadow: p.isDark
            ? const []
            : const [
                BoxShadow(
                  color: Color(0x0A101828),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: mathText(
                        context,
                        size: 15,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 12),
            ],
            ...children,
          ],
        ),
      ),
    );
  }
}

InputDecoration _inputDecoration(
  BuildContext context, {
  String? hint,
  Widget? prefixIcon,
  Widget? suffixIcon,
  bool compact = false,
}) {
  final p = context.palette;
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: mathText(context, color: p.muted, weight: FontWeight.w500),
    filled: true,
    fillColor: p.card,
    isDense: true,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    contentPadding: EdgeInsets.symmetric(
      horizontal: compact ? 6 : 14,
      vertical: 13,
    ),
    border: border(p.border),
    enabledBorder: border(p.border),
    focusedBorder: border(AppColors.primary, 1.5),
  );
}

class MathField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool numeric;
  final bool compact;
  final ValueChanged<String>? onChanged;

  const MathField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.numeric = true,
    this.compact = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final field = Semantics(
      label: compact ? label : null,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        autocorrect: false,
        enableSuggestions: false,
        textAlign: compact ? TextAlign.center : TextAlign.start,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : TextInputType.text,
        cursorColor: AppColors.primary,
        style: mathText(context),
        decoration: _inputDecoration(context, hint: hint, compact: compact),
      ),
    );
    if (compact) return field;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: mathText(
              context,
              size: 12,
              weight: FontWeight.w700,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 6),
          field,
        ],
      ),
    );
  }
}

class MathButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  const MathButton({super.key, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: 0,
      minimumSize: const Size.fromHeight(48),
      padding: const EdgeInsets.symmetric(vertical: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(
        fontFamily: 'Century Gothic',
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    ),
    onPressed: () {
      FocusScope.of(context).unfocus();
      onPressed();
    },
    child: Text(label),
  );
}

class MathTabs extends StatelessWidget {
  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final Map<String, String> labels;

  const MathTabs({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.labels = const {},
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget tab(String option) {
      final selected = option == value;
      return Material(
        color: selected ? AppColors.primary : p.chip,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            FocusScope.of(context).unfocus();
            onChanged(option);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Center(
              widthFactor: 1,
              child: Text(
                labels[option] ?? option,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: mathText(
                  context,
                  size: 12,
                  weight: FontWeight.w700,
                  color: selected ? Colors.white : p.text,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final short = options.every((o) => (labels[o] ?? o).length <= 12);
    if (options.length <= 3 && short) {
      return Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: tab(options[i])),
          ],
        ],
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [for (final o in options) tab(o)],
    );
  }
}

class MathTable extends StatelessWidget {
  final List<(String, String)> rows;
  final String? firstHeader;
  final String? secondHeader;

  const MathTable({
    super.key,
    required this.rows,
    this.firstHeader,
    this.secondHeader,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: child,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Table(
        columnWidths: const {0: FlexColumnWidth(1), 1: FlexColumnWidth(1.15)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder.all(
          color: p.border,
          width: 0.8,
          borderRadius: BorderRadius.circular(12),
        ),
        children: [
          if (firstHeader != null && secondHeader != null)
            TableRow(
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(
                  alpha: p.isDark ? 0.3 : 0.08,
                ),
              ),
              children: [
                cell(
                  Text(
                    firstHeader!,
                    style: mathText(
                      context,
                      size: 12,
                      weight: FontWeight.w700,
                      color: mathAccent(context),
                    ),
                  ),
                ),
                cell(
                  Text(
                    secondHeader!,
                    style: mathText(
                      context,
                      size: 12,
                      weight: FontWeight.w700,
                      color: mathAccent(context),
                    ),
                  ),
                ),
              ],
            ),
          for (var i = 0; i < rows.length; i++)
            TableRow(
              decoration: BoxDecoration(
                color: i.isEven ? p.chip.withValues(alpha: 0.55) : p.card,
              ),
              children: [
                cell(
                  Text(
                    rows[i].$1,
                    style: mathText(
                      context,
                      size: 12.5,
                      weight: FontWeight.w500,
                      color: p.muted,
                    ),
                  ),
                ),
                cell(
                  SelectableText(
                    rows[i].$2,
                    style: mathText(context, size: 13.5),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class MathMatrixView extends StatelessWidget {
  final List<List<String>> cells;
  const MathMatrixView({super.key, required this.cells});

  static List<List<String>>? tryParse(String value) {
    final lines = value.split('\n');
    if (lines.length < 2) return null;
    final result = <List<String>>[];
    for (final line in lines) {
      final t = line.trim();
      if (!t.startsWith('[') || !t.endsWith(']')) return null;
      result.add(
        t.substring(1, t.length - 1).split(',').map((e) => e.trim()).toList(),
      );
    }
    if (result.any((r) => r.length != result.first.length)) return null;
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.chip,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          for (final row in cells)
            TableRow(
              children: [
                for (final c in row)
                  Padding(
                    padding: const EdgeInsets.all(3),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 10,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(c, style: mathText(context)),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class MathResult extends StatelessWidget {
  final List<(String, String)> rows;
  final String? error;
  const MathResult({super.key, this.rows = const [], this.error});

  @override
  Widget build(BuildContext context) {
    if (error == null && rows.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    if (error != null) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: AppColors.error,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                error!,
                style: mathText(context, size: 13, color: AppColors.error),
              ),
            ),
          ],
        ),
      );
    }

    final first = rows.first;
    final rest = rows.skip(1).toList();
    final normal = rest
        .where((r) => MathMatrixView.tryParse(r.$2) == null)
        .toList();
    final matrices = rest
        .where((r) => MathMatrixView.tryParse(r.$2) != null)
        .toList();

    return MathCard(
      title: mt(context, 'Matokeo', 'Result'),
      trailing: SizedBox(
        width: 32,
        height: 28,
        child: IconButton(
          padding: EdgeInsets.zero,
          tooltip: mt(context, 'Nakili', 'Copy'),
          onPressed: () =>
              copyMath(context, rows.map((r) => '${r.$1}: ${r.$2}').join('\n')),
          icon: Icon(Icons.copy_rounded, size: 18, color: p.muted),
        ),
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: p.isDark ? 0.25 : 0.06),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                first.$1,
                style: mathText(
                  context,
                  size: 12,
                  weight: FontWeight.w500,
                  color: p.muted,
                ),
              ),
              const SizedBox(height: 4),
              if (MathMatrixView.tryParse(first.$2) case final matrix?)
                MathMatrixView(cells: matrix)
              else
                SelectableText(
                  first.$2,
                  style: mathText(
                    context,
                    size: 24,
                    weight: FontWeight.w700,
                    color: mathAccent(context),
                  ),
                ),
            ],
          ),
        ),
        if (normal.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (var i = 0; i < normal.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 0.8, color: p.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      normal[i].$1,
                      style: mathText(
                        context,
                        size: 12.5,
                        weight: FontWeight.w500,
                        color: p.muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 6,
                    child: SelectableText(
                      normal[i].$2,
                      textAlign: TextAlign.right,
                      style: mathText(context, size: 14),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
        for (final m in matrices) ...[
          const SizedBox(height: 12),
          Text(m.$1, style: mathText(context, size: 12.5, color: p.muted)),
          const SizedBox(height: 6),
          MathMatrixView(cells: MathMatrixView.tryParse(m.$2)!),
        ],
      ],
    );
  }
}

class MathSelect extends StatelessWidget {
  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  const MathSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: mathText(
              context,
              size: 12,
              weight: FontWeight.w700,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 6),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              FocusScope.of(context).unfocus();
              final picked = await showAppPickerSheet(
                context: context,
                title: label,
                searchHint: mt(context, 'Tafuta…', 'Search…'),
                options: [
                  for (final option in options)
                    AppPickerOption(
                      id: option,
                      label: option,
                      selected: option == value,
                    ),
                ],
              );
              if (picked != null) onChanged(picked.id);
            },
            child: InputDecorator(
              decoration: _inputDecoration(context),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: mathText(context),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: p.muted,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MathSearchAction extends StatelessWidget {
  final bool open;
  final VoidCallback onPressed;
  const MathSearchAction({
    super.key,
    required this.open,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: open
        ? mt(context, 'Funga utafutaji', 'Close search')
        : mt(context, 'Tafuta', 'Search'),
    onPressed: onPressed,
    icon: Icon(
      open ? Icons.close_rounded : Icons.search_rounded,
      color: Colors.white,
    ),
  );
}

class MathSearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  const MathSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      autofocus: true,
      autocorrect: false,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      onSubmitted: (_) => FocusScope.of(context).unfocus(),
      style: mathText(context),
      cursorColor: AppColors.primary,
      decoration: _inputDecoration(
        context,
        hint: hint,
        prefixIcon: Icon(Icons.search_rounded, color: context.palette.muted),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: mt(context, 'Futa', 'Clear'),
                onPressed: () {
                  controller.clear();
                  onChanged('');
                },
                icon: Icon(
                  Icons.cancel_rounded,
                  size: 18,
                  color: context.palette.muted,
                ),
              ),
      ),
    ),
  );
}

String mathError(Object e) {
  if (e is FormatException) return e.message;
  return e.toString();
}

Future<void> copyMath(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(mt(context, 'Imenakiliwa', 'Copied'))));
}
