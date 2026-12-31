import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import 'math_common.dart';

Future<List<Map<String, dynamic>>> loadPeriodicTable(
  BuildContext context,
) async {
  final raw = await DefaultAssetBundle.of(context)
      .loadString('assets/data/periodic_table.json');
  return (jsonDecode(raw) as List)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
}

Color elementColor(String category) {
  if (category.contains('alkali metal')) return const Color(0xFFE57373);
  if (category.contains('alkaline')) return const Color(0xFFFFB74D);
  if (category.contains('transition metal') &&
      !category.contains('post-transition')) {
    return const Color(0xFF64B5F6);
  }
  if (category.contains('post-transition')) return const Color(0xFF4DB6AC);
  if (category.contains('metalloid')) return const Color(0xFF81C784);
  if (category.contains('noble')) return const Color(0xFFBA68C8);
  if (category.contains('nonmetal')) return const Color(0xFFFFD54F);
  if (category.contains('lanthanide')) return const Color(0xFFF06292);
  if (category.contains('actinide')) return const Color(0xFF9575CD);
  return const Color(0xFFB0BEC5);
}

class PeriodicTableScreen extends StatefulWidget {
  const PeriodicTableScreen({super.key});

  @override
  State<PeriodicTableScreen> createState() => _PeriodicTableScreenState();
}

class _PeriodicTableScreenState extends State<PeriodicTableScreen> {
  Future<List<Map<String, dynamic>>>? _data;
  final _search = TextEditingController();
  bool _table = true;
  bool _searchOpen = false;
  List<Map<String, dynamic>> _elements = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= loadPeriodicTable(context);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Map<String, dynamic> e) {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return '${e['name']}'.toLowerCase().contains(q) ||
        '${e['s']}'.toLowerCase() == q ||
        '${e['n']}' == q ||
        '${e['cat']}'.toLowerCase().contains(q);
  }

  void _details(Map<String, dynamic> selected, List<Map<String, dynamic>> all) {
    FocusScope.of(context).unfocus();
    var index = all.indexOf(selected);
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.palette.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final p = ctx.palette;
          final e = all[index];
          String val(Object? v) => v == null ? '—' : '$v';
          final rows = <(String, String)>[
            (mt(ctx, 'Namba ya atomiki', 'Atomic number'), val(e['n'])),
            (mt(ctx, 'Uzito wa atomiki', 'Atomic mass'), val(e['mass'])),
            (mt(ctx, 'Kundi', 'Category'), val(e['cat'])),
            (mt(ctx, 'Kipindi', 'Period'), val(e['period'])),
            (mt(ctx, 'Kikundi', 'Group'), val(e['group'])),
            (mt(ctx, 'Bloku', 'Block'), val(e['block'])),
            (mt(ctx, 'Hali', 'State at room temperature'), val(e['phase'])),
            (
              mt(ctx, 'Mpangilio wa elektroni', 'Electron configuration'),
              val(e['config']),
            ),
            (
              mt(ctx, 'Magamba ya elektroni', 'Electron shells'),
              (e['shells'] as List).join(', '),
            ),
            ('Electronegativity', val(e['en'])),
          ];
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.78,
            minChildSize: 0.4,
            maxChildSize: 0.92,
            builder: (_, controller) => ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: p.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: elementColor('${e['cat']}'),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${e['s']}',
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${e['name']}',
                            style: mathText(
                              ctx,
                              size: 20,
                              weight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${e['cat']}',
                            style: mathText(
                              ctx,
                              size: 12,
                              weight: FontWeight.w500,
                              color: p.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: mt(ctx, 'Funga', 'Close'),
                      onPressed: () => Navigator.pop(ctx),
                      icon: Icon(Icons.close_rounded, color: p.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                MathTable(
                  firstHeader: mt(ctx, 'Sifa', 'Property'),
                  secondHeader: mt(ctx, 'Thamani', 'Value'),
                  rows: rows,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: index > 0
                            ? () => setSheet(() => index--)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                        label: Text(
                          index > 0 ? '${all[index - 1]['name']}' : '',
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: mathAccent(ctx),
                          side: BorderSide(color: p.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: index < all.length - 1
                            ? () => setSheet(() => index++)
                            : null,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: mathAccent(ctx),
                          side: BorderSide(color: p.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                index < all.length - 1
                                    ? '${all[index + 1]['name']}'
                                    : '',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _tile(Map<String, dynamic> e, {bool large = false}) {
    final match = _matches(e);
    return Opacity(
      opacity: match ? 1 : 0.2,
      child: Material(
        color: elementColor('${e['cat']}'),
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => _details(e, _elements),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${e['n']}',
                    style: const TextStyle(fontSize: 9, color: Colors.black87),
                  ),
                  Text(
                    '${e['s']}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.black,
                    ),
                  ),
                  if (large)
                    Text(
                      '${e['name']}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.black87,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _data,
      builder: (context, snapshot) {
        final elements = snapshot.data ?? [];
        _elements = elements;
        const cell = 46.0;
        const gap = 3.0;
        final filtered = elements.where(_matches).toList();
        final q = _search.text.trim().toLowerCase();
        if (q.isNotEmpty) {
          int rank(Map<String, dynamic> e) {
            if ('${e['s']}'.toLowerCase() == q ||
                '${e['name']}'.toLowerCase() == q ||
                '${e['n']}' == q) {
              return 0;
            }
            if ('${e['name']}'.toLowerCase().startsWith(q)) return 1;
            return 2;
          }

          final order = {
            for (var i = 0; i < filtered.length; i++) filtered[i]['n']: i,
          };
          filtered.sort((a, b) {
            final r = rank(a).compareTo(rank(b));
            return r != 0 ? r : order[a['n']]!.compareTo(order[b['n']]!);
          });
        }
        return MathPage(
          title: mt(context, 'Jedwali la elementi', 'Periodic Table'),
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
            IconButton(
              tooltip: _table
                  ? mt(context, 'Orodha', 'List view')
                  : mt(context, 'Jedwali', 'Table view'),
              onPressed: () => setState(() => _table = !_table),
              icon: Icon(
                _table ? Icons.grid_view_rounded : Icons.table_chart_outlined,
                color: Colors.white,
              ),
            ),
          ],
          children: [
            if (_searchOpen)
              MathSearchField(
                controller: _search,
                hint: mt(
                  context,
                  'Tafuta elementi, alama au namba',
                  'Search element, symbol or number',
                ),
                onChanged: (_) => setState(() {}),
              ),
            if (_searchOpen &&
                _table &&
                _search.text.trim().isNotEmpty &&
                snapshot.hasData) ...[
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    mt(context, 'Hakuna elementi', 'No elements found'),
                    style: mathText(context, size: 13, color: p.muted),
                  ),
                )
              else ...[
                SizedBox(
                  height: 64,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, i) => SizedBox(
                      width: 76,
                      child: _tile(filtered[i], large: true),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
            ],
            if (snapshot.hasError)
              MathResult(error: '${snapshot.error}')
            else if (!snapshot.hasData)
              const Center(child: CircularProgressIndicator())
            else if (_table) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: 18 * (cell + gap),
                  height: 10 * (cell + gap),
                  child: Stack(
                    children: [
                      for (final e in elements)
                        Positioned(
                          left: ((e['x'] as num).toInt() - 1) * (cell + gap),
                          top: ((e['y'] as num).toInt() - 1) * (cell + gap),
                          width: cell,
                          height: cell,
                          child: _tile(e),
                        ),
                    ],
                  ),
                ),
              ),
            ] else if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    mt(context, 'Hakuna elementi', 'No elements found'),
                    style: TextStyle(color: p.muted),
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                ),
                itemBuilder: (_, i) => _tile(filtered[i], large: true),
              ),
            const SizedBox(height: 16),
            MathCard(
              title: mt(context, 'Makundi', 'Categories'),
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    for (final category in const [
                      'alkali metal',
                      'alkaline earth metal',
                      'transition metal',
                      'post-transition metal',
                      'metalloid',
                      'diatomic nonmetal',
                      'noble gas',
                      'lanthanide',
                      'actinide',
                    ])
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: elementColor(category),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            category == 'diatomic nonmetal'
                                ? 'nonmetal'
                                : category,
                            style: TextStyle(fontSize: 12, color: p.text),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
