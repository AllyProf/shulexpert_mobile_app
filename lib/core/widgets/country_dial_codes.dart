import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class DialCountry {
  final String name;
  final String dialCode;
  final String flag;

  const DialCountry({
    required this.name,
    required this.dialCode,
    required this.flag,
  });
}

const kDefaultDialCountry = DialCountry(
  name: 'Tanzania',
  dialCode: '255',
  flag: '🇹🇿',
);

const kDialCountries = <DialCountry>[
  DialCountry(name: 'Tanzania', dialCode: '255', flag: '🇹🇿'),
  DialCountry(name: 'Kenya', dialCode: '254', flag: '🇰🇪'),
  DialCountry(name: 'Uganda', dialCode: '256', flag: '🇺🇬'),
  DialCountry(name: 'Rwanda', dialCode: '250', flag: '🇷🇼'),
  DialCountry(name: 'Burundi', dialCode: '257', flag: '🇧🇮'),
];

Future<DialCountry?> showCountryDialPicker({
  required BuildContext context,
  DialCountry? selected,
}) {
  return showModalBottomSheet<DialCountry>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.palette.sheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: ctx.palette.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Choose country',
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ctx.palette.text,
              ),
            ),
            const SizedBox(height: 8),
            ...kDialCountries.map((c) {
              final active = selected?.dialCode == c.dialCode;
              return ListTile(
                leading: Text(c.flag, style: const TextStyle(fontSize: 22)),
                title: Text(
                  c.name,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    color: ctx.palette.text,
                  ),
                ),
                subtitle: Text(
                  '+${c.dialCode}',
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    color: ctx.palette.muted,
                  ),
                ),
                trailing: active
                    ? const Icon(Icons.check_circle, color: AppColors.primary)
                    : null,
                onTap: () => Navigator.pop(ctx, c),
              );
            }),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}
