import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../data/math_engine.dart';
import 'math_common.dart';

const conversionUnits = <String, Map<String, double>>{
  'Length': {
    'Millimetre (mm)': 0.001,
    'Centimetre (cm)': 0.01,
    'Metre (m)': 1,
    'Kilometre (km)': 1000,
    'Inch (in)': 0.0254,
    'Foot (ft)': 0.3048,
    'Yard (yd)': 0.9144,
    'Mile (mi)': 1609.344,
    'Nautical mile': 1852,
  },
  'Mass': {
    'Milligram (mg)': 0.000001,
    'Gram (g)': 0.001,
    'Kilogram (kg)': 1,
    'Tonne (t)': 1000,
    'Ounce (oz)': 0.028349523125,
    'Pound (lb)': 0.45359237,
    'Stone (st)': 6.35029318,
  },
  'Temperature': {'Celsius (°C)': 1, 'Fahrenheit (°F)': 1, 'Kelvin (K)': 1},
  'Area': {
    'Square centimetre (cm²)': 0.0001,
    'Square metre (m²)': 1,
    'Square kilometre (km²)': 1000000,
    'Hectare (ha)': 10000,
    'Acre': 4046.8564224,
    'Square foot (ft²)': 0.09290304,
  },
  'Volume': {
    'Millilitre (mL)': 0.001,
    'Litre (L)': 1,
    'Cubic metre (m³)': 1000,
    'Cubic centimetre (cm³)': 0.001,
    'US gallon': 3.785411784,
    'Imperial gallon': 4.54609,
    'US cup': 0.2365882365,
  },
  'Time': {
    'Millisecond': 0.001,
    'Second': 1,
    'Minute': 60,
    'Hour': 3600,
    'Day': 86400,
    'Week': 604800,
    'Year (365 days)': 31536000,
  },
  'Speed': {
    'Metre per second (m/s)': 1,
    'Kilometre per hour (km/h)': 1 / 3.6,
    'Mile per hour (mph)': 0.44704,
    'Knot': 1852 / 3600,
  },
  'Energy': {
    'Joule (J)': 1,
    'Kilojoule (kJ)': 1000,
    'Calorie (cal)': 4.184,
    'Kilocalorie (kcal)': 4184,
    'Watt-hour (Wh)': 3600,
    'Kilowatt-hour (kWh)': 3600000,
    'Electronvolt (eV)': 1.602176634e-19,
  },
  'Power': {
    'Watt (W)': 1,
    'Kilowatt (kW)': 1000,
    'Megawatt (MW)': 1000000,
    'Mechanical horsepower': 745.699871582,
  },
  'Pressure': {
    'Pascal (Pa)': 1,
    'Kilopascal (kPa)': 1000,
    'Bar': 100000,
    'Atmosphere (atm)': 101325,
    'Pound per square inch (psi)': 6894.757293,
    'Millimetre of mercury (mmHg)': 133.322387415,
  },
  'Angle': {
    'Degree': 1,
    'Radian': 57.29577951308232,
    'Gradian': 0.9,
    'Turn': 360,
  },
  'Data': {
    'Bit': 0.125,
    'Byte (B)': 1,
    'Kilobyte (KB)': 1000,
    'Megabyte (MB)': 1000000,
    'Gigabyte (GB)': 1000000000,
    'Terabyte (TB)': 1000000000000,
    'Kibibyte (KiB)': 1024,
    'Mebibyte (MiB)': 1048576,
    'Gibibyte (GiB)': 1073741824,
  },
};

double convertUnit(String category, String from, String to, double value) {
  if (category == 'Temperature') {
    final celsius = switch (from) {
      'Fahrenheit (°F)' => (value - 32) * 5 / 9,
      'Kelvin (K)' => value - 273.15,
      _ => value,
    };
    return switch (to) {
      'Fahrenheit (°F)' => celsius * 9 / 5 + 32,
      'Kelvin (K)' => celsius + 273.15,
      _ => celsius,
    };
  }
  final units = conversionUnits[category]!;
  return value * units[from]! / units[to]!;
}

class UnitConverterScreen extends StatefulWidget {
  const UnitConverterScreen({super.key});

  @override
  State<UnitConverterScreen> createState() => _UnitConverterScreenState();
}

class _UnitConverterScreenState extends State<UnitConverterScreen> {
  final _input = TextEditingController(text: '1');
  String _category = 'Length';
  String _from = 'Metre (m)';
  String _to = 'Kilometre (km)';

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  static const _icons = <String, IconData>{
    'Length': Icons.straighten_rounded,
    'Mass': Icons.scale_rounded,
    'Temperature': Icons.thermostat_rounded,
    'Area': Icons.square_foot_rounded,
    'Volume': Icons.water_drop_outlined,
    'Time': Icons.schedule_rounded,
    'Speed': Icons.speed_rounded,
    'Energy': Icons.bolt_rounded,
    'Power': Icons.electric_bolt_rounded,
    'Pressure': Icons.compress_rounded,
    'Angle': Icons.architecture_rounded,
    'Data': Icons.storage_rounded,
  };

  void _selectCategory(String category) {
    if (category == _category) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _category = category;
      final list = conversionUnits[category]!.keys.toList();
      if (category == 'Length') {
        _from = 'Metre (m)';
        _to = 'Kilometre (km)';
      } else {
        _from = list.first;
        _to = list[1];
      }
    });
  }

  Future<void> _pick(
    String title,
    List<String> options,
    String selected,
    ValueChanged<String> onSelected,
  ) async {
    FocusScope.of(context).unfocus();
    final picked = await showAppPickerSheet(
      context: context,
      title: title,
      searchHint: mt(context, 'Tafuta…', 'Search…'),
      options: [
        for (final option in options)
          AppPickerOption(
            id: option,
            label: option,
            selected: option == selected,
          ),
      ],
    );
    if (picked != null && mounted) onSelected(picked.id);
  }

  Widget _unitButton(String value, ValueChanged<String> onChanged) {
    final p = context.palette;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _pick(
        mt(context, 'Chagua kipimo', 'Select unit'),
        conversionUnits[_category]!.keys.toList(),
        value,
        onChanged,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Flexible(
              child: Text(
                value,
                style: mathText(
                  context,
                  size: 13,
                  weight: FontWeight.w700,
                  color: mathAccent(context),
                ),
              ),
            ),
            Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: p.muted),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final units = conversionUnits[_category]!.keys.toList();
    final value = parseNumber(_input.text);
    final p = context.palette;
    String? error;
    if (_input.text.trim().isNotEmpty && value == null) {
      error = mt(context, 'Weka namba sahihi', 'Enter a valid number');
    }
    if (value != null &&
        _category == 'Temperature' &&
        convertUnit(_category, _from, 'Kelvin (K)', value) < -1e-9) {
      error = mt(
        context,
        'Joto haliwezi kuwa chini ya sifuri kamili',
        'Temperature cannot be below absolute zero',
      );
    }
    final valid = value != null && error == null;
    final converted = valid
        ? formatNumber(convertUnit(_category, _from, _to, value))
        : '—';

    return MathPage(
      title: mt(context, 'Kibadilisha vipimo', 'Unit Converter'),
      actions: [
        IconButton(
          tooltip: mt(context, 'Aina zote', 'All categories'),
          onPressed: () => _pick(
            mt(context, 'Aina', 'Category'),
            conversionUnits.keys.toList(),
            _category,
            _selectCategory,
          ),
          icon: const Icon(Icons.grid_view_rounded, color: Colors.white),
        ),
      ],
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final category in conversionUnits.keys)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    color: category == _category ? AppColors.primary : p.chip,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _selectCategory(category),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _icons[category],
                              size: 17,
                              color: category == _category
                                  ? Colors.white
                                  : mathAccent(context),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              category,
                              style: mathText(
                                context,
                                size: 12,
                                weight: FontWeight.w700,
                                color: category == _category
                                    ? Colors.white
                                    : p.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        MathCard(
          title: _category,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.chip,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _unitButton(
                          _from,
                          (v) => setState(() => _from = v),
                        ),
                      ),
                      Text(
                        mt(context, 'Kutoka', 'From'),
                        style: mathText(context, size: 11, color: p.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _input,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    cursorColor: AppColors.primary,
                    style: mathText(context, size: 28, weight: FontWeight.w700),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 6),
                      hintText: mt(context, 'Weka thamani', 'Enter value'),
                      hintStyle: mathText(context, size: 22, color: p.muted),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: Center(
                child: Material(
                  color: AppColors.primary.withValues(
                    alpha: p.isDark ? 0.3 : 0.08,
                  ),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() {
                      final old = _from;
                      _from = _to;
                      _to = old;
                    }),
                    child: Tooltip(
                      message: mt(context, 'Badilisha', 'Swap units'),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          Icons.swap_vert_rounded,
                          size: 20,
                          color: mathAccent(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(
                  alpha: p.isDark ? 0.25 : 0.06,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _unitButton(_to, (v) => setState(() => _to = v)),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: valid
                            ? () => copyMath(context, '$converted $_to')
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.copy_rounded,
                            size: 17,
                            color: p.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: SelectableText(
                      converted,
                      style: mathText(
                        context,
                        size: 28,
                        weight: FontWeight.w700,
                        color: mathAccent(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (error != null) MathResult(error: error),
        if (valid)
          MathCard(
            title: mt(context, 'Vipimo vyote', 'All units'),
            children: [
              for (var i = 0; i < units.length; i++) ...[
                if (i > 0) Divider(height: 1, thickness: 0.8, color: p.border),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _to = units[i]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            units[i],
                            style: mathText(
                              context,
                              size: 13,
                              weight: units[i] == _to
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: units[i] == _to
                                  ? mathAccent(context)
                                  : p.muted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            formatNumber(
                              convertUnit(_category, _from, units[i], value),
                            ),
                            textAlign: TextAlign.right,
                            style: mathText(
                              context,
                              size: 13.5,
                              weight: FontWeight.w700,
                              color: units[i] == _to
                                  ? mathAccent(context)
                                  : p.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}
