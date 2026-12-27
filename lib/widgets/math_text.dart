import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class MathText extends StatefulWidget {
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

  @override
  State<MathText> createState() => _MathTextState();
}

class _MathTextState extends State<MathText> {
  WebViewController? _controller;
  double _height = 36;

  @override
  void initState() {
    super.initState();
    if (MathText.needsRichRender(widget.text)) {
      _initWebView();
    }
  }

  @override
  void didUpdateWidget(covariant MathText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.style?.fontSize != widget.style?.fontSize ||
        oldWidget.style?.fontWeight != widget.style?.fontWeight ||
        oldWidget.backgroundColor != widget.backgroundColor) {
      if (MathText.needsRichRender(widget.text)) {
        if (_controller == null) {
          _initWebView();
        } else {
          _loadContent();
        }
      } else {
        _controller = null;
      }
    }
  }

  void _initWebView() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(widget.backgroundColor)
      ..addJavaScriptChannel(
        'SizeChannel',
        onMessageReceived: (msg) {
          final h = double.tryParse(msg.message);
          if (h != null && h > 0 && mounted && (h - _height).abs() > 1) {
            setState(() => _height = h + 2);
          }
        },
      );
    _loadContent();
  }

  void _loadContent() {
    _controller?.setBackgroundColor(widget.backgroundColor);
    _controller?.loadHtmlString(_buildHtml());
  }

  String _buildHtml() {
    final fontSize = widget.style?.fontSize ?? 14.5;
    final fontWeight =
        (widget.style?.fontWeight?.value ?? 400) >= 600 ? 700 : 400;
    final colorHex =
        '#${(widget.style?.color ?? const Color(0xFF111111)).toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
    final bgHex =
        '#${widget.backgroundColor.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
    final payload = jsonEncode({
      'text': widget.text,
      'subject': widget.subject,
      'chapter': widget.chapter,
    });

    return '''<!DOCTYPE html>
<html lang="hi">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/katex@0.16.21/dist/katex.min.css" />
  <script defer src="https://cdn.jsdelivr.net/npm/katex@0.16.21/dist/katex.min.js"></script>
  <script defer src="https://cdn.jsdelivr.net/npm/katex@0.16.21/dist/contrib/auto-render.min.js" onload="renderNow()"></script>
  <style>
    * { box-sizing: border-box; }
    html, body {
      margin: 0;
      padding: 0;
      background: $bgHex;
      color: $colorHex;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Noto Sans Devanagari", sans-serif;
      font-size: ${fontSize}px;
      font-weight: $fontWeight;
      line-height: 1.5;
      overflow-x: auto;
      overflow-y: hidden;
    }
    #root { padding: 2px 0; }
    p { margin: 0 0 4px 0; }
    p:last-child { margin-bottom: 0; }
    .katex-display { overflow-x: auto; overflow-y: hidden; margin: 4px 0; }
    img.diagram {
      display: block;
      max-width: 100%;
      max-height: 240px;
      height: auto;
      margin: 8px 0;
      border-radius: 8px;
      border: 1px solid #e5e5e5;
      background: #ffffff;
    }
  </style>
</head>
<body>
  <div id="root"></div>
  <script>
    const DATA = $payload;
    function escapeHtml(s) {
      return String(s || '').replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
    }
    function formatInline(t) {
      let html = escapeHtml(t);
      html = html.replace(/!\\[([^\\]]*)\\]\\(([^)]+)\\)/g, function(_, alt, src) {
        const clean = src.replace(/^\\.\\//, '');
        const fileName = clean.split('/').pop();
        const subSlug = String(DATA.subject || '').toLowerCase().replace(/\\s+/g, '_');
        const chMatch = String(DATA.chapter || '').trim().match(/^(\\d+)/);
        const chNum = chMatch ? chMatch[1].padStart(2, '0') : '00';
        const encSub = encodeURIComponent(DATA.subject || '');
        const encCh = encodeURIComponent(DATA.chapter || '');
        const encPath = clean.split('/').map(encodeURIComponent).join('/');
        const localSrc = 'file:///android_asset/flutter_assets/assets/qb-images/' + encodeURIComponent(subSlug + '_' + chNum + '_' + fileName);
        const webSrc = 'https://ultra10th.in/qb-images/' + encSub + '/' + encCh + '/' + encPath;
        return '<img class="diagram" src="' + localSrc + '" alt="' + escapeHtml(alt || 'Diagram') + '" onerror="this.onerror=null;this.src=\\'' + webSrc + '\\';" onload="reportHeight()" />';
      });
      return html.replace(/\\*\\*([^*]+)\\*\\*/g, '<strong>\\$1</strong>');
    }
    function formatLine(line) {
      if (!line || !line.trim()) return '<div style="height:4px"></div>';
      const parts = String(line).split(/(\\\\\\([\\s\\S]*?\\\\\\))/g);
      return '<p>' + parts.map(function(p) {
        return (p.startsWith('\\\\(') && p.endsWith('\\\\)')) ? escapeHtml(p) : formatInline(p);
      }).join('') + '</p>';
    }
    function formatRich(raw) {
      const blocks = String(raw || '').split(/(\\\\\\[[\\s\\S]*?\\\\\\])/g);
      return blocks.map(function(b) {
        if (!b) return '';
        if (b.startsWith('\\\\[') && b.endsWith('\\\\]')) return escapeHtml(b);
        return b.split('\\n').map(formatLine).join('');
      }).join('');
    }
    function reportHeight() {
      const h = document.getElementById('root').scrollHeight;
      if (window.SizeChannel && h > 0) {
        window.SizeChannel.postMessage(String(h));
      }
    }
    window.renderNow = function() {
      if (typeof renderMathInElement === 'function') {
        renderMathInElement(document.getElementById('root'), {
          delimiters: [
            { left: '\\\\[', right: '\\\\]', display: true },
            { left: '\\\\(', right: '\\\\)', display: false }
          ],
          throwOnError: false
        });
      }
      setTimeout(reportHeight, 40);
      setTimeout(reportHeight, 250);
    };
    document.getElementById('root').innerHTML = formatRich(DATA.text);
    renderNow();
  </script>
</body>
</html>''';
  }

  @override
  Widget build(BuildContext context) {
    if (!MathText.needsRichRender(widget.text) || _controller == null) {
      return Text(widget.text, style: widget.style);
    }
    final view = SizedBox(
      height: _height,
      width: double.infinity,
      child: WebViewWidget(controller: _controller!),
    );
    return widget.ignorePointer ? IgnorePointer(child: view) : view;
  }
}
