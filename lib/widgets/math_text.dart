import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';

class MathText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final String subject;
  final String chapter;
  final Color backgroundColor;
  final bool ignorePointer;

  const MathText(
    this.text, {
    super.key,
    this.style,
    this.subject = '',
    this.chapter = '',
    this.backgroundColor = Colors.white,
    this.ignorePointer = true,
  });

  static bool needsRichRender(String text) {
    return text.contains(r'\(') ||
        text.contains(r'\[') ||
        text.contains('![') ||
        text.contains('**');
  }

  String _assetPathFor(String src) {
    final clean = src.replaceFirst(RegExp(r'^\./'), '');
    final fileName = clean.split('/').last;
    final subSlug = subject.toLowerCase().trim().replaceAll(RegExp(r'\s+'), '_');
    final chMatch = RegExp(r'^(\d+)').firstMatch(chapter.trim());
    final chNum = chMatch != null ? chMatch.group(1)!.padLeft(2, '0') : '00';
    return 'assets/qb-images/${subSlug}_${chNum}_$fileName';
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ??
        const TextStyle(
          fontSize: 14.5,
          color: Color(0xFF111111),
          height: 1.45,
        );

    if (!needsRichRender(text)) {
      return Text(text, style: baseStyle);
    }

    // Split by display math \[...\] or markdown images ![alt](src)
    final blockRegex = RegExp(r'(\\\[[\s\S]*?\\\]|!\[[^\]]*\]\([^)]+\))');
    final blocks = <Widget>[];
    int lastEnd = 0;

    for (final match in blockRegex.allMatches(text)) {
      if (match.start > lastEnd) {
        final chunk = text.substring(lastEnd, match.start);
        blocks.addAll(_buildTextParagraphs(chunk, baseStyle));
      }
      final token = match.group(0)!;
      if (token.startsWith(r'\[') && token.endsWith(r'\]')) {
        final tex = token.substring(2, token.length - 2).trim();
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Math.tex(
                tex,
                mathStyle: MathStyle.display,
                textStyle: baseStyle,
                onErrorFallback: (_) => Text(tex, style: baseStyle),
              ),
            ),
          ),
        );
      } else {
        final imgMatch = RegExp(r'^!\[([^\]]*)\]\(([^)]+)\)$').firstMatch(token);
        if (imgMatch != null) {
          final assetPath = _assetPathFor(imgMatch.group(2)!.trim());
          blocks.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  assetPath,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          );
        }
      }
      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      blocks.addAll(_buildTextParagraphs(text.substring(lastEnd), baseStyle));
    }

    if (blocks.isEmpty) return const SizedBox.shrink();
    if (blocks.length == 1) return blocks.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: blocks,
    );
  }

  List<Widget> _buildTextParagraphs(String chunk, TextStyle baseStyle) {
    final lines = chunk.split('\n');
    final widgets = <Widget>[];
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) {
        if (i > 0 && i < lines.length - 1) {
          widgets.add(const SizedBox(height: 6));
        }
        continue;
      }
      widgets.add(_buildInlineRichLine(line, baseStyle));
    }
    return widgets;
  }

  Widget _buildInlineRichLine(String line, TextStyle baseStyle) {
    final tokenRegex = RegExp(r'(\\\([\s\S]*?\\\)|\*\*[^*]+\*\*)');
    final spans = <InlineSpan>[];
    int lastEnd = 0;

    for (final match in tokenRegex.allMatches(line)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: line.substring(lastEnd, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith(r'\(') && token.endsWith(r'\)')) {
        final tex = token.substring(2, token.length - 2).trim();
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Math.tex(
              tex,
              mathStyle: MathStyle.text,
              textStyle: baseStyle,
              onErrorFallback: (_) => Text(tex, style: baseStyle),
            ),
          ),
        );
      } else if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseStyle.copyWith(fontWeight: FontWeight.w800),
          ),
        );
      }
      lastEnd = match.end;
    }

    if (lastEnd < line.length) {
      spans.add(TextSpan(text: line.substring(lastEnd)));
    }

    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
    );
  }
}
