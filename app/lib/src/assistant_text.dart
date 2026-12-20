import 'package:material_ui/material_ui.dart';

/// Shows an answer written in simple Markdown, as AI services write it:
/// headings, bullet and numbered lists, tables, code blocks, bold, italic
/// and inline code. Anything else is shown as written.
final class AssistantText extends StatelessWidget {
  const AssistantText(this.text, {super.key});
  final String text;

  static final _inline = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`|\*([^*\s][^*]*?)\*');
  static final _item = RegExp(r'^(\s*)([-*•]|\d+[.)])\s+(.*)$');
  static final _heading = RegExp(r'^(#{1,6})\s+(.*)$');
  static final _rule = RegExp(
    r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$',
  );

  static InlineSpan _spans(String text, TextStyle base) {
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in _inline.allMatches(text)) {
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
      if (m.group(1) != null) {
        spans.add(
          TextSpan(
            text: m.group(1),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        );
      } else if (m.group(2) != null) {
        spans.add(
          TextSpan(
            text: m.group(2),
            style: const TextStyle(fontFamily: 'monospace'),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: m.group(3),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      at = m.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: base, children: spans);
  }

  static List<String> _cells(String row) {
    var t = row.trim();
    if (t.startsWith('|')) t = t.substring(1);
    if (t.endsWith('|')) t = t.substring(0, t.length - 1);
    return [for (final c in t.split('|')) c.trim()];
  }

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.copyWith(height: 1.35);
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    final blocks = <Widget>[];
    Widget rich(String t, [TextStyle? style]) =>
        Text.rich(_spans(t, style ?? base));
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      if (line.trim().isEmpty) {
        i++;
        continue;
      }
      if (line.trimLeft().startsWith('```')) {
        final code = <String>[];
        i++;
        while (i < lines.length && !lines[i].trimLeft().startsWith('```')) {
          code.add(lines[i++]);
        }
        i++;
        blocks.add(
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              code.join('\n'),
              style: base.copyWith(fontFamily: 'monospace', fontSize: 13),
            ),
          ),
        );
        continue;
      }
      final heading = _heading.firstMatch(line);
      if (heading != null) {
        final level = heading.group(1)!.length;
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: rich(
              heading.group(2)!,
              base.copyWith(
                fontSize: level <= 2 ? 18 : 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );
        i++;
        continue;
      }
      if (line.trimLeft().startsWith('|')) {
        final rows = <List<String>>[];
        while (i < lines.length && lines[i].trimLeft().startsWith('|')) {
          if (!_rule.hasMatch(lines[i])) rows.add(_cells(lines[i]));
          i++;
        }
        final width = rows.fold<int>(0, (n, r) => r.length > n ? r.length : n);
        blocks.add(
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: TableBorder(
                horizontalInside: BorderSide(
                  color: Theme.of(context).dividerColor,
                ),
              ),
              children: [
                for (final (n, row) in rows.indexed)
                  TableRow(
                    children: [
                      for (var c = 0; c < width; c++)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(0, 6, 16, 6),
                          child: rich(
                            c < row.length ? row[c] : '',
                            n == 0
                                ? base.copyWith(fontWeight: FontWeight.w600)
                                : null,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
        continue;
      }
      final item = _item.firstMatch(line);
      if (item != null) {
        final marker = item.group(2)!;
        blocks.add(
          Padding(
            padding: EdgeInsets.only(left: 4.0 + item.group(1)!.length * 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: Text(
                    RegExp(r'\d').hasMatch(marker) ? marker : '•',
                    style: base,
                  ),
                ),
                Expanded(child: rich(item.group(3)!)),
              ],
            ),
          ),
        );
        i++;
        continue;
      }
      final paragraph = <String>[];
      while (i < lines.length &&
          lines[i].trim().isNotEmpty &&
          !lines[i].trimLeft().startsWith('|') &&
          !lines[i].trimLeft().startsWith('```') &&
          !_heading.hasMatch(lines[i]) &&
          !_item.hasMatch(lines[i])) {
        paragraph.add(lines[i++].trim());
      }
      blocks.add(rich(paragraph.join(' ')));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (n, b) in blocks.indexed)
          Padding(
            padding: EdgeInsets.only(top: n == 0 ? 0 : 8),
            child: b,
          ),
      ],
    );
  }
}
