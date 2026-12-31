import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';

final _inline = RegExp(
  r'\*\*(.+?)\*\*'
  r'|`([^`]+)`'
  // Single stars only around words, so "2*3*4" stays as typed.
  r'|(?<![\w*])\*(?![\s*])([^*\n]+?)(?<!\s)\*(?![\w*])'
  r'|\[([^\]]+)\]\((https?://[^)\s]+)\)',
);
final _strayStars = RegExp(r'(?<!\S)\*\*|\*\*(?!\S)');
final _heading = RegExp(r'^#{1,6}\s+(.*)$');
final _bullet = RegExp(r'^(\s*)[*\-+•]\s+(.*)$');
final _numbered = RegExp(r'^(\s*)(\d+)[.)]\s+(.*)$');
final _rule = RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$');
final _tableLine = RegExp(r'^\s*\|?[\s:|-]*-{3}[\s:|-]*\|?\s*$');
final _splitSentence = RegExp(r'(?<=[a-z,])\n (?=[a-z])');

/// Closes formatting that is still being typed out, so the reader never sees
/// half-finished `**` marks.
String closeOpenMarks(String partial) {
  final text = partial.replaceFirst(RegExp(r'\*+$'), '');
  final line = text.substring(text.lastIndexOf('\n') + 1);
  return '**'.allMatches(line).length.isOdd ? '$text**' : text;
}

/// The reply as plain text, for copying.
String aiPlainText(String source) => source
    .replaceAllMapped(
      _inline,
      (m) => m[4] != null ? '${m[4]} (${m[5]})' : (m[1] ?? m[2] ?? m[3] ?? ''),
    )
    .replaceAll(_strayStars, '')
    .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '');

/// Shows the simple Markdown the AI writes: bold, italics, headings, lists,
/// code and links.
class AiMarkdown extends StatelessWidget {
  final String text;
  final TextStyle style;

  const AiMarkdown(this.text, {super.key, required this.style});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final blocks = <Widget>[];
    final lines = text.replaceAll(_splitSentence, ' ').split('\n');

    Widget rich(String s, [TextStyle? base]) =>
        Text.rich(TextSpan(children: _spans(s, base ?? style)));

    Widget item(String indent, Widget marker, String body) => Padding(
      padding: EdgeInsets.only(
        left: (indent.length * 4.0).clamp(0, 32),
        bottom: 5,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          marker,
          const SizedBox(width: 8),
          Expanded(child: rich(body)),
        ],
      ),
    );

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trimRight();
      if (line.trimLeft().startsWith('```')) {
        final code = <String>[];
        while (++i < lines.length && !lines[i].trimLeft().startsWith('```')) {
          code.add(lines[i]);
        }
        blocks.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.chip,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              code.join('\n'),
              style: style.copyWith(fontFamily: 'monospace'),
            ),
          ),
        );
        continue;
      }
      if (line.trim().isEmpty) {
        if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 8));
        continue;
      }
      if (_rule.hasMatch(line)) {
        blocks.add(Divider(color: palette.border, height: 16));
        continue;
      }
      if (line.contains('|') && _tableLine.hasMatch(line)) continue;

      final heading = _heading.firstMatch(line);
      final bullet = _bullet.firstMatch(line);
      final numbered = _numbered.firstMatch(line);
      if (heading != null) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: rich(
              heading[1]!,
              style.copyWith(
                fontSize: (style.fontSize ?? 14) + 2,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );
      } else if (bullet != null) {
        blocks.add(
          item(
            bullet[1]!,
            Text(
              '•',
              style: style.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w900,
              ),
            ),
            bullet[2]!,
          ),
        );
      } else if (numbered != null) {
        blocks.add(
          item(
            numbered[1]!,
            Text(
              '${numbered[2]}.',
              style: style.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            numbered[3]!,
          ),
        );
      } else if (line.trimLeft().startsWith('|')) {
        final cells = line.split('|').map((c) => c.trim());
        blocks.add(rich(cells.where((c) => c.isNotEmpty).join('  ·  ')));
      } else {
        blocks.add(rich(line));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: blocks,
    );
  }

  List<InlineSpan> _spans(String source, TextStyle base) {
    final spans = <InlineSpan>[];
    void plain(String s) {
      final clean = s.replaceAll(_strayStars, '');
      if (clean.isNotEmpty) spans.add(TextSpan(text: clean, style: base));
    }

    var at = 0;
    for (final m in _inline.allMatches(source)) {
      plain(source.substring(at, m.start));
      at = m.end;
      if (m[1] != null) {
        spans.addAll(_spans(m[1]!, base.copyWith(fontWeight: FontWeight.w800)));
      } else if (m[2] != null) {
        spans.add(
          TextSpan(
            text: m[2],
            style: base.copyWith(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      } else if (m[3] != null) {
        spans.addAll(_spans(m[3]!, base.copyWith(fontStyle: FontStyle.italic)));
      } else {
        final url = m[5]!;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: GestureDetector(
              onTap: () => launchUrl(
                Uri.parse(url),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(
                m[4]!,
                style: base.copyWith(
                  color: const Color(0xFF1565C0),
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        );
      }
    }
    plain(source.substring(at));
    return spans;
  }
}
