import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/locale_provider.dart';
import '../theme/app_theme.dart';

void showLanguagePickerSheet(BuildContext context) {
  final locale = context.read<LocaleProvider>();
  final palette = context.palette;
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: palette.sheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final p = ctx.palette;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                locale.t('Chagua Lugha', 'Choose Language'),
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Text('🇹🇿', style: TextStyle(fontSize: 22)),
                title: Text(
                  'Swahili',
                  style: TextStyle(fontFamily: 'Century Gothic', color: p.text),
                ),
                trailing: locale.isSwahili
                    ? const Icon(Icons.check_circle, color: AppColors.primary)
                    : null,
                onTap: () {
                  locale.setLang(AppLang.sw);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Text('🇬🇧', style: TextStyle(fontSize: 22)),
                title: Text(
                  'English',
                  style: TextStyle(fontFamily: 'Century Gothic', color: p.text),
                ),
                trailing: !locale.isSwahili
                    ? const Icon(Icons.check_circle, color: AppColors.primary)
                    : null,
                onTap: () {
                  locale.setLang(AppLang.en);
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
