import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../math_toolkit/presentation/math_common.dart';
import 'explorer_quiz.dart';
import 'model_viewer.dart';

class ClimateState {
  final double deforestation;
  final double pollution;
  final double rainfall;
  final double warming;

  const ClimateState({
    this.deforestation = 10,
    this.pollution = 15,
    this.rainfall = 1000,
    this.warming = 0.5,
  });

  double get drought => ((700 - rainfall) / 700).clamp(0.0, 1.0);
  double get flood => ((rainfall - 1600) / 1400).clamp(0.0, 1.0);
  double get heat => (warming / 5).clamp(0.0, 1.0);

  double get biodiversity =>
      (100 -
              deforestation * 0.45 -
              pollution * 0.20 -
              heat * 20 -
              drought * 25 -
              flood * 12)
          .clamp(0.0, 100.0);

  double get water =>
      (100 -
              drought * 65 -
              pollution * 0.25 -
              deforestation * 0.15 -
              heat * 12 -
              flood * 15)
          .clamp(0.0, 100.0);

  double get community =>
      (100 -
              pollution * 0.35 -
              heat * 25 -
              drought * 30 -
              flood * 35 -
              deforestation * 0.12)
          .clamp(0.0, 100.0);

  double get carbon =>
      (100 - deforestation * 0.8 - heat * 10 - drought * 10).clamp(0.0, 100.0);

  Set<String> get hidden {
    final removed = (deforestation / 100 * 14).round();
    return {
      for (var i = 0; i < 14; i++)
        if (i < removed) 'trees_$i' else 'stumps_$i',
      if (pollution < 30) 'pollution',
      if (rainfall < 1400) 'rain',
      if (rainfall < 2000) 'water',
      if (rainfall >= 500 && warming < 3.5) 'dry',
    };
  }
}

class ClimateScreen extends StatefulWidget {
  const ClimateScreen({super.key});

  @override
  State<ClimateScreen> createState() => _ClimateScreenState();
}

class _ClimateScreenState extends State<ClimateScreen> {
  ClimateState _s = const ClimateState();
  String _preset = 'Balanced';
  Timer? _timeline;
  double _progress = 0;
  ClimateState _from = const ClimateState();
  ClimateState _to = const ClimateState(
    deforestation: 85,
    pollution: 75,
    rainfall: 350,
    warming: 4,
  );
  bool _restoring = false;

  void _stopTimeline() {
    _timeline?.cancel();
    _timeline = null;
  }

  void _toggleTimeline() {
    if (_timeline != null) {
      setState(_stopTimeline);
      return;
    }
    setState(() {
      if (_progress >= 1) {
        _restoring = !_restoring;
        _from = _s;
        _to = _restoring
            ? const ClimateState(
                deforestation: 0,
                pollution: 10,
                rainfall: 1000,
                warming: .5,
              )
            : const ClimateState(
                deforestation: 85,
                pollution: 75,
                rainfall: 350,
                warming: 4,
              );
        _progress = 0;
      } else if (_progress == 0) {
        _from = _s;
      }
      _preset = '';
      _timeline = Timer.periodic(const Duration(milliseconds: 80), (_) {
        if (!mounted) return;
        setState(() {
          _progress = (_progress + .008).clamp(0.0, 1.0);
          final t = Curves.easeInOut.transform(_progress);
          double mix(double a, double b) => a + (b - a) * t;
          _s = ClimateState(
            deforestation: mix(_from.deforestation, _to.deforestation),
            pollution: mix(_from.pollution, _to.pollution),
            rainfall: mix(_from.rainfall, _to.rainfall),
            warming: mix(_from.warming, _to.warming),
          );
          if (_progress >= 1) _stopTimeline();
        });
      });
    });
  }

  @override
  void dispose() {
    _stopTimeline();
    super.dispose();
  }

  void _set({
    double? deforestation,
    double? pollution,
    double? rainfall,
    double? warming,
  }) {
    setState(() {
      _stopTimeline();
      _progress = 0;
      _restoring = false;
      _preset = '';
      _s = ClimateState(
        deforestation: deforestation ?? _s.deforestation,
        pollution: pollution ?? _s.pollution,
        rainfall: rainfall ?? _s.rainfall,
        warming: warming ?? _s.warming,
      );
    });
  }

  Widget _slider(
    String label,
    String display,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: mathText(context, size: 13))),
              Text(
                display,
                style: mathText(
                  context,
                  size: 13,
                  weight: FontWeight.w700,
                  color: mathAccent(context),
                ),
              ),
            ],
          ),
          Slider(
            value: value,
            min: min,
            max: max,
            activeColor: AppColors.primary,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _indicator(String label, double value) {
    final color = value >= 70
        ? const Color(0xFF2E7D32)
        : value >= 40
        ? const Color(0xFFEF8F00)
        : const Color(0xFFC62828);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: mathText(context, size: 13))),
              Text(
                '${value.round()}/100',
                style: mathText(context, size: 12, color: color),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: value / 100,
            minHeight: 7,
            color: color,
            backgroundColor: context.palette.chip,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final effects = <(IconData, String)>[
      if (_s.deforestation >= 30)
        (
          Icons.forest_rounded,
          'Removing trees destroys habitats, increases soil erosion and releases stored carbon.',
        ),
      if (_s.pollution >= 30)
        (
          Icons.factory_rounded,
          'Air and water pollution harm human health and reduce the quality of habitats.',
        ),
      if (_s.drought > 0)
        (
          Icons.water_drop_outlined,
          'Low rainfall causes drought, reducing drinking water and crop yields.',
        ),
      if (_s.flood > 0)
        (
          Icons.flood_rounded,
          'Very heavy rainfall can flood homes and farmland and contaminate water supplies.',
        ),
      if (_s.warming >= 2)
        (
          Icons.thermostat_rounded,
          'Higher temperatures increase heat stress, evaporation and the risk of wildfires.',
        ),
    ];
    if (effects.isEmpty) {
      effects.add((
        Icons.eco_rounded,
        'Forests, clean air and moderate rainfall support wildlife, farming and a healthy community.',
      ));
    }

    return MathPage(
      title: mt(context, 'Mabadiliko ya tabianchi', 'Climate Change Simulator'),
      actions: [
        IconButton(
          tooltip: mt(context, 'Anza upya', 'Reset'),
          onPressed: () => setState(() {
            _stopTimeline();
            _progress = 0;
            _restoring = false;
            _s = const ClimateState();
            _preset = 'Balanced';
          }),
          icon: const Icon(Icons.restart_alt_rounded, color: Colors.white),
        ),
      ],
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: MathTabs(
            options: const ['Balanced', 'Drought', 'Flooding', 'Deforestation'],
            value: _preset,
            onChanged: (v) => setState(() {
              _stopTimeline();
              _progress = 0;
              _restoring = false;
              _preset = v;
              _s = switch (v) {
                'Drought' => const ClimateState(
                  deforestation: 35,
                  pollution: 25,
                  rainfall: 250,
                  warming: 3,
                ),
                'Flooding' => const ClimateState(
                  deforestation: 40,
                  pollution: 30,
                  rainfall: 2700,
                  warming: 2,
                ),
                'Deforestation' => const ClimateState(
                  deforestation: 85,
                  pollution: 55,
                  rainfall: 800,
                  warming: 2.5,
                ),
                _ => const ClimateState(),
              };
            }),
          ),
        ),
        const SizedBox(height: 12),
        ModelViewer(
          model: 'climate',
          title: mt(context, 'Mfumo wa mazingira', 'Ecosystem'),
          hidden: _s.hidden,
        ),
        MathCard(
          title: mt(context, 'Mabadiliko kwa muda', 'Change over time'),
          children: [
            Text(
              _restoring
                  ? mt(
                      context,
                      'Angalia mazingira yakirejea baada ya kupanda miti na kupunguza uchafuzi.',
                      'Watch the environment recover as forests return and pollution decreases.',
                    )
                  : mt(
                      context,
                      'Angalia jinsi ukataji miti, uchafuzi na ongezeko la joto vinavyobadilisha mazingira.',
                      'Watch how deforestation, pollution and warming gradually change this ecosystem.',
                    ),
              style: mathText(context, size: 12.5, weight: FontWeight.w500),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  '${mt(context, 'Mwaka', 'Year')} ${(_progress * 50).round()}',
                  style: mathText(context, size: 12),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 5,
                    color: AppColors.primary,
                    backgroundColor: p.chip,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 10),
                Text('50', style: mathText(context, size: 12, color: p.muted)),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: _toggleTimeline,
              icon: Icon(
                _timeline != null
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
              ),
              label: Text(
                _timeline != null
                    ? mt(context, 'Sitisha', 'Pause')
                    : _progress >= 1
                    ? (_restoring
                          ? mt(
                              context,
                              'Cheza tena',
                              'Play environmental decline',
                            )
                          : mt(context, 'Onyesha urejeshaji', 'Play recovery'))
                    : _progress > 0
                    ? mt(context, 'Endelea', 'Continue')
                    : mt(context, 'Cheza mabadiliko', 'Play changes'),
              ),
            ),
          ],
        ),
        MathCard(
          title: mt(context, 'Badilisha mazingira', 'Adjust conditions'),
          children: [
            _slider(
              mt(context, 'Ukataji miti', 'Deforestation'),
              '${_s.deforestation.round()}%',
              _s.deforestation,
              0,
              100,
              (v) => _set(deforestation: v),
            ),
            _slider(
              mt(context, 'Uchafuzi', 'Pollution'),
              '${_s.pollution.round()}%',
              _s.pollution,
              0,
              100,
              (v) => _set(pollution: v),
            ),
            _slider(
              mt(context, 'Mvua kwa mwaka', 'Annual rainfall'),
              '${_s.rainfall.round()} mm',
              _s.rainfall,
              0,
              3000,
              (v) => _set(rainfall: v),
            ),
            _slider(
              mt(context, 'Ongezeko la joto', 'Temperature increase'),
              '+${_s.warming.toStringAsFixed(1)} °C',
              _s.warming,
              0,
              5,
              (v) => _set(warming: v),
            ),
          ],
        ),
        MathCard(
          title: mt(context, 'Matokeo', 'Impact'),
          children: [
            _indicator(
              mt(context, 'Bioanuai', 'Biodiversity'),
              _s.biodiversity,
            ),
            _indicator(
              mt(context, 'Maji safi', 'Water availability and quality'),
              _s.water,
            ),
            _indicator(
              mt(context, 'Ustawi wa jamii', 'Community well-being'),
              _s.community,
            ),
            _indicator(
              mt(context, 'Uhifadhi wa kaboni', 'Carbon stored by forests'),
              _s.carbon,
            ),
            for (final e in effects)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(e.$1, size: 19, color: mathAccent(context)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        e.$2,
                        style: mathText(
                          context,
                          size: 13,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        MathCard(
          title: mt(
            context,
            'Hatua za kupunguza athari',
            'Ways to reduce the impact',
          ),
          children: [
            Text(
              'Plant and protect trees, use cleaner energy, reduce waste, collect rainwater and restore wetlands. '
              'Protecting forests helps rebuild habitats and store carbon.',
              style: mathText(context, size: 13, weight: FontWeight.w500),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _stopTimeline();
                _progress = 0;
                _restoring = false;
                _s = ClimateState(
                  deforestation: 0,
                  pollution: math.min(_s.pollution, 10),
                  rainfall: _s.rainfall,
                  warming: math.min(_s.warming, 1),
                );
                _preset = '';
              }),
              icon: const Icon(Icons.eco_rounded),
              label: Text(
                mt(context, 'Rejesha mazingira', 'Restore environment'),
              ),
            ),
          ],
        ),
        ExplorerQuiz(
          generate: () {
            const questions = [
              QuizQuestion(
                question: 'Which gas do trees absorb from the atmosphere?',
                answer: 'Carbon dioxide',
                options: ['Carbon dioxide', 'Helium', 'Hydrogen', 'Argon'],
                explanation: 'Trees use carbon dioxide during photosynthesis and store carbon.',
              ),
              QuizQuestion(
                question: 'What is a common result of very low rainfall?',
                answer: 'Drought',
                options: [
                  'Drought',
                  'Flooding',
                  'Coral growth',
                  'Glacier growth',
                ],
                explanation: 'Long periods of low rainfall reduce water for people, animals and crops.',
              ),
              QuizQuestion(
                question: 'Which action helps reduce greenhouse gas emissions?',
                answer: 'Using solar and wind energy',
                options: [
                  'Using solar and wind energy',
                  'Burning more coal',
                  'Cutting down forests',
                  'Increasing waste',
                ],
                explanation: 'Solar and wind power generate electricity without burning fossil fuels.',
              ),
            ];
            return questions[math.Random().nextInt(questions.length)];
          },
        ),
        Text(
          mt(
            context,
            'Huu ni mfano rahisi wa kujifunzia, si utabiri wa kisayansi.',
            'This is a simplified educational model, not a scientific forecast.',
          ),
          style: mathText(context, size: 11, color: p.muted),
        ),
      ],
    );
  }
}
