import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart';

const _teal = Color(0xFF00897B);
const _orange = Color(0xFFEF6C00);
const _green = Color(0xFF2E7D32);
const _blue = Color(0xFF1565C0);
const _red = Color(0xFFC62828);

Color _statusTone(String status) {
  final t = status.trim().toLowerCase();
  if (t.contains('approv') ||
      t.contains('issu') ||
      t.contains('resolv') ||
      t.contains('paid') ||
      t.contains('complet')) {
    return _green;
  }
  if (t.contains('reject') ||
      t.contains('cancel') ||
      t.contains('overdue') ||
      t.contains('unpaid') ||
      t.contains('lost') ||
      t.contains('damag')) {
    return _red;
  }
  if (t.contains('return') || t.contains('active')) return _teal;
  if (t.contains('pend') || t.contains('open') || t.contains('wait')) {
    return _orange;
  }
  return _blue;
}

/// Store requisitions — `GET/POST /store-requisitions` + section PDFs.
/// Defaults to "My Requests" with compact pastel summary cards at the top.
class TeacherStoreRequisitionsScreen extends StatefulWidget {
  const TeacherStoreRequisitionsScreen({super.key});

  @override
  State<TeacherStoreRequisitionsScreen> createState() =>
      _TeacherStoreRequisitionsScreenState();
}

class _TeacherStoreRequisitionsScreenState
    extends State<TeacherStoreRequisitionsScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  /// 0 = My Requests (default), 1 = My Items, 2 = Incidents
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page('/store-requisitions');
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  String get _pdfSection => switch (_tab) {
    2 => 'my_items',
    3 => 'incidents',
    _ => 'my_requests',
  };

  Future<void> _downloadPdf() async {
    final section = _pdfSection;
    await downloadAndOpen(
      context,
      '/store-requisitions/pdf',
      query: {'section': section},
      filename: 'My_Store_$section',
    );
  }

  String _itemId(Map<String, dynamic> it) =>
      '${asInt(it['itemID'] ?? it['id']) ?? s(it['itemID'])}';

  String _labelId(Map<String, dynamic> lb) =>
      '${asInt(lb['stock_unitID'] ?? lb['id']) ?? s(lb['stock_unitID'])}';

  Future<void> _openRequestSheet() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final items = asMaps(_data?['available_items']);
    final categories = asMaps(_data?['categories']);
    final rules = asMap(_data?['form_rules']);
    final notesMax = asInt(rules['notes_max']) ?? 1000;

    if (items.isEmpty) {
      showAppToast(
        context,
        l.t('Hakuna bidhaa zinazopatikana', 'No items available'),
        error: true,
      );
      return;
    }

    String? categoryId;
    String? categoryName;
    String? itemId;
    String? itemName;
    String? stockUnitId;
    String? labelName;
    String? methodKey;
    String? methodName;
    String? takeKey;
    String? takeName;
    var qty = 1;
    var maxQty = 1;
    String? returnDate;
    var needsReturn = false;
    final notesCtrl = TextEditingController();

    Map<String, dynamic>? findItem(String? id) {
      if (id == null || id.isEmpty) return null;
      for (final it in items) {
        if (_itemId(it) == id) return it;
      }
      return null;
    }

    List<Map<String, dynamic>> filteredItems() {
      if (categoryId == null || categoryId!.isEmpty) return items;
      return items
          .where((it) => '${asInt(it['categoryID'])}' == categoryId)
          .toList();
    }

    List<Map<String, dynamic>> methodsOf(Map<String, dynamic>? label) {
      return asMaps(asMap(label?['take_structure'])['methods']);
    }

    List<Map<String, dynamic>> optionsFor(
      Map<String, dynamic>? label,
      String? method,
    ) {
      final structure = asMap(label?['take_structure']);
      final show = structure['show_method_select'] == true;
      if (!show) {
        final flat = asMaps(label?['take_options']);
        if (flat.isNotEmpty) return flat;
        return asMaps(structure['take_options']);
      }
      for (final m in asMaps(structure['methods'])) {
        if (s(m['key']) == method) return asMaps(m['options']);
      }
      return const [];
    }

    void clearDownstreamFromCategory() {
      itemId = null;
      itemName = null;
      stockUnitId = null;
      labelName = null;
      methodKey = null;
      methodName = null;
      takeKey = null;
      takeName = null;
      qty = 1;
      maxQty = 1;
      needsReturn = false;
      returnDate = null;
    }

    void applyLabel(Map<String, dynamic>? label) {
      if (label == null) {
        stockUnitId = null;
        labelName = null;
        methodKey = null;
        methodName = null;
        takeKey = null;
        takeName = null;
        qty = 1;
        maxQty = 1;
        needsReturn = false;
        returnDate = null;
        return;
      }
      stockUnitId = _labelId(label);
      labelName = [
        s(label['label']),
        s(label['package_unit_display']),
      ].where((e) => e.isNotEmpty).join(' · ');
      needsReturn = label['requires_return_date'] == true ||
          s(label['requisition_status']) == 'can_return';
      final structure = asMap(label['take_structure']);
      final show = structure['show_method_select'] == true;
      final methods = methodsOf(label);
      if (show && methods.isNotEmpty) {
        methodKey = s(methods.first['key']);
        methodName = s(methods.first['label']);
      } else {
        methodKey = null;
        methodName = null;
      }
      final opts = optionsFor(label, methodKey);
      if (opts.isEmpty) {
        takeKey = null;
        takeName = null;
        maxQty = 1;
        qty = 1;
      } else {
        takeKey = s(opts.first['key']);
        takeName = s(opts.first['label']);
        maxQty = asInt(opts.first['max_qty']) ?? 1;
        qty = 1;
      }
    }

    final msg = await showFormSheet(
      context: context,
      title: l.t('Omba bidhaa', 'Request item'),
      submitLabel: l.t('Tuma ombi', 'Submit request'),
      fields: (ctx, set) {
        final selectedItem = findItem(itemId);
        final labels = asMaps(selectedItem?['labels']);
        final selectedLabel = () {
          if (stockUnitId == null) return null;
          for (final lb in labels) {
            if (_labelId(lb) == stockUnitId) return lb;
          }
          return null;
        }();
        final structure = asMap(selectedLabel?['take_structure']);
        final showMethod = structure['show_method_select'] == true;
        final methods = methodsOf(selectedLabel);
        final options = optionsFor(selectedLabel, methodKey);

        return [
          _formSection(ctx, l.t('Chagua bidhaa', 'Choose item')),
          if (categories.isNotEmpty)
            AppSheetField(
              label: l.t('Kategoria ya bidhaa', 'Item category'),
              value: categoryName,
              placeholder: l.t('Chagua kategoria', 'Select category'),
              onTap: () async {
                final p = await pickFromSheet(
                  context: ctx,
                  title: l.t('Kategoria ya bidhaa', 'Item category'),
                  options: [
                    AppPickerOption(id: '', label: l.t('Zote', 'All')),
                    for (final c in categories)
                      AppPickerOption(
                        id: '${asInt(c['categoryID']) ?? ''}',
                        label: s(c['category_name']),
                      ),
                  ],
                );
                if (p == null) return;
                set(() {
                  categoryId = p.id.isEmpty ? null : p.id;
                  categoryName = p.id.isEmpty ? null : p.label;
                  clearDownstreamFromCategory();
                });
              },
            ),
          AppSheetField(
            label: '${l.t('Chagua bidhaa', 'Select item')} *',
            value: itemName,
            placeholder: l.t('Chagua bidhaa', 'Select item'),
            onTap: () async {
              final list = filteredItems();
              if (list.isEmpty) {
                showAppToast(
                  ctx,
                  l.t(
                    'Hakuna bidhaa katika stoo kwa sasa',
                    'No items currently in stock',
                  ),
                  error: true,
                );
                return;
              }
              final p = await pickFromSheet(
                context: ctx,
                title: l.t('Chagua bidhaa', 'Select item'),
                options: [
                  for (final it in list)
                    AppPickerOption(
                      id: _itemId(it),
                      label: s(it['item_name']),
                      subtitle: [
                        s(it['category_name']),
                        if (it['available_labels'] != null)
                          '${it['available_labels']} ${l.t('lebo', 'labels')}',
                      ].where((e) => e.isNotEmpty).join(' · '),
                      icon: Icons.inventory_2_outlined,
                    ),
                ],
              );
              if (p == null) return;
              set(() {
                itemId = p.id;
                itemName = p.label;
                final it = findItem(p.id);
                final labs = asMaps(it?['labels']);
                applyLabel(labs.isEmpty ? null : labs.first);
              });
            },
          ),
          _formHint(
            context,
            l.t(
              'Ni bidhaa zilizopo stoo pekee zinazoonyeshwa.',
              'Only items currently in stock are listed.',
            ),
          ),
          if (itemId != null) ...[
            AppSheetField(
              label: '${l.t('Lebo', 'Stock label')} *',
              value: labelName,
              placeholder: labels.isEmpty
                  ? l.t('Hakuna lebo', 'No labels available')
                  : l.t('Chagua lebo', 'Select label'),
              enabled: labels.isNotEmpty,
              onTap: labels.isEmpty
                  ? null
                  : () async {
                      final p = await pickFromSheet(
                        context: ctx,
                        title: l.t('Chagua lebo', 'Select label'),
                        options: [
                          for (final lb in labels)
                            AppPickerOption(
                              id: _labelId(lb),
                              label: s(lb['label']),
                              subtitle: [
                                s(lb['package_unit_display']),
                                s(lb['requisition_status']),
                                if (lb['remaining_items'] != null)
                                  '${lb['remaining_items']} left',
                              ].where((e) => e.isNotEmpty).join(' · '),
                              icon: Icons.qr_code_2_rounded,
                            ),
                        ],
                      );
                      if (p == null) return;
                      final lb = labels.firstWhere(
                        (x) => _labelId(x) == p.id,
                        orElse: () => labels.first,
                      );
                      set(() => applyLabel(lb));
                    },
            ),
            if (labels.isEmpty)
              _formHint(
                context,
                l.t(
                  'Bidhaa hii haina lebo zinazopatikana',
                  'This item has no available labels',
                ),
                error: true,
              ),
          ],
          if (showMethod && methods.isNotEmpty)
            AppSheetField(
              label: l.t('Njia ya kuchukua', 'Take method'),
              value: methodName,
              placeholder: l.t('Chagua njia', 'Select method'),
              onTap: () async {
                final p = await pickFromSheet(
                  context: ctx,
                  title: l.t('Njia ya kuchukua', 'Take method'),
                  options: [
                    for (final m in methods)
                      AppPickerOption(id: s(m['key']), label: s(m['label'])),
                  ],
                );
                if (p == null) return;
                set(() {
                  methodKey = p.id;
                  methodName = p.label;
                  final opts = optionsFor(selectedLabel, methodKey);
                  if (opts.isEmpty) {
                    takeKey = null;
                    takeName = null;
                    maxQty = 1;
                    qty = 1;
                  } else {
                    takeKey = s(opts.first['key']);
                    takeName = s(opts.first['label']);
                    maxQty = asInt(opts.first['max_qty']) ?? 1;
                    qty = 1;
                  }
                });
              },
            ),
          if (options.isNotEmpty) ...[
            AppSheetField(
              label: '${l.t('Kiasi / chaguo', 'Quantity option')} *',
              value: takeName,
              placeholder: l.t('Chagua', 'Select'),
              onTap: () async {
                final p = await pickFromSheet(
                  context: ctx,
                  title: l.t('Kiasi / chaguo', 'Quantity option'),
                  options: [
                    for (final o in options)
                      AppPickerOption(
                        id: s(o['key']),
                        label: s(o['label']),
                        subtitle: 'max ${o['max_qty'] ?? 1}',
                      ),
                  ],
                );
                if (p == null) return;
                final o = options.firstWhere(
                  (x) => s(x['key']) == p.id,
                  orElse: () => options.first,
                );
                set(() {
                  takeKey = p.id;
                  takeName = p.label;
                  maxQty = asInt(o['max_qty']) ?? 1;
                  qty = 1;
                });
              },
            ),
            _QtyField(
              label: l.t('Idadi', 'Quantity'),
              qty: qty,
              maxQty: maxQty,
              onChanged: (v) => set(() => qty = v),
            ),
          ],
          if (needsReturn)
            AppSheetField(
              label: '${l.t('Tarehe ya kurudisha', 'Expected return date')} *',
              value: returnDate,
              placeholder: l.t('Chagua tarehe', 'Pick date'),
              icon: Icons.event_rounded,
              onTap: () async {
                final d = await pickDateString(ctx, initial: returnDate);
                if (d != null) set(() => returnDate = d);
              },
            ),
          BoardTextField(
            label: l.t('Maelezo', 'Notes'),
            controller: notesCtrl,
            maxLines: 3,
            hint: l.t('Maelezo si lazima', 'Optional notes'),
          ),
        ];
      },
      onSubmit: () async {
        final stockId = int.tryParse(stockUnitId ?? '');
        final missing = <String>[];
        if (itemId == null || itemId!.isEmpty) {
          missing.add(l.t('Bidhaa', 'Item'));
        }
        if (stockId == null) {
          missing.add(l.t('Lebo', 'Stock label'));
        }
        if (takeKey == null || takeKey!.isEmpty) {
          missing.add(l.t('Chaguo', 'Take option'));
        }
        if (needsReturn && (returnDate == null || returnDate!.isEmpty)) {
          missing.add(l.t('Tarehe ya kurudisha', 'Expected return date'));
        }
        if (missing.isNotEmpty) {
          throw FormError(
            l.t(
              'Jaza sehemu: ${missing.join(', ')}',
              'Please fill: ${missing.join(', ')}',
            ),
          );
        }
        if (qty < 1 || qty > maxQty) {
          throw FormError(l.t('Idadi si sahihi', 'Invalid quantity'));
        }
        final notes = notesCtrl.text.trim();
        if (notes.length > notesMax) {
          throw FormError(
            l.t('Maelezo ni marefu mno', 'Notes are too long'),
          );
        }
        final res = await api.send('/store-requisitions', {
          'issues': [
            {
              'stock_unitID': stockId,
              'take_key': takeKey,
              'quantity': qty,
            },
          ],
          if (notes.isNotEmpty) 'notes': notes,
          if (needsReturn && returnDate != null)
            'expected_return_date': returnDate,
        });
        return resultMessage(
          res,
          l.t('Ombi limetumwa', 'Request submitted'),
        );
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      notesCtrl.dispose();
    });
    if (msg != null && mounted) {
      showAppToast(context, msg);
      setState(() => _tab = 0);
      await _load();
    }
  }

  Widget _segmentedTabs(LocaleProvider l, AppPalette palette) {
    final tabs = [
      (0, l.t('Inasubiri', 'Pending')),
      (1, l.t('Historia', 'History')),
      (2, l.t('Vifaa', 'Items')),
      (3, l.t('Matukio', 'Incidents')),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: palette.chip,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            for (final t in tabs)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _tab = t.$1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _tab == t.$1 ? palette.card : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: _tab == t.$1
                          ? const [
                              BoxShadow(
                                color: Color(0x14000000),
                                blurRadius: 3,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      t.$2,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 11.5,
                        color: _tab == t.$1 ? AppColors.primary : palette.muted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pendingPane() {
    final l = context.watch<LocaleProvider>();
    final pending = asMaps(_data?['pending_requests']);

    if (pending.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 96),
          children: [
            AppEmptyState(
              title: l.t('Hakuna maombi yanayosubiri', 'No pending requests'),
              subtitle: l.t(
                'Bonyeza Omba kuomba kifaa kutoka stoo.',
                'Tap Request to submit a new store requisition.',
              ),
              actionLabel: l.t('Omba bidhaa', 'Request item'),
              onAction: _openRequestSheet,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
        itemCount: pending.length,
        itemBuilder: (_, i) => _RequestCard(
          item: pending[i],
          defaultColor: _orange,
          onView: () => _showRequestDetail(pending[i]),
        ),
      ),
    );
  }

  Widget _historyPane() {
    final l = context.watch<LocaleProvider>();
    final history = asMaps(_data?['request_history']);

    if (history.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 96),
          children: [
            AppEmptyState(
              title: l.t('Hakuna historia ya maombi', 'No request history'),
              subtitle: l.t(
                'Maombi yako ya zamani yataonekana hapa.',
                'Your past store requisitions will appear here.',
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
        itemCount: history.length,
        itemBuilder: (_, i) => _RequestCard(
          item: history[i],
          defaultColor: _blue,
          onView: () => _showRequestDetail(history[i]),
        ),
      ),
    );
  }

  Widget _itemsPane() {
    final l = context.watch<LocaleProvider>();
    final list = asMaps(_data?['issued_items']);
    if (list.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 96),
          children: [
            AppEmptyState(
              title: l.t('Hakuna vifaa vilivyotolewa', 'No issued items'),
              subtitle: l.t(
                'Vifaa utakavyoomba na kuidhinishwa vitaonekana hapa.',
                'Items approved and issued to you will appear here.',
              ),
              actionLabel: l.t('Omba bidhaa', 'Request item'),
              onAction: _openRequestSheet,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        itemCount: list.length,
        itemBuilder: (_, i) => _IssuedItemCard(
          item: list[i],
          onView: () => _showItemDetail(list[i]),
        ),
      ),
    );
  }

  Widget _incidentsPane() {
    final l = context.watch<LocaleProvider>();
    final list = asMaps(_data?['incidents']);
    if (list.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 96),
          children: [
            AppEmptyState(
              title: l.t('Hakuna matukio ya stoo', 'No store incidents'),
              subtitle: l.t(
                'Hakuna matukio ya uharibifu au upotevu yaliyoripotiwa.',
                'No damaged or lost item incidents have been recorded.',
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        itemCount: list.length,
        itemBuilder: (_, i) => _IncidentCard(
          item: list[i],
          onView: () => _showIncidentDetail(list[i]),
        ),
      ),
    );
  }

  void _showRequestDetail(Map<String, dynamic> item) {
    final l = context.read<LocaleProvider>();
    final status = s(item['status_label']).isNotEmpty
        ? s(item['status_label'])
        : s(item['status']);
    final tone = status.isEmpty ? _orange : _statusTone(status);
    _showDetailSheet(
      context,
      title: l.t('Maelezo ya Ombi', 'Request Details'),
      status: status,
      statusColor: tone,
      rows: [
        (l.t('Vifaa', 'Items'), s(item['items_summary'])),
        (l.t('Tarehe ya ombi', 'Requested'), s(item['requested_at'] ?? item['created_at'])),
        (l.t('Tarehe ya kurudisha', 'Return date'), s(item['expected_return_date'])),
        (l.t('Maelezo', 'Notes'), s(item['notes'])),
      ],
    );
  }

  void _showItemDetail(Map<String, dynamic> item) {
    final l = context.read<LocaleProvider>();
    final overdue = item['is_overdue'] == true;
    final status = overdue
        ? l.t('Imechelewa', 'Overdue')
        : (s(item['return_status_text']).isEmpty
              ? l.t('Inatumika', 'Active')
              : s(item['return_status_text']));
    final tone = overdue ? _red : _statusTone(status);
    _showDetailSheet(
      context,
      title: l.t('Maelezo ya Kifaa', 'Item Details'),
      status: status,
      statusColor: tone,
      rows: [
        (l.t('Kifaa', 'Item'), s(item['item_name'])),
        (l.t('Lebo', 'Label'), s(item['label'])),
        (l.t('Kiasi', 'Quantity'), s(item['take_display'])),
        (l.t('Imetolewa', 'Issued'), s(item['issued_at'])),
        (l.t('Kurudisha', 'Return by'), s(item['expected_return_date'])),
      ],
    );
  }

  void _showIncidentDetail(Map<String, dynamic> item) {
    final l = context.read<LocaleProvider>();
    final status = s(
      item['resolve_status'] ?? item['status_label'] ?? item['status'],
    );
    final tone = status.isEmpty ? _orange : _statusTone(status);
    _showDetailSheet(
      context,
      title: l.t('Maelezo ya Tukio', 'Incident Details'),
      status: status,
      statusColor: tone,
      rows: [
        (l.t('Kifaa / Kichwa', 'Item / Title'), s(item['item_name']).isNotEmpty ? s(item['item_name']) : s(item['title'])),
        (l.t('Aina', 'Type'), s(item['incident_type'])),
        (l.t('Lebo', 'Label'), s(item['label'])),
        (l.t('Malipo', 'Payment'), s(item['payment_status'])),
        (l.t('Tarehe', 'Date'), s(item['created_at'] ?? item['reported_at'])),
        (l.t('Maelezo', 'Notes'), s(item['notes'] ?? item['description'])),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final title = s(_data?['title']).isEmpty
        ? l.t('Maombi ya Stoo', 'Store Requisitions')
        : s(_data?['title']);

    if (_loading && _data == null) {
      return AppScreenScaffold(title: title, body: const SkeletonList());
    }
    if (_data == null) {
      return AppScreenScaffold(
        title: title,
        body: AppEmptyState(
          title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
          actionLabel: l.t('Jaribu tena', 'Try again'),
          onAction: _load,
        ),
      );
    }

    return AppScreenScaffold(
      title: title,
      actions: [
        IconButton(
          tooltip: 'PDF',
          onPressed: _downloadPdf,
          icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openRequestSheet,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 2,
        icon: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
        label: Text(
          l.t('Omba', 'Request'),
          style: const TextStyle(
            fontFamily: 'Century Gothic',
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
      ),
      body: ColoredBox(
        color: palette.page,
        child: Column(
          children: [
            _segmentedTabs(l, palette),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: [
                  _pendingPane(),
                  _historyPane(),
                  _itemsPane(),
                  _incidentsPane(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Turns verbose API summaries like
/// `"DETERGENT SOAP [DETE-18-01] - 1 × Whole unit; ..."` into clean titles like
/// `"Detergent Soap"` (or `"First Aid Kit (+1)"` when multiple items).
String _cleanItemTitle(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final parts = trimmed
      .split(';')
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return trimmed;

  String cleanPart(String p) {
    var out = p.replaceAll(RegExp(r'\[[^\]]*\]'), '').trim();
    final dashIdx = out.indexOf(' - ');
    if (dashIdx > 0) out = out.substring(0, dashIdx).trim();
    out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (out.isEmpty) return p;
    if (out == out.toUpperCase()) {
      out = out
          .toLowerCase()
          .split(' ')
          .map(
            (w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}',
          )
          .join(' ');
    }
    return out;
  }

  final first = cleanPart(parts.first);
  if (parts.length == 1) return first;
  return '$first (+${parts.length - 1})';
}

IconData _statusIcon(String status, {bool overdue = false}) {
  if (overdue) return Icons.warning_rounded;
  final t = status.trim().toLowerCase();
  if (t.contains('approv') ||
      t.contains('issu') ||
      t.contains('resolv') ||
      t.contains('paid') ||
      t.contains('complet') ||
      t.contains('return') ||
      t.contains('active')) {
    return Icons.check_circle_rounded;
  }
  if (t.contains('reject') ||
      t.contains('cancel') ||
      t.contains('unpaid') ||
      t.contains('lost') ||
      t.contains('damag')) {
    return Icons.cancel_rounded;
  }
  return Icons.schedule_rounded;
}

class _StoreListCard extends StatelessWidget {
  final IconData leadingIcon;
  final Color leadingColor;
  final String title;
  final String subtitle;
  final String statusText;
  final Color statusColor;
  final IconData statusIcon;
  final VoidCallback onTap;

  const _StoreListCard({
    required this.leadingIcon,
    required this.leadingColor,
    required this.title,
    required this.subtitle,
    required this.statusText,
    required this.statusColor,
    required this.statusIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.border, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 6, 13),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: leadingColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(leadingIcon, color: leadingColor, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? '—' : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                          height: 1.2,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: palette.muted,
                            height: 1.2,
                          ),
                        ),
                      ],
                      if (statusText.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Icon(statusIcon, size: 15, color: statusColor),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                statusText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: statusColor,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onTap,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: palette.muted,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final Color defaultColor;
  final VoidCallback onView;

  const _RequestCard({
    required this.item,
    required this.defaultColor,
    required this.onView,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final rawStatus = s(item['status']);
    final statusLabel = s(item['status_label']).isNotEmpty
        ? s(item['status_label'])
        : rawStatus;
    final tone = statusLabel.isEmpty ? defaultColor : _statusTone(statusLabel);
    final rawSummary = s(item['items_summary']);
    final summary = rawSummary.isNotEmpty
        ? _cleanItemTitle(rawSummary)
        : (statusLabel.isNotEmpty ? statusLabel : '—');
    final requestedAt = s(item['requested_at'] ?? item['created_at']);
    final returnDate = s(item['expected_return_date']);

    final statusLine = [
      if (statusLabel.isNotEmpty) statusLabel,
      if (returnDate.isNotEmpty) '${l.t('Rudisha', 'Return')}: $returnDate',
    ].join(' · ');

    return _StoreListCard(
      leadingIcon: Icons.inventory_2_outlined,
      leadingColor: AppColors.primary,
      title: summary,
      subtitle: requestedAt,
      statusText: statusLine,
      statusColor: tone,
      statusIcon: _statusIcon(statusLabel),
      onTap: onView,
    );
  }
}

class _IssuedItemCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onView;

  const _IssuedItemCard({required this.item, required this.onView});

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final overdue = item['is_overdue'] == true;
    final itemName = s(item['item_name']).isEmpty ? '—' : s(item['item_name']);
    final label = s(item['label']);
    final takeDisplay = s(item['take_display']);
    final returnStatus = s(item['return_status_text']);
    final returnDate = s(item['expected_return_date']);

    final tone = overdue
        ? _red
        : (returnStatus.isEmpty ? _green : _statusTone(returnStatus));
    final badge = overdue
        ? l.t('Imechelewa', 'Overdue')
        : (returnStatus.isEmpty ? l.t('Inatumika', 'Active') : returnStatus);

    final subtitle = [
      if (label.isNotEmpty) label,
      if (takeDisplay.isNotEmpty) takeDisplay,
    ].join(' · ');

    final statusLine = [
      badge,
      if (returnDate.isNotEmpty) '${l.t('Rudisha', 'Return')}: $returnDate',
    ].join(' · ');

    return _StoreListCard(
      leadingIcon: Icons.inventory_2_outlined,
      leadingColor: overdue ? _red : AppColors.primary,
      title: itemName,
      subtitle: subtitle,
      statusText: statusLine,
      statusColor: tone,
      statusIcon: _statusIcon(badge, overdue: overdue),
      onTap: onView,
    );
  }
}

class _IncidentCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onView;

  const _IncidentCard({required this.item, required this.onView});

  @override
  Widget build(BuildContext context) {
    final title = s(item['item_name']).isNotEmpty
        ? s(item['item_name'])
        : (s(item['title']).isNotEmpty
              ? s(item['title'])
              : (s(item['incident_type']).isEmpty
                    ? '—'
                    : s(item['incident_type'])));
    final status = s(
      item['resolve_status'] ?? item['status_label'] ?? item['status'],
    );
    final date = s(item['created_at'] ?? item['reported_at']);
    final label = s(item['label']);
    final payment = s(item['payment_status']);
    final tone = status.isEmpty ? _orange : _statusTone(status);

    final subtitle = [
      if (label.isNotEmpty) label,
      if (date.isNotEmpty) date,
    ].join(' · ');

    final statusLine = [
      if (status.isNotEmpty) status,
      if (payment.isNotEmpty) payment,
    ].join(' · ');

    return _StoreListCard(
      leadingIcon: Icons.report_problem_outlined,
      leadingColor: AppColors.primary,
      title: title,
      subtitle: subtitle,
      statusText: statusLine,
      statusColor: tone,
      statusIcon: _statusIcon(status),
      onTap: onView,
    );
  }
}

void _showDetailSheet(
  BuildContext context, {
  required String title,
  required String status,
  required Color statusColor,
  required List<(String, String)> rows,
}) {
  final palette = context.palette;
  final visible = rows.where((r) => r.$2.trim().isNotEmpty).toList();

  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final pad = MediaQuery.paddingOf(ctx).bottom;
      return Material(
        color: palette.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + pad),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                  ),
                  if (status.isNotEmpty)
                    _StatusPill(label: status, color: statusColor),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: Icon(Icons.close_rounded, color: palette.muted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < visible.length; i++) ...[
                if (i > 0) Divider(height: 18, color: palette.border),
                Text(
                  visible[i].$1,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: palette.muted,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  visible[i].$2,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

Widget _formSection(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(top: 2, bottom: 2),
  child: Text(
    text,
    style: TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: 14,
      fontWeight: FontWeight.w800,
      color: context.palette.text,
    ),
  ),
);

Widget _formHint(BuildContext context, String text, {bool error = false}) =>
    Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 12,
          height: 1.35,
          color: error ? AppColors.error : context.palette.muted,
        ),
      ),
    );

class _QtyField extends StatelessWidget {
  final String label;
  final int qty;
  final int maxQty;
  final ValueChanged<int> onChanged;

  const _QtyField({
    required this.label,
    required this.qty,
    required this.maxQty,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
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
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            border: Border.all(color: palette.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: qty <= 1 ? null : () => onChanged(qty - 1),
                icon: const Icon(Icons.remove_circle_outline_rounded),
              ),
              Expanded(
                child: Text(
                  '$qty / $maxQty',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: palette.text,
                  ),
                ),
              ),
              IconButton(
                onPressed: qty >= maxQty ? null : () => onChanged(qty + 1),
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
