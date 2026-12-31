import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../math_toolkit/presentation/math_common.dart';
import '../../notebook/notebook_screen.dart';
import '../data/explorer_content.dart';
import '../data/simulation.dart';
import 'explorer_quiz.dart';
import 'model_viewer.dart';

enum ExplorerKind { space, body, trips, culture }

class ExplorerScreen extends StatefulWidget {
  final ExplorerKind kind;
  final String? initialItem;
  const ExplorerScreen({super.key, required this.kind, this.initialItem});

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  final _search = TextEditingController();
  bool _searchOpen = false;
  String _category = 'All';
  int _selected = 0;
  int _stop = 0;
  String _bodyLayer = 'Overview';
  final _scroll = ScrollController();
  bool _journey = false;

  List<ExplorerItem> get _items => switch (widget.kind) {
    ExplorerKind.space => spaceItems,
    ExplorerKind.body => bodyItems,
    ExplorerKind.trips => fieldTripItems,
    ExplorerKind.culture => cultureItems,
  };

  @override
  void initState() {
    super.initState();
    final index = _items.indexWhere((e) => e.name == widget.initialItem);
    if (index >= 0) _selected = index;
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _title => switch (widget.kind) {
    ExplorerKind.space => mt(context, 'Uchunguzi wa anga', 'Space Explorer'),
    ExplorerKind.body => mt(
      context,
      'Mwili wa binadamu',
      'Human Body Explorer',
    ),
    ExplorerKind.trips => mt(
      context,
      'Safari za mtandaoni',
      'Virtual Field Trips',
    ),
    ExplorerKind.culture => mt(
      context,
      'Utamaduni wa dunia',
      'World Culture Explorer',
    ),
  };

  void _select(int index) {
    FocusScope.of(context).unfocus();
    setState(() {
      _selected = index;
      _stop = 0;
      _bodyLayer = 'Overview';
      _journey = false;
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  static const _organParts = {
    'brain': 'Brain',
    'heart': 'Heart',
    'lungs': 'Lungs',
    'liver': 'Liver',
    'stomach': 'Stomach',
    'intestines': 'Intestines',
    'kidneys': 'Kidneys',
    'skeleton': 'Skeleton',
    'muscles': 'Muscles',
  };

  Set<String> _hidden(ExplorerItem item) {
    if (widget.kind != ExplorerKind.body || item.model != 'human_body') {
      return const {};
    }
    final organs = {
      'brain',
      'heart',
      'lungs',
      'liver',
      'stomach',
      'intestines',
      'kidneys',
    };
    if (item.name != 'Complete body') {
      final target = item.name.toLowerCase();
      return {'muscles', ...organs.where((o) => o != target)};
    }
    return switch (_bodyLayer) {
      'Skeleton' => {'muscles', ...organs},
      'Muscles' => {'skeleton', ...organs},
      'Organs' => {'muscles'},
      _ => {'muscles'},
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final item = _items[_selected];
    final q = _search.text.trim().toLowerCase();
    final categories = [
      'All',
      ...{for (final e in _items) e.category},
    ];
    final filtered = [
      for (var i = 0; i < _items.length; i++)
        if ((_category == 'All' || _items[i].category == _category) &&
            (q.isEmpty ||
                _items[i].name.toLowerCase().contains(q) ||
                _items[i].category.toLowerCase().contains(q) ||
                _items[i].description.toLowerCase().contains(q)))
          i,
    ];

    return NotificationListener<ScrollNotification>(
      onNotification: (_) => false,
      child: _ExplorerPage(
        controller: _scroll,
        title: _title,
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
            tooltip: mt(context, 'Andika maelezo', 'Take a note'),
            onPressed: () =>
                openNotebookEditor(context, initialTitle: item.name),
            icon: const Icon(Icons.edit_note_rounded, color: Colors.white),
          ),
        ],
        children: [
          if (_searchOpen)
            MathSearchField(
              controller: _search,
              hint: mt(context, 'Tafuta…', 'Search…'),
              onChanged: (_) => setState(() {}),
            ),
          if (_searchOpen && q.isNotEmpty) ...[
            _list(filtered),
            const SizedBox(height: 12),
          ],
          if (widget.kind == ExplorerKind.body &&
              item.name == 'Complete body') ...[
            MathTabs(
              options: const ['Overview', 'Skeleton', 'Muscles', 'Organs'],
              value: _bodyLayer,
              onChanged: (v) => setState(() => _bodyLayer = v),
            ),
            const SizedBox(height: 12),
          ],
          ModelViewerFor(
            item: item,
            hidden: _hidden(item),
            dark: widget.kind == ExplorerKind.space,
            autoPlay: _journey,
            labels: _bodyLabels(item),
            onTourComplete: _journey
                ? () {
                    final sequence = [
                      for (var i = 0; i < _items.length; i++)
                        if (_category == 'All' ||
                            _items[i].category == _category)
                          i,
                    ];
                    if (sequence.isEmpty) return;
                    final current = sequence.indexOf(_selected);
                    setState(() {
                      _selected = sequence[(current + 1) % sequence.length];
                      _stop = 0;
                      _bodyLayer = 'Overview';
                    });
                  }
                : null,
            onPartTap:
                widget.kind == ExplorerKind.body && item.name == 'Complete body'
                ? (part) {
                    final name = _organParts[part];
                    final index = _items.indexWhere((e) => e.name == name);
                    if (index >= 0) _select(index);
                  }
                : null,
          ),
          MathCard(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppColors.primary,
                secondary: Icon(
                  Icons.route_rounded,
                  color: mathAccent(context),
                ),
                title: Text(
                  mt(context, 'Safari ya moja kwa moja', 'Automatic journey'),
                  style: mathText(context, size: 13.5),
                ),
                subtitle: Text(
                  mt(
                    context,
                    'Tembelea kila kitu kwa mpangilio',
                    'Move through every item in this collection',
                  ),
                  style: mathText(
                    context,
                    size: 11.5,
                    weight: FontWeight.w500,
                    color: p.muted,
                  ),
                ),
                value: _journey,
                onChanged: (v) => setState(() => _journey = v),
              ),
            ],
          ),
          MathCard(
            title: '${item.flag.isEmpty ? '' : '${item.flag} '}${item.name}',
            children: [
              Text(
                item.description,
                style: mathText(
                  context,
                  size: 13.5,
                  weight: FontWeight.w500,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 14),
              MathTable(rows: item.facts),
            ],
          ),
          if (item.flagModel.isNotEmpty)
            _FlagCard(key: ValueKey(item.name), item: item),
          if (item.tour.isNotEmpty)
            MathCard(
              title: mt(
                context,
                'Kituo ${_stop + 1} kati ya ${item.tour.length}',
                'Tour stop ${_stop + 1} of ${item.tour.length}',
              ),
              children: [
                LinearProgressIndicator(
                  value: (_stop + 1) / item.tour.length,
                  color: AppColors.primary,
                  backgroundColor: p.chip,
                  borderRadius: BorderRadius.circular(4),
                  minHeight: 5,
                ),
                const SizedBox(height: 14),
                Text(
                  item.tour[_stop],
                  style: mathText(context, size: 14, weight: FontWeight.w500),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: _stop == 0
                          ? null
                          : () => setState(() => _stop--),
                      child: Text(mt(context, 'Nyuma', 'Previous')),
                    ),
                    const Spacer(),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => setState(() {
                        _stop = (_stop + 1) % item.tour.length;
                      }),
                      child: Text(
                        _stop == item.tour.length - 1
                            ? mt(context, 'Anza upya', 'Restart tour')
                            : mt(context, 'Endelea', 'Next stop'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          if (widget.kind == ExplorerKind.body)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                mt(
                  context,
                  'Modeli hizi ni za kujifunzia na zimerahisishwa.',
                  'These models are simplified for learning.',
                ),
                style: mathText(context, size: 11, color: p.muted),
              ),
            ),
          ExplorerQuiz(generate: _question),
          if (!_searchOpen || q.isEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 10),
              child: Text(
                mt(context, 'Chunguza', 'Explore'),
                style: mathText(context, size: 15, weight: FontWeight.w700),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final c in categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          c == 'All' ? mt(context, 'Zote', 'All') : c,
                        ),
                        selected: c == _category,
                        showCheckmark: false,
                        selectedColor: AppColors.primary,
                        backgroundColor: p.chip,
                        side: BorderSide.none,
                        labelStyle: mathText(
                          context,
                          size: 12,
                          color: c == _category ? Colors.white : p.text,
                        ),
                        onSelected: (_) => setState(() => _category = c),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _list(filtered),
          ],
        ],
      ),
    );
  }

  List<SceneLabel>? _bodyLabels(ExplorerItem item) {
    if (widget.kind != ExplorerKind.body || item.model != 'human_body') {
      return null;
    }
    final all = simulationFor('human_body').labels;
    if (item.name != 'Complete body') {
      return [
        for (final l in all)
          if (l.part == item.name.toLowerCase()) l,
      ];
    }
    return switch (_bodyLayer) {
      'Skeleton' => simulationFor('skeleton').labels,
      'Muscles' => simulationFor('muscles').labels,
      _ => all,
    };
  }

  QuizQuestion _question() {
    final random = math.Random();
    final item = _items[random.nextInt(_items.length)];
    final fact = item.facts[random.nextInt(item.facts.length)];
    return QuizQuestion.from(
      question: '${item.name}: ${fact.$1}?',
      answer: fact.$2,
      candidates: <String>{
        for (final other in _items)
          for (final f in other.facts)
            if (f.$1 == fact.$1) f.$2,
        for (final other in _items)
          if (other.category == item.category)
            for (final f in other.facts) f.$2,
      }.take(8),
      explanation: item.description,
      random: random,
    );
  }

  Widget _list(List<int> indices) {
    final p = context.palette;
    if (indices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Text(
            mt(context, 'Hakuna matokeo', 'No results found'),
            style: mathText(context, color: p.muted),
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border, width: 0.8),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var j = 0; j < indices.length; j++) ...[
              if (j > 0) Divider(height: 1, color: p.border, indent: 16),
              ListTile(
                dense: true,
                selected: indices[j] == _selected,
                selectedTileColor: AppColors.primary.withValues(alpha: 0.06),
                leading: _items[indices[j]].flag.isNotEmpty
                    ? Text(
                        _items[indices[j]].flag,
                        style: const TextStyle(fontSize: 24),
                      )
                    : Icon(
                        switch (widget.kind) {
                          ExplorerKind.space => Icons.public_rounded,
                          ExplorerKind.body => Icons.accessibility_new_rounded,
                          ExplorerKind.trips => Icons.landscape_rounded,
                          ExplorerKind.culture => Icons.flag_rounded,
                        },
                        color: indices[j] == _selected
                            ? mathAccent(context)
                            : p.muted,
                        size: 22,
                      ),
                title: Text(
                  _items[indices[j]].name,
                  style: mathText(context, size: 13.5),
                ),
                subtitle: Text(
                  _items[indices[j]].category,
                  style: mathText(
                    context,
                    size: 11,
                    weight: FontWeight.w500,
                    color: p.muted,
                  ),
                ),
                trailing: Icon(
                  indices[j] == _selected
                      ? Icons.check_circle_rounded
                      : Icons.chevron_right_rounded,
                  size: 19,
                  color: indices[j] == _selected
                      ? mathAccent(context)
                      : p.muted,
                ),
                onTap: () => _select(indices[j]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ModelViewerFor extends StatelessWidget {
  final ExplorerItem item;
  final Set<String> hidden;
  final bool dark;
  final ValueChanged<String>? onPartTap;
  final VoidCallback? onTourComplete;
  final bool autoPlay;
  final List<SceneLabel>? labels;

  const ModelViewerFor({
    super.key,
    required this.item,
    required this.hidden,
    required this.dark,
    this.onPartTap,
    this.onTourComplete,
    this.autoPlay = false,
    this.labels,
  });

  @override
  Widget build(BuildContext context) => ModelViewer(
    model: item.model,
    title: item.name,
    hidden: hidden,
    dark: dark,
    onPartTap: onPartTap,
    onTourComplete: onTourComplete,
    autoPlay: autoPlay,
    labels: labels,
  );
}

class _FlagCard extends StatefulWidget {
  final ExplorerItem item;
  const _FlagCard({super.key, required this.item});

  @override
  State<_FlagCard> createState() => _FlagCardState();
}

class _FlagCardState extends State<_FlagCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    if (_open) {
      return ModelViewer(
        model: widget.item.flagModel,
        title: '${widget.item.name} flag',
        height: 240,
      );
    }
    return MathCard(
      children: [
        InkWell(
          onTap: () => setState(() => _open = true),
          child: Row(
            children: [
              Text(widget.item.flag, style: const TextStyle(fontSize: 26)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  mt(context, 'Angalia bendera ya 3D', 'View 3D flag'),
                  style: mathText(context),
                ),
              ),
              Icon(Icons.view_in_ar_rounded, color: mathAccent(context)),
            ],
          ),
        ),
      ],
    );
  }
}

class _ExplorerPage extends StatelessWidget {
  final ScrollController controller;
  final String title;
  final List<Widget> actions;
  final List<Widget> children;

  const _ExplorerPage({
    required this.controller,
    required this.title,
    required this.actions,
    required this.children,
  });

  @override
  Widget build(BuildContext context) => MathPage(
    title: title,
    actions: actions,
    scrollController: controller,
    children: children,
  );
}
