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

DialCountry? matchDialCountry(String digits) {
  final ranked = [...kDialCountries]
    ..sort((a, b) => b.dialCode.length.compareTo(a.dialCode.length));
  for (final c in ranked) {
    if (digits.startsWith(c.dialCode) && digits.length > c.dialCode.length) {
      return c;
    }
  }
  return null;
}

const kDialCountries = <DialCountry>[
  DialCountry(name: 'Tanzania', dialCode: '255', flag: '🇹🇿'),
  DialCountry(name: 'Afghanistan', dialCode: '93', flag: '🇦🇫'),
  DialCountry(name: 'Albania', dialCode: '355', flag: '🇦🇱'),
  DialCountry(name: 'Algeria', dialCode: '213', flag: '🇩🇿'),
  DialCountry(name: 'Andorra', dialCode: '376', flag: '🇦🇩'),
  DialCountry(name: 'Angola', dialCode: '244', flag: '🇦🇴'),
  DialCountry(name: 'Argentina', dialCode: '54', flag: '🇦🇷'),
  DialCountry(name: 'Armenia', dialCode: '374', flag: '🇦🇲'),
  DialCountry(name: 'Australia', dialCode: '61', flag: '🇦🇺'),
  DialCountry(name: 'Austria', dialCode: '43', flag: '🇦🇹'),
  DialCountry(name: 'Azerbaijan', dialCode: '994', flag: '🇦🇿'),
  DialCountry(name: 'Bahrain', dialCode: '973', flag: '🇧🇭'),
  DialCountry(name: 'Bangladesh', dialCode: '880', flag: '🇧🇩'),
  DialCountry(name: 'Belarus', dialCode: '375', flag: '🇧🇾'),
  DialCountry(name: 'Belgium', dialCode: '32', flag: '🇧🇪'),
  DialCountry(name: 'Benin', dialCode: '229', flag: '🇧🇯'),
  DialCountry(name: 'Bhutan', dialCode: '975', flag: '🇧🇹'),
  DialCountry(name: 'Bolivia', dialCode: '591', flag: '🇧🇴'),
  DialCountry(name: 'Bosnia and Herzegovina', dialCode: '387', flag: '🇧🇦'),
  DialCountry(name: 'Botswana', dialCode: '267', flag: '🇧🇼'),
  DialCountry(name: 'Brazil', dialCode: '55', flag: '🇧🇷'),
  DialCountry(name: 'Brunei', dialCode: '673', flag: '🇧🇳'),
  DialCountry(name: 'Bulgaria', dialCode: '359', flag: '🇧🇬'),
  DialCountry(name: 'Burkina Faso', dialCode: '226', flag: '🇧🇫'),
  DialCountry(name: 'Burundi', dialCode: '257', flag: '🇧🇮'),
  DialCountry(name: 'Cambodia', dialCode: '855', flag: '🇰🇭'),
  DialCountry(name: 'Cameroon', dialCode: '237', flag: '🇨🇲'),
  DialCountry(name: 'Canada', dialCode: '1', flag: '🇨🇦'),
  DialCountry(name: 'Cape Verde', dialCode: '238', flag: '🇨🇻'),
  DialCountry(name: 'Central African Republic', dialCode: '236', flag: '🇨🇫'),
  DialCountry(name: 'Chad', dialCode: '235', flag: '🇹🇩'),
  DialCountry(name: 'Chile', dialCode: '56', flag: '🇨🇱'),
  DialCountry(name: 'China', dialCode: '86', flag: '🇨🇳'),
  DialCountry(name: 'Colombia', dialCode: '57', flag: '🇨🇴'),
  DialCountry(name: 'Comoros', dialCode: '269', flag: '🇰🇲'),
  DialCountry(name: 'Congo', dialCode: '242', flag: '🇨🇬'),
  DialCountry(name: 'Congo (DRC)', dialCode: '243', flag: '🇨🇩'),
  DialCountry(name: 'Costa Rica', dialCode: '506', flag: '🇨🇷'),
  DialCountry(name: 'Croatia', dialCode: '385', flag: '🇭🇷'),
  DialCountry(name: 'Cuba', dialCode: '53', flag: '🇨🇺'),
  DialCountry(name: 'Cyprus', dialCode: '357', flag: '🇨🇾'),
  DialCountry(name: 'Czech Republic', dialCode: '420', flag: '🇨🇿'),
  DialCountry(name: 'Denmark', dialCode: '45', flag: '🇩🇰'),
  DialCountry(name: 'Djibouti', dialCode: '253', flag: '🇩🇯'),
  DialCountry(name: 'Ecuador', dialCode: '593', flag: '🇪🇨'),
  DialCountry(name: 'Egypt', dialCode: '20', flag: '🇪🇬'),
  DialCountry(name: 'El Salvador', dialCode: '503', flag: '🇸🇻'),
  DialCountry(name: 'Equatorial Guinea', dialCode: '240', flag: '🇬🇶'),
  DialCountry(name: 'Eritrea', dialCode: '291', flag: '🇪🇷'),
  DialCountry(name: 'Estonia', dialCode: '372', flag: '🇪🇪'),
  DialCountry(name: 'Eswatini', dialCode: '268', flag: '🇸🇿'),
  DialCountry(name: 'Ethiopia', dialCode: '251', flag: '🇪🇹'),
  DialCountry(name: 'Finland', dialCode: '358', flag: '🇫🇮'),
  DialCountry(name: 'France', dialCode: '33', flag: '🇫🇷'),
  DialCountry(name: 'Gabon', dialCode: '241', flag: '🇬🇦'),
  DialCountry(name: 'Gambia', dialCode: '220', flag: '🇬🇲'),
  DialCountry(name: 'Georgia', dialCode: '995', flag: '🇬🇪'),
  DialCountry(name: 'Germany', dialCode: '49', flag: '🇩🇪'),
  DialCountry(name: 'Ghana', dialCode: '233', flag: '🇬🇭'),
  DialCountry(name: 'Greece', dialCode: '30', flag: '🇬🇷'),
  DialCountry(name: 'Guatemala', dialCode: '502', flag: '🇬🇹'),
  DialCountry(name: 'Guinea', dialCode: '224', flag: '🇬🇳'),
  DialCountry(name: 'Guinea-Bissau', dialCode: '245', flag: '🇬🇼'),
  DialCountry(name: 'Guyana', dialCode: '592', flag: '🇬🇾'),
  DialCountry(name: 'Haiti', dialCode: '509', flag: '🇭🇹'),
  DialCountry(name: 'Honduras', dialCode: '504', flag: '🇭🇳'),
  DialCountry(name: 'Hong Kong', dialCode: '852', flag: '🇭🇰'),
  DialCountry(name: 'Hungary', dialCode: '36', flag: '🇭🇺'),
  DialCountry(name: 'Iceland', dialCode: '354', flag: '🇮🇸'),
  DialCountry(name: 'India', dialCode: '91', flag: '🇮🇳'),
  DialCountry(name: 'Indonesia', dialCode: '62', flag: '🇮🇩'),
  DialCountry(name: 'Iran', dialCode: '98', flag: '🇮🇷'),
  DialCountry(name: 'Iraq', dialCode: '964', flag: '🇮🇶'),
  DialCountry(name: 'Ireland', dialCode: '353', flag: '🇮🇪'),
  DialCountry(name: 'Israel', dialCode: '972', flag: '🇮🇱'),
  DialCountry(name: 'Italy', dialCode: '39', flag: '🇮🇹'),
  DialCountry(name: 'Ivory Coast', dialCode: '225', flag: '🇨🇮'),
  DialCountry(name: 'Jamaica', dialCode: '1876', flag: '🇯🇲'),
  DialCountry(name: 'Japan', dialCode: '81', flag: '🇯🇵'),
  DialCountry(name: 'Jordan', dialCode: '962', flag: '🇯🇴'),
  DialCountry(name: 'Kazakhstan', dialCode: '7', flag: '🇰🇿'),
  DialCountry(name: 'Kenya', dialCode: '254', flag: '🇰🇪'),
  DialCountry(name: 'Kuwait', dialCode: '965', flag: '🇰🇼'),
  DialCountry(name: 'Kyrgyzstan', dialCode: '996', flag: '🇰🇬'),
  DialCountry(name: 'Laos', dialCode: '856', flag: '🇱🇦'),
  DialCountry(name: 'Latvia', dialCode: '371', flag: '🇱🇻'),
  DialCountry(name: 'Lebanon', dialCode: '961', flag: '🇱🇧'),
  DialCountry(name: 'Lesotho', dialCode: '266', flag: '🇱🇸'),
  DialCountry(name: 'Liberia', dialCode: '231', flag: '🇱🇷'),
  DialCountry(name: 'Libya', dialCode: '218', flag: '🇱🇾'),
  DialCountry(name: 'Lithuania', dialCode: '370', flag: '🇱🇹'),
  DialCountry(name: 'Luxembourg', dialCode: '352', flag: '🇱🇺'),
  DialCountry(name: 'Madagascar', dialCode: '261', flag: '🇲🇬'),
  DialCountry(name: 'Malawi', dialCode: '265', flag: '🇲🇼'),
  DialCountry(name: 'Malaysia', dialCode: '60', flag: '🇲🇾'),
  DialCountry(name: 'Maldives', dialCode: '960', flag: '🇲🇻'),
  DialCountry(name: 'Mali', dialCode: '223', flag: '🇲🇱'),
  DialCountry(name: 'Malta', dialCode: '356', flag: '🇲🇹'),
  DialCountry(name: 'Mauritania', dialCode: '222', flag: '🇲🇷'),
  DialCountry(name: 'Mauritius', dialCode: '230', flag: '🇲🇺'),
  DialCountry(name: 'Mexico', dialCode: '52', flag: '🇲🇽'),
  DialCountry(name: 'Moldova', dialCode: '373', flag: '🇲🇩'),
  DialCountry(name: 'Monaco', dialCode: '377', flag: '🇲🇨'),
  DialCountry(name: 'Mongolia', dialCode: '976', flag: '🇲🇳'),
  DialCountry(name: 'Montenegro', dialCode: '382', flag: '🇲🇪'),
  DialCountry(name: 'Morocco', dialCode: '212', flag: '🇲🇦'),
  DialCountry(name: 'Mozambique', dialCode: '258', flag: '🇲🇿'),
  DialCountry(name: 'Myanmar', dialCode: '95', flag: '🇲🇲'),
  DialCountry(name: 'Namibia', dialCode: '264', flag: '🇳🇦'),
  DialCountry(name: 'Nepal', dialCode: '977', flag: '🇳🇵'),
  DialCountry(name: 'Netherlands', dialCode: '31', flag: '🇳🇱'),
  DialCountry(name: 'New Zealand', dialCode: '64', flag: '🇳🇿'),
  DialCountry(name: 'Nicaragua', dialCode: '505', flag: '🇳🇮'),
  DialCountry(name: 'Niger', dialCode: '227', flag: '🇳🇪'),
  DialCountry(name: 'Nigeria', dialCode: '234', flag: '🇳🇬'),
  DialCountry(name: 'North Korea', dialCode: '850', flag: '🇰🇵'),
  DialCountry(name: 'North Macedonia', dialCode: '389', flag: '🇲🇰'),
  DialCountry(name: 'Norway', dialCode: '47', flag: '🇳🇴'),
  DialCountry(name: 'Oman', dialCode: '968', flag: '🇴🇲'),
  DialCountry(name: 'Pakistan', dialCode: '92', flag: '🇵🇰'),
  DialCountry(name: 'Palestine', dialCode: '970', flag: '🇵🇸'),
  DialCountry(name: 'Panama', dialCode: '507', flag: '🇵🇦'),
  DialCountry(name: 'Papua New Guinea', dialCode: '675', flag: '🇵🇬'),
  DialCountry(name: 'Paraguay', dialCode: '595', flag: '🇵🇾'),
  DialCountry(name: 'Peru', dialCode: '51', flag: '🇵🇪'),
  DialCountry(name: 'Philippines', dialCode: '63', flag: '🇵🇭'),
  DialCountry(name: 'Poland', dialCode: '48', flag: '🇵🇱'),
  DialCountry(name: 'Portugal', dialCode: '351', flag: '🇵🇹'),
  DialCountry(name: 'Qatar', dialCode: '974', flag: '🇶🇦'),
  DialCountry(name: 'Romania', dialCode: '40', flag: '🇷🇴'),
  DialCountry(name: 'Russia', dialCode: '7', flag: '🇷🇺'),
  DialCountry(name: 'Rwanda', dialCode: '250', flag: '🇷🇼'),
  DialCountry(name: 'Saudi Arabia', dialCode: '966', flag: '🇸🇦'),
  DialCountry(name: 'Senegal', dialCode: '221', flag: '🇸🇳'),
  DialCountry(name: 'Serbia', dialCode: '381', flag: '🇷🇸'),
  DialCountry(name: 'Seychelles', dialCode: '248', flag: '🇸🇨'),
  DialCountry(name: 'Sierra Leone', dialCode: '232', flag: '🇸🇱'),
  DialCountry(name: 'Singapore', dialCode: '65', flag: '🇸🇬'),
  DialCountry(name: 'Slovakia', dialCode: '421', flag: '🇸🇰'),
  DialCountry(name: 'Slovenia', dialCode: '386', flag: '🇸🇮'),
  DialCountry(name: 'Somalia', dialCode: '252', flag: '🇸🇴'),
  DialCountry(name: 'South Africa', dialCode: '27', flag: '🇿🇦'),
  DialCountry(name: 'South Korea', dialCode: '82', flag: '🇰🇷'),
  DialCountry(name: 'South Sudan', dialCode: '211', flag: '🇸🇸'),
  DialCountry(name: 'Spain', dialCode: '34', flag: '🇪🇸'),
  DialCountry(name: 'Sri Lanka', dialCode: '94', flag: '🇱🇰'),
  DialCountry(name: 'Sudan', dialCode: '249', flag: '🇸🇩'),
  DialCountry(name: 'Sweden', dialCode: '46', flag: '🇸🇪'),
  DialCountry(name: 'Switzerland', dialCode: '41', flag: '🇨🇭'),
  DialCountry(name: 'Syria', dialCode: '963', flag: '🇸🇾'),
  DialCountry(name: 'Taiwan', dialCode: '886', flag: '🇹🇼'),
  DialCountry(name: 'Tajikistan', dialCode: '992', flag: '🇹🇯'),
  DialCountry(name: 'Thailand', dialCode: '66', flag: '🇹🇭'),
  DialCountry(name: 'Togo', dialCode: '228', flag: '🇹🇬'),
  DialCountry(name: 'Tunisia', dialCode: '216', flag: '🇹🇳'),
  DialCountry(name: 'Turkey', dialCode: '90', flag: '🇹🇷'),
  DialCountry(name: 'Turkmenistan', dialCode: '993', flag: '🇹🇲'),
  DialCountry(name: 'Uganda', dialCode: '256', flag: '🇺🇬'),
  DialCountry(name: 'Ukraine', dialCode: '380', flag: '🇺🇦'),
  DialCountry(name: 'United Arab Emirates', dialCode: '971', flag: '🇦🇪'),
  DialCountry(name: 'United Kingdom', dialCode: '44', flag: '🇬🇧'),
  DialCountry(name: 'United States', dialCode: '1', flag: '🇺🇸'),
  DialCountry(name: 'Uruguay', dialCode: '598', flag: '🇺🇾'),
  DialCountry(name: 'Uzbekistan', dialCode: '998', flag: '🇺🇿'),
  DialCountry(name: 'Venezuela', dialCode: '58', flag: '🇻🇪'),
  DialCountry(name: 'Vietnam', dialCode: '84', flag: '🇻🇳'),
  DialCountry(name: 'Yemen', dialCode: '967', flag: '🇾🇪'),
  DialCountry(name: 'Zambia', dialCode: '260', flag: '🇿🇲'),
  DialCountry(name: 'Zimbabwe', dialCode: '263', flag: '🇿🇼'),
];

Future<DialCountry?> showCountryDialPicker({
  required BuildContext context,
  DialCountry? selected,
}) {
  return showModalBottomSheet<DialCountry>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.palette.sheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _CountryDialSheet(selected: selected),
  );
}

class _CountryDialSheet extends StatefulWidget {
  final DialCountry? selected;
  const _CountryDialSheet({this.selected});

  @override
  State<_CountryDialSheet> createState() => _CountryDialSheetState();
}

class _CountryDialSheetState extends State<_CountryDialSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final query = _q.trim().toLowerCase();
    final rows = [
      for (final c in kDialCountries)
        if (query.isEmpty ||
            c.name.toLowerCase().contains(query) ||
            c.dialCode.contains(query) ||
            '+${c.dialCode}'.contains(query))
          c,
    ];
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: palette.divider,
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
                color: palette.text,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  hintText: 'Search country or code',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: palette.page,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: rows.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  color: palette.divider,
                ),
                itemBuilder: (_, i) {
                  final c = rows[i];
                  final active =
                      widget.selected?.dialCode == c.dialCode &&
                      widget.selected?.name == c.name;
                  return ListTile(
                    leading: Text(c.flag, style: const TextStyle(fontSize: 22)),
                    title: Text(
                      c.name,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                        color: palette.text,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '+${c.dialCode}',
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w600,
                            color: palette.muted,
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.check_circle,
                            color: AppColors.primary,
                          ),
                        ],
                      ],
                    ),
                    onTap: () => Navigator.pop(context, c),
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
