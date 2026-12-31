import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../math_toolkit/presentation/math_common.dart';
import '../data/explorer_content.dart';
import 'explorer_screen.dart';
import 'model_viewer.dart';
import 'world_globe.dart';
import 'explorer_quiz.dart';

import 'dart:math' as math;

class AtlasCountry {
  final String name;
  final String continent;
  final double lat, lon;
  final List<List<Offset>> rings;

  AtlasCountry(Map<String, dynamic> j)
    : name = '${j['name']}',
      continent = '${j['continent']}',
      lat = (j['lat'] as num).toDouble(),
      lon = (j['lon'] as num).toDouble(),
      rings = [
        for (final r in j['rings'] as List)
          [
            for (final p in r as List)
              Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()),
          ],
      ];

  bool contains(double longitude, double latitude) {
    for (final r in rings) {
      var inside = false;
      for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
        final a = r[i], b = r[j];
        if ((a.dy > latitude) != (b.dy > latitude) &&
            longitude <
                (b.dx - a.dx) * (latitude - a.dy) / (b.dy - a.dy) + a.dx) {
          inside = !inside;
        }
      }
      if (inside) return true;
    }
    return false;
  }
}

const _continentColors = <String, Color>{
  'Africa': Color(0xFFE6B96D),
  'Asia': Color(0xFFB9A3D8),
  'Europe': Color(0xFFE59A91),
  'North America': Color(0xFF8DBF91),
  'South America': Color(0xFF70B7A8),
  'Oceania': Color(0xFFD8C66E),
  'Antarctica': Color(0xFFE8EDF0),
};

class GeographyScreen extends StatefulWidget {
  const GeographyScreen({super.key});

  @override
  State<GeographyScreen> createState() => _GeographyScreenState();
}

class _GeographyScreenState extends State<GeographyScreen> {
  late Future<List<AtlasCountry>> _data;
  final _search = TextEditingController();
  final _transform = TransformationController();
  bool _searchOpen = false;
  bool _globe = false;
  bool _grid = true;
  String _continent = 'All';
  AtlasCountry? _selected;
  final _globeKey = GlobalKey<WorldGlobeState>();
  bool _countryTour = false;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  void _showOnGlobe() {
    _globe = true;
  }

  void _startTour() {
    setState(() => _globe = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _globeKey.currentState?.startTour();
    });
  }

  Future<List<AtlasCountry>> _load() async {
    final raw = await rootBundle.loadString('assets/data/world_atlas.json');
    final list = [
      for (final e in jsonDecode(raw) as List)
        AtlasCountry(Map<String, dynamic>.from(e as Map)),
    ];
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  @override
  void dispose() {
    _search.dispose();
    _transform.dispose();
    super.dispose();
  }

  String _coords(AtlasCountry c) {
    final lat = '${c.lat.abs().toStringAsFixed(1)}° ${c.lat >= 0 ? 'N' : 'S'}';
    final lon = '${c.lon.abs().toStringAsFixed(1)}° ${c.lon >= 0 ? 'E' : 'W'}';
    return '$lat, $lon';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MathPage(
      title: mt(context, 'Atlasi ya jiografia', 'Geography Atlas'),
      actions: [
        MathSearchAction(
          open: _searchOpen,
          onPressed: () => setState(() {
            _searchOpen = !_searchOpen;
            if (!_searchOpen) {
              _search.clear();
              FocusScope.of(context).unfocus();
            }
          }),
        ),
      ],
      children: [
        FutureBuilder<List<AtlasCountry>>(
          future: _data,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return MathResult(
                error: mt(context, 'Ramani haikufunguka', 'Unable to load map'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final countries = snapshot.data!;
            final q = _search.text.trim().toLowerCase();
            final matches = countries
                .where(
                  (c) =>
                      (_continent == 'All' || c.continent == _continent) &&
                      (q.isEmpty || c.name.toLowerCase().contains(q)),
                )
                .toList();
            final selected = _selected;
            final culture = selected == null
                ? -1
                : cultureItems.indexWhere(
                    (c) =>
                        c.name.toLowerCase() == selected.name.toLowerCase() ||
                        selected.name.toLowerCase().startsWith(
                          c.name.toLowerCase(),
                        ),
                  );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_searchOpen) ...[
                  MathSearchField(
                    controller: _search,
                    hint: mt(context, 'Tafuta nchi', 'Search countries'),
                    onChanged: (_) => setState(() {}),
                  ),
                  if (q.isNotEmpty)
                    MathCard(
                      children: [
                        if (matches.isEmpty)
                          Text(
                            mt(context, 'Hakuna nchi', 'No countries found'),
                            style: mathText(context, color: p.muted),
                          ),
                        for (final c in matches.take(8))
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(c.name, style: mathText(context)),
                            subtitle: Text(c.continent),
                            onTap: () => setState(() {
                              _selected = c;
                              _continent = 'All';
                              _showOnGlobe();
                              _search.clear();
                              _searchOpen = false;
                              FocusScope.of(context).unfocus();
                            }),
                          ),
                      ],
                    ),
                ],
                MathTabs(
                  options: const ['Map', '3D Globe'],
                  value: _globe ? '3D Globe' : 'Map',
                  onChanged: (v) => setState(() => _globe = v == '3D Globe'),
                ),
                const SizedBox(height: 12),
                if (_globe)
                  WorldGlobe(
                    key: _globeKey,
                    countries: countries,
                    grid: _grid,
                    location: selected != null
                        ? GlobeLocation.country(selected)
                        : _continent != 'All'
                        ? GlobeLocation.continent(_continent)
                        : null,
                    tour: _countryTour
                        ? [
                            for (final c in countries)
                              if (_continent == 'All' ||
                                  c.continent == _continent)
                                GlobeLocation.country(c),
                          ]
                        : [
                            for (final c in continentCenters.keys)
                              GlobeLocation.continent(c),
                          ],
                    onLocation: (location) => setState(() {
                      _selected = location.country;
                      if (location.country == null) {
                        _continent = location.continent;
                      }
                    }),
                  )
                else
                  MathCard(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth;
                            final height = width * 0.85;
                            return SizedBox(
                              width: width,
                              height: height,
                              child: InteractiveViewer(
                                transformationController: _transform,
                                minScale: 1,
                                maxScale: 8,
                                child: GestureDetector(
                                  onTapUp: (d) {
                                    final mapHeight = width / 2;
                                    final top = (height - mapHeight) / 2;
                                    final lon =
                                        d.localPosition.dx / width * 360 - 180;
                                    final lat =
                                        90 -
                                        (d.localPosition.dy - top) /
                                            mapHeight *
                                            180;
                                    AtlasCountry? found;
                                    for (final c in countries) {
                                      if (c.contains(lon, lat)) {
                                        found = c;
                                        break;
                                      }
                                    }
                                    setState(() => _selected = found);
                                  },
                                  child: CustomPaint(
                                    size: Size(width, height),
                                    painter: _AtlasPainter(
                                      countries: countries,
                                      selected: selected,
                                      continent: _continent,
                                      grid: _grid,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          FilterChip(
                            label: Text(
                              mt(
                                context,
                                'Latitudo na longitudo',
                                'Grid lines',
                              ),
                              style: mathText(context, size: 11),
                            ),
                            selected: _grid,
                            showCheckmark: false,
                            side: BorderSide.none,
                            backgroundColor: p.chip,
                            onSelected: (v) => setState(() => _grid = v),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: mt(context, 'Kuza', 'Zoom in'),
                            onPressed: () {
                              final current = _transform.value
                                  .getMaxScaleOnAxis();
                              final next = (current * 1.5).clamp(1.0, 8.0);
                              _zoomMap(next);
                            },
                            icon: const Icon(Icons.add_rounded, size: 20),
                          ),
                          IconButton(
                            tooltip: mt(context, 'Anza upya', 'Reset map'),
                            onPressed: () =>
                                _transform.value = Matrix4.identity(),
                            icon: const Icon(
                              Icons.center_focus_strong_rounded,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                MathCard(
                  title: mt(context, 'Safari ya dunia', 'Animated world tour'),
                  children: [
                    MathTabs(
                      options: const ['Continents', 'Countries'],
                      value: _countryTour ? 'Countries' : 'Continents',
                      onChanged: (v) => setState(() {
                        _countryTour = v == 'Countries';
                        if (!_countryTour) {
                          _continent = 'All';
                          _selected = null;
                        }
                      }),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _countryTour
                          ? mt(
                              context,
                              'Tembelea nchi ${_continent == 'All' ? 'za dunia' : 'za $_continent'} kwenye dunia ya 3D.',
                              'Fly over ${_continent == 'All' ? 'the countries of the world' : 'the countries of $_continent'} on the 3D globe.',
                            )
                          : mt(
                              context,
                              'Tembelea mabara yote saba na ujifunze kuhusu kila bara.',
                              'Fly to all seven continents and learn about each one.',
                            ),
                      style: mathText(
                        context,
                        size: 12.5,
                        weight: FontWeight.w500,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _startTour,
                      icon: const Icon(Icons.flight_takeoff_rounded, size: 18),
                      label: Text(mt(context, 'Anza safari', 'Start tour')),
                    ),
                  ],
                ),
                if (selected != null)
                  MathCard(
                    title: selected.name,
                    children: [
                      MathTable(
                        rows: [
                          (
                            mt(context, 'Bara', 'Continent'),
                            selected.continent,
                          ),
                          (
                            mt(
                              context,
                              'Eneo la katikati',
                              'Approximate location',
                            ),
                            _coords(selected),
                          ),
                          (
                            mt(context, 'Nusu ya dunia', 'Hemisphere'),
                            '${selected.lat >= 0 ? 'Northern' : 'Southern'}, '
                                '${selected.lon >= 0 ? 'Eastern' : 'Western'}',
                          ),
                        ],
                      ),
                      if (culture >= 0) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ExplorerScreen(
                                  kind: ExplorerKind.culture,
                                  initialItem: cultureItems[culture].name,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.public_rounded, size: 18),
                            label: Text(
                              mt(
                                context,
                                'Chunguza utamaduni',
                                'Explore culture',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                MathCard(
                  title: mt(
                    context,
                    'Mabara na nchi',
                    'Continents and countries',
                  ),
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final c in ['All', ..._continentColors.keys])
                          ChoiceChip(
                            avatar: c == 'All'
                                ? null
                                : CircleAvatar(
                                    backgroundColor: _continentColors[c],
                                    radius: 6,
                                  ),
                            label: Text(
                              c == 'All' ? mt(context, 'Zote', 'All') : c,
                            ),
                            selected: _continent == c,
                            showCheckmark: false,
                            side: BorderSide.none,
                            backgroundColor: p.chip,
                            selectedColor: AppColors.primary.withValues(
                              alpha: 0.15,
                            ),
                            labelStyle: mathText(context, size: 11.5),
                            onSelected: (_) => setState(() {
                              _continent = c;
                              _selected = null;
                              if (c != 'All') {
                                _showOnGlobe();
                                _countryTour = true;
                              }
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (_continent != 'All')
                      Text(
                        '${matches.length} ${mt(context, 'nchi na maeneo', 'countries and territories')}',
                        style: mathText(context, size: 12, color: p.muted),
                      ),
                    const SizedBox(height: 8),
                    MathSelect(
                      label: mt(context, 'Chagua nchi', 'Choose a country'),
                      value:
                          selected?.name ??
                          mt(
                            context,
                            'Gusa nchi kwenye ramani',
                            'Select a country',
                          ),
                      options: [for (final c in matches) c.name],
                      onChanged: (name) => setState(() {
                        _selected = countries.firstWhere((c) => c.name == name);
                        _showOnGlobe();
                      }),
                    ),
                  ],
                ),
                MathCard(
                  title: mt(context, 'Mandhari ya dunia', 'Landscapes in 3D'),
                  children: [
                    for (final entry in const [
                      ('Mountains', 'mountains'),
                      ('Volcano', 'volcano'),
                      ('River valley', 'river'),
                      ('Rainforest', 'rainforest'),
                      ('Coral reef', 'reef'),
                    ])
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Icon(
                          Icons.landscape_rounded,
                          color: mathAccent(context),
                        ),
                        title: Text(
                          entry.$1,
                          style: mathText(context, size: 13.5),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _LandscapeScreen(
                              title: entry.$1,
                              model: entry.$2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                ExplorerQuiz(
                  generate: () {
                    final pool = countries
                        .where((c) => continentCenters.containsKey(c.continent))
                        .toList();
                    final c = pool[math.Random().nextInt(pool.length)];
                    return QuizQuestion.from(
                      question: 'Which continent is ${c.name} in?',
                      answer: c.continent,
                      candidates: continentCenters.keys,
                      explanation: '${c.name} is in ${c.continent}.',
                    );
                  },
                ),
                Text(
                  'Map data: Natural Earth',
                  textAlign: TextAlign.center,
                  style: mathText(context, size: 10, color: p.muted),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  void _zoomMap(double scale) {
    final width = MediaQuery.sizeOf(context).width - 64;
    final height = width * 0.85;
    _transform.value = Matrix4.identity()
      ..translateByDouble(
        -width * (scale - 1) / 2,
        -height * (scale - 1) / 2,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1);
  }
}

class _AtlasPainter extends CustomPainter {
  final List<AtlasCountry> countries;
  final AtlasCountry? selected;
  final String continent;
  final bool grid;

  _AtlasPainter({
    required this.countries,
    required this.selected,
    required this.continent,
    required this.grid,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFBFE0F2),
    );
    final mapHeight = size.width / 2;
    final top = (size.height - mapHeight) / 2;
    Offset project(Offset p) => Offset(
      (p.dx + 180) / 360 * size.width,
      top + (90 - p.dy) / 180 * mapHeight,
    );

    if (grid) {
      final line = Paint()
        ..color = const Color(0x557A9BAD)
        ..strokeWidth = 0.6;
      for (var lon = -180; lon <= 180; lon += 30) {
        canvas.drawLine(
          Offset(project(Offset(lon.toDouble(), 0)).dx, 0),
          Offset(project(Offset(lon.toDouble(), 0)).dx, size.height),
          line,
        );
      }
      for (var lat = -60; lat <= 60; lat += 30) {
        final y = project(Offset(0, lat.toDouble())).dy;
        canvas.drawLine(
          Offset(0, y),
          Offset(size.width, y),
          lat == 0
              ? (Paint()
                  ..color = const Color(0xFF397D9E)
                  ..strokeWidth = 1.1)
              : line,
        );
      }
    }

    final border = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;
    for (final c in countries) {
      final path = Path();
      for (final r in c.rings) {
        if (r.isEmpty) continue;
        final first = project(r.first);
        path.moveTo(first.dx, first.dy);
        for (final p in r.skip(1)) {
          final o = project(p);
          path.lineTo(o.dx, o.dy);
        }
        path.close();
      }
      var color = _continentColors[c.continent] ?? const Color(0xFFC5C5B5);
      if (continent != 'All' && c.continent != continent) {
        color = Color.lerp(color, Colors.white, 0.6)!;
      }
      if (identical(c, selected)) color = AppColors.primary;
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawPath(path, border);
    }
    if (selected != null) {
      final point = project(Offset(selected!.lon, selected!.lat));
      canvas.drawCircle(point, 4, Paint()..color = Colors.white);
      canvas.drawCircle(point, 2.5, Paint()..color = AppColors.primary);
    }
  }

  @override
  bool shouldRepaint(covariant _AtlasPainter oldDelegate) =>
      oldDelegate.countries != countries ||
      oldDelegate.selected != selected ||
      oldDelegate.continent != continent ||
      oldDelegate.grid != grid;
}

class _LandscapeScreen extends StatelessWidget {
  final String title;
  final String model;
  const _LandscapeScreen({required this.title, required this.model});

  @override
  Widget build(BuildContext context) {
    const descriptions = {
      'mountains': 'Mountains form through tectonic movement or volcanic activity. Temperature generally decreases as elevation increases.',
      'volcano': 'A volcano forms when magma, ash and gases escape from beneath Earth’s surface. Magma that reaches the surface is called lava.',
      'river': 'Rivers erode, transport and deposit sediment. They shape valleys and provide water for plants, animals and people.',
      'rainforest': 'Rainforests receive abundant rainfall and contain dense layers of vegetation with high biodiversity.',
      'reef': 'Coral reefs are underwater structures built by colonies of coral animals. They support diverse marine life.',
    };
    return MathPage(
      title: title,
      children: [
        ModelViewer(model: model, title: title, height: 380),
        MathCard(
          children: [
            Text(
              descriptions[model] ?? '',
              style: mathText(context, weight: FontWeight.w500),
            ),
          ],
        ),
      ],
    );
  }
}
