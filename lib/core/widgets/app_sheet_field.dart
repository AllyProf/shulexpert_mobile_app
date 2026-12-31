import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_picker_sheet.dart';

/// Tappable field that opens the bank-style bottom sheet picker.
class AppSheetField extends StatelessWidget {
  final String label;
  final String? value;
  final String placeholder;
  final IconData icon;
  final VoidCallback? onTap;
  final bool enabled;
  final String? error;

  const AppSheetField({
    super.key,
    required this.label,
    required this.placeholder,
    required this.onTap,
    this.value,
    this.icon = Icons.expand_more_rounded,
    this.enabled = true,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasValue = value != null && value!.isNotEmpty;
    final err = error;
    final hasError = err != null && err.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: palette.card,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hasError ? AppColors.error : palette.border,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      hasValue ? value! : placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 14,
                        fontWeight: hasValue
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: hasValue ? palette.text : palette.muted,
                      ),
                    ),
                  ),
                  Icon(
                    icon,
                    color: enabled ? AppColors.primary : palette.muted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Text(
            err!,
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.error,
            ),
          ),
        ],
      ],
    );
  }
}

Future<AppPickerOption?> pickFromSheet({
  required BuildContext context,
  required String title,
  required List<AppPickerOption> options,
  String searchHint = 'Search',
}) {
  return showAppPickerSheet(
    context: context,
    title: title,
    options: options,
    searchHint: searchHint,
  );
}
