import 'package:flutter/widgets.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:prism_ui/prism_ui.dart';

/// Cuts a release body down to its change list. The install-package table and
/// checksum notes below it are noise for in-app readers.
String releaseChangeNotes(String notes) {
  final List<String> lines = notes.trim().split('\n');
  final int cut = lines.indexWhere(
    (String line) => RegExp(r'^#{2,}\s*安装包').hasMatch(line.trim()),
  );
  final String body = cut < 0 ? notes : lines.take(cut).join('\n');
  return body.trim();
}

/// Renders GitHub-flavored Markdown from a release body with the app theme.
///
/// Only the constructs that show up in release notes are supported; anything
/// unknown falls back to plain text so no content is lost.
class ReleaseNotesView extends StatelessWidget {
  const ReleaseNotesView({super.key, required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final List<md.Node> nodes = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
    ).parseLines(data.replaceAll('\r\n', '\n').split('\n'));

    final _NotesStyle style = _NotesStyle(
      colors: colors,
      body: TextStyle(
        fontSize: 12.5,
        height: 1.6,
        color: colors.onSurfaceVariant,
      ),
    );

    return _stack(nodes, style);
  }
}

class _NotesStyle {
  const _NotesStyle({required this.colors, required this.body});

  final ColorScheme colors;
  final TextStyle body;

  TextStyle heading(double size) => body.copyWith(
    fontSize: size,
    height: 1.35,
    fontWeight: FontWeight.w600,
    color: colors.onSurface,
  );

  TextStyle get code => body.copyWith(
    fontFamily: 'monospace',
    fontSize: body.fontSize! * 0.92,
    backgroundColor: colors.surfaceContainerHighest,
    color: colors.onSurface,
  );
}

Widget _stack(List<md.Node> nodes, _NotesStyle style, {double gap = 8}) {
  final List<Widget> blocks = <Widget>[];
  for (final md.Node node in nodes) {
    final Widget? block = _block(node, style);
    if (block == null) continue;
    if (blocks.isNotEmpty) blocks.add(SizedBox(height: gap));
    blocks.add(block);
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: blocks,
  );
}

Widget? _block(md.Node node, _NotesStyle style) {
  if (node is md.Text) {
    final String text = node.text.trim();
    if (text.isEmpty) return null;
    return _text(<md.Node>[node], style, style.body);
  }
  if (node is! md.Element) return null;

  final List<md.Node> children = node.children ?? const <md.Node>[];
  switch (node.tag) {
    case 'p':
      return _text(children, style, style.body);
    case 'h1':
      return _text(children, style, style.heading(17));
    case 'h2':
      return _text(children, style, style.heading(15.5));
    case 'h3':
      return _text(children, style, style.heading(14));
    case 'h4':
    case 'h5':
    case 'h6':
      return _text(children, style, style.heading(13));
    case 'ul':
      return _list(node, style, ordered: false);
    case 'ol':
      return _list(node, style, ordered: true);
    case 'pre':
      return _codeBlock(node, style);
    case 'blockquote':
      return _blockquote(children, style);
    case 'hr':
      return Container(
        height: 1,
        color: style.colors.outlineVariant.withValues(alpha: 0.5),
      );
    case 'table':
      return _table(node, style);
    default:
      return _text(children, style, style.body);
  }
}

Widget _text(List<md.Node> nodes, _NotesStyle style, TextStyle textStyle) {
  return Text.rich(
    TextSpan(children: _inline(nodes, style, textStyle)),
    style: textStyle,
  );
}

List<InlineSpan> _inline(
  List<md.Node> nodes,
  _NotesStyle style,
  TextStyle textStyle,
) {
  final List<InlineSpan> spans = <InlineSpan>[];
  for (final md.Node node in nodes) {
    if (node is md.Text) {
      spans.add(TextSpan(text: node.text, style: textStyle));
      continue;
    }
    if (node is! md.Element) continue;
    final List<md.Node> children = node.children ?? const <md.Node>[];
    switch (node.tag) {
      case 'strong':
        spans.addAll(
          _inline(
            children,
            style,
            textStyle.copyWith(fontWeight: FontWeight.w600),
          ),
        );
      case 'em':
        spans.addAll(
          _inline(children, style, textStyle.copyWith(fontStyle: FontStyle.italic)),
        );
      case 'del':
        spans.addAll(
          _inline(
            children,
            style,
            textStyle.copyWith(decoration: TextDecoration.lineThrough),
          ),
        );
      case 'code':
        spans.add(TextSpan(text: node.textContent, style: style.code));
      case 'a':
        spans.addAll(
          _inline(
            children,
            style,
            textStyle.copyWith(
              color: style.colors.primary,
              decoration: TextDecoration.underline,
              decorationColor: style.colors.primary.withValues(alpha: 0.5),
            ),
          ),
        );
      case 'br':
        spans.add(const TextSpan(text: '\n'));
      case 'img':
        final String alt = node.attributes['alt'] ?? '';
        if (alt.isNotEmpty) spans.add(TextSpan(text: alt, style: textStyle));
      case 'input':
        final bool checked = node.attributes['checked'] == 'true';
        spans.add(TextSpan(text: checked ? '☑ ' : '☐ ', style: textStyle));
      default:
        spans.addAll(_inline(children, style, textStyle));
    }
  }
  return spans;
}

Widget _list(md.Element element, _NotesStyle style, {required bool ordered}) {
  final List<md.Node> children = element.children ?? const <md.Node>[];
  int index = int.tryParse(element.attributes['start'] ?? '') ?? 1;
  final List<Widget> rows = <Widget>[];
  for (final md.Node child in children) {
    if (child is! md.Element || child.tag != 'li') continue;
    final String marker = ordered ? '${index++}.' : '•';
    rows.add(
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: ordered ? 24 : 14,
              child: Text(marker, style: style.body),
            ),
            Expanded(
              child: _stack(
                child.children ?? const <md.Node>[],
                style,
                gap: 4,
              ),
            ),
          ],
        ),
      ),
    );
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: rows,
  );
}

Widget _codeBlock(md.Element element, _NotesStyle style) {
  final String code = element.textContent.trimRight();
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: style.colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(10),
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Text(
        code,
        style: style.body.copyWith(
          fontFamily: 'monospace',
          fontSize: style.body.fontSize! * 0.92,
          height: 1.5,
          color: style.colors.onSurface,
        ),
      ),
    ),
  );
}

Widget _blockquote(List<md.Node> children, _NotesStyle style) {
  return Container(
    padding: const EdgeInsets.only(left: 10),
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          color: style.colors.primary.withValues(alpha: 0.55),
          width: 2.5,
        ),
      ),
    ),
    child: _stack(children, style, gap: 4),
  );
}

Widget _table(md.Element element, _NotesStyle style) {
  final List<Widget> rows = <Widget>[];
  for (final md.Node section in element.children ?? const <md.Node>[]) {
    if (section is! md.Element) continue;
    for (final md.Node row in section.children ?? const <md.Node>[]) {
      if (row is! md.Element || row.tag != 'tr') continue;
      final bool head = section.tag == 'thead';
      final List<Widget> cells = <Widget>[];
      for (final md.Node cell in row.children ?? const <md.Node>[]) {
        if (cell is! md.Element) continue;
        cells.add(
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
              child: _text(
                cell.children ?? const <md.Node>[],
                style,
                head
                    ? style.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: style.colors.onSurface,
                      )
                    : style.body,
              ),
            ),
          ),
        );
      }
      if (cells.isEmpty) continue;
      rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: cells));
    }
  }
  if (rows.isEmpty) return const SizedBox.shrink();
  return Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: style.colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(8),
    ),
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: rows,
    ),
  );
}
