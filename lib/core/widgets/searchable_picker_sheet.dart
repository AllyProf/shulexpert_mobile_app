import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class PickerOption {
  final String value;
  final String label;
  final Widget? leading;

  const PickerOption({required this.value, required this.label, this.leading});
}

Future<String?> showSearchablePickerSheet({
  required BuildContext context,
  required String title,
  required List<PickerOption> options,
  String? selectedValue,
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.palette.sheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _SearchablePickerBody(
      title: title,
      options: options,
      selectedValue: selectedValue,
    ),
  );
}

class _SearchablePickerBody extends StatefulWidget {
  final String title;
  final List<PickerOption> options;
  final String? selectedValue;

  const _SearchablePickerBody({
    required this.title,
    required this.options,
    required this.selectedValue,
  });

  @override
  State<_SearchablePickerBody> createState() => _SearchablePickerBodyState();
}

class _SearchablePickerBodyState extends State<_SearchablePickerBody> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.options
        : widget.options
              .where((o) => o.label.toLowerCase().contains(q))
              .toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.palette.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                widget.title,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: context.palette.text,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _query,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: context.palette.chip,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: filtered.length,
                itemBuilder: (context, i) {
                  final opt = filtered[i];
                  final selected = opt.value == widget.selectedValue;
                  return ListTile(
                    leading: opt.leading,
                    title: Text(
                      opt.label,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        color: context.palette.text,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    trailing: selected
                        ? const Icon(
                            Icons.check_circle,
                            color: AppColors.primary,
                          )
                        : null,
                    onTap: () => Navigator.pop(context, opt.value),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
