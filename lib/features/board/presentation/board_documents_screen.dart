import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../data/board_api.dart';
import 'board_widgets.dart';

class BoardDocumentsScreen extends StatefulWidget {
  const BoardDocumentsScreen({super.key});

  @override
  State<BoardDocumentsScreen> createState() => _BoardDocumentsScreenState();
}

class _BoardDocumentsScreenState extends State<BoardDocumentsScreen> {
  static const _maxBytes = 10 * 1024 * 1024;
  final Set<int> _downloading = {};

  IconData _iconFor(Map<String, dynamic> d) {
    final mime = s(d['mime_type']).toLowerCase();
    final name = s(d['original_filename']).toLowerCase();
    if (mime.contains('pdf') || name.endsWith('.pdf')) {
      return Icons.picture_as_pdf_rounded;
    }
    if (mime.contains('image')) return Icons.image_rounded;
    if (mime.contains('sheet') ||
        name.endsWith('.xlsx') ||
        name.endsWith('.xls')) {
      return Icons.table_chart_rounded;
    }
    if (mime.contains('word') ||
        name.endsWith('.docx') ||
        name.endsWith('.doc')) {
      return Icons.article_rounded;
    }
    return Icons.insert_drive_file_rounded;
  }

  Future<void> _open(Map<String, dynamic> d) async {
    final locale = context.read<LocaleProvider>();
    final api = context.read<BoardApi>();
    final id = asInt(d['documentID']) ?? 0;
    final url = s(d['download_url']);
    if (url.isEmpty || _downloading.contains(id)) return;
    setState(() => _downloading.add(id));
    try {
      final res = await api.download(url);
      var name = s(d['original_filename']);
      if (name.isEmpty) name = 'document_$id';
      name = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final file = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}$name',
      );
      await file.writeAsBytes(res.bodyBytes, flush: true);
      final result = await OpenFilex.open(file.path);
      if (!mounted) return;
      if (result.type != ResultType.done) {
        showAppToast(
          context,
          locale.t(
            'Hakuna programu ya kufungua faili hii',
            'No app available to open this file',
          ),
          error: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _downloading.remove(id));
    }
  }

  Future<String?> _upload(BuildContext context) {
    final api = context.read<BoardApi>();
    final locale = context.read<LocaleProvider>();
    final title = TextEditingController();
    final category = TextEditingController();
    final desc = TextEditingController();
    PlatformFile? picked;

    return showFormSheet(
      context: context,
      title: locale.t('Pakia hati', 'Upload document'),
      submitLabel: locale.t('Pakia', 'Upload'),
      fields: (ctx, set) => [
        BoardTextField(label: locale.t('Kichwa', 'Title'), controller: title),
        BoardTextField(
          label: locale.t('Kundi (mf. Fedha)', 'Category (e.g. Finance)'),
          controller: category,
        ),
        BoardTextField(
          label: locale.t('Maelezo', 'Description'),
          controller: desc,
          maxLines: 2,
        ),
        AppSheetField(
          label: locale.t('Faili (hadi 10MB)', 'File (up to 10MB)'),
          value: picked?.name,
          placeholder: locale.t('Chagua faili', 'Choose file'),
          icon: Icons.attach_file_rounded,
          onTap: () async {
            final r = await FilePicker.platform.pickFiles(withData: false);
            if (r == null || r.files.isEmpty) return;
            final f = r.files.first;
            if (f.size > _maxBytes) {
              if (ctx.mounted) {
                showAppToast(
                  ctx,
                  locale.t(
                    'Faili ni kubwa kuliko 10MB',
                    'File is larger than 10MB',
                  ),
                  error: true,
                );
              }
              return;
            }
            set(() => picked = f);
          },
        ),
      ],
      onSubmit: () async {
        if (title.text.trim().isEmpty ||
            picked == null ||
            picked!.path == null) {
          throw FormError(
            locale.t(
              'Weka kichwa na uchague faili',
              'Enter a title and choose a file',
            ),
          );
        }
        final res = await api.uploadDocument(
          fields: {
            'title': title.text.trim(),
            if (category.text.trim().isNotEmpty)
              'category': category.text.trim(),
            if (desc.text.trim().isNotEmpty) 'description': desc.text.trim(),
          },
          file: await http.MultipartFile.fromPath(
            'file',
            picked!.path!,
            filename: picked!.name,
          ),
        );
        return s(res['message']).isEmpty
            ? locale.t('Hati imepakiwa', 'Document uploaded')
            : s(res['message']);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<BoardApi>();

    return BoardDataScreen(
      title: locale.t('Nyaraka', 'Documents'),
      subtitle: locale.t('Hati za bodi', 'Board documents'),
      loader: api.documents,
      fabBuilder: (ctx, data, reload) {
        if (data['can_upload'] != true) return null;
        return boardFab(ctx, locale.t('Pakia', 'Upload'), () async {
          final msg = await _upload(ctx);
          if (msg != null && ctx.mounted) {
            showAppToast(ctx, msg);
            await reload();
          }
        });
      },
      builder: (ctx, data, reload) {
        final list = asMaps(data['documents']);
        return boardListView(
          context: ctx,
          count: list.length,
          reload: reload,
          emptyTitle: locale.t('Hakuna nyaraka', 'No documents yet'),
          itemBuilder: (_, i) {
            final d = list[i];
            final busy = _downloading.contains(asInt(d['documentID']) ?? 0);
            return AppListCard(
              icon: _iconFor(d),
              iconColor: const Color(0xFF3949AB),
              title: s(d['title']),
              category: s(d['category']),
              meta:
                  '${s(d['file_size_label'])}${s(d['uploaded_by_name']).isEmpty ? '' : ' · ${s(d['uploaded_by_name'])}'}',
              status: busy ? locale.t('Inapakua…', 'Downloading…') : null,
              statusColor: AppColors.primary,
              statusIcon: Icons.downloading_rounded,
              trailing: locale.t('Fungua', 'Open'),
              onTap: () => _open(d),
            );
          },
        );
      },
    );
  }
}
