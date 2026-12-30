import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/catalog.dart';
import '../services/local_store.dart';

void feedbackMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Shows a clean B&W circular loader for at least 1.5 seconds before pushing a new page.
Future<T?> pushWithLoader<T>(
  BuildContext context,
  WidgetBuilder builder, {
  Duration minDuration = const Duration(milliseconds: 1200),
}) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0xD9FFFFFF),
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(
        child: SizedBox(
          width: 44,
          height: 44,
          child: CircularProgressIndicator(
            strokeWidth: 3.5,
            color: Color(0xFF111111),
            backgroundColor: Color(0xFFE5E5E5),
          ),
        ),
      ),
    ),
  );
  await Future<void>.delayed(minDuration);
  if (!context.mounted) return null;
  Navigator.of(context, rootNavigator: true).pop();
  if (!context.mounted) return null;
  return Navigator.of(context).push<T>(MaterialPageRoute(builder: builder));
}

Future<void> openLink(BuildContext context, String value) async {
  final uri = value == 'mailto:ultratenth@gmail.com'
      ? Uri.parse(value)
      : webLink(value);
  try {
    if (uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {}
  if (context.mounted) {
    feedbackMessage(
      context,
      'Could not open this link. Check the address or contact ultratenth@gmail.com.',
    );
  }
}

void preview(BuildContext context, Data item) {
  final link = item['link']?.toString() ?? '';
  final uri = previewLink(link);
  if (uri == null) {
    openLink(context, link);
    return;
  }
  final isVideo = uri.host == 'www.youtube-nocookie.com';
  LocalStore.recordActivity({
    'id': (item['id'] ?? link).toString(),
    'kind': isVideo ? 'video' : 'resource',
    'title': item['title']?.toString() ?? 'Viewer',
    'subject': item['subject']?.toString() ?? '',
    'chapter': (item['year'] ?? item['chapter'] ?? '').toString(),
    'category': item['category']?.toString() ?? (isVideo ? 'videos' : 'notes'),
    'link': link,
  });
  pushWithLoader(
    context,
    (_) => Reader(
      title: item['title']?.toString() ?? 'Viewer',
      uri: uri,
      original: link,
      subject: item['subject']?.toString() ?? '',
      category: item['category']?.toString() ?? '',
      chapter: (item['year'] ?? item['chapter'] ?? '').toString(),
    ),
  );
}

enum _DrawTool { none, highlight, eraser }

class Reader extends StatefulWidget {
  final String title, original, subject, category, chapter;
  final Uri uri;
  final String? initialOfflinePath;
  const Reader({
    super.key,
    required this.title,
    required this.uri,
    required this.original,
    this.subject = '',
    this.category = '',
    this.chapter = '',
    this.initialOfflinePath,
  });
  @override
  State<Reader> createState() => _ReaderState();
}

class _ReaderState extends State<Reader> {
  static const _highlightColors = <Color>[
    Color(0x66FFEB3B), // Yellow
    Color(0x664CAF50), // Green
    Color(0x66E91E63), // Pink
    Color(0x662196F3), // Blue
  ];

  WebViewController? controller;
  final TransformationController _zoomCtrl = TransformationController();
  double _zoom = 1.0;

  bool fullscreen = false, failed = false;
  int progress = 0;

  // Offline download state
  String? _offlinePath;
  bool _downloading = false;

  // Local PDF highlighter state (offline, SharedPreferences only)
  _DrawTool _tool = _DrawTool.none;
  int _colorIdx = 0;
  List<Map<String, dynamic>> _strokes = [];
  Map<String, dynamic>? _activeStroke;

  bool get video => widget.uri.host == 'www.youtube-nocookie.com';
  String get _docKey => LocalStore.safeDocKey(widget.original);

  @override
  void initState() {
    super.initState();
    _offlinePath = widget.initialOfflinePath;
    if (video) {
      fullscreen = true;
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      _initWebView();
    } else {
      _loadLocalStateAndOpen();
    }
  }

  Future<void> _loadLocalStateAndOpen() async {
    final savedStrokes = await LocalStore.loadHighlights(_docKey);
    final savedPath =
        _offlinePath ?? await LocalStore.getOfflineFilePath(widget.original);
    if (!mounted) return;
    setState(() {
      _strokes = savedStrokes;
      _offlinePath = savedPath;
    });
    if (savedPath == null) {
      _initWebView();
    }
  }

  void _initWebView() {
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(video ? Colors.black : Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (!request.isMainFrame || request.url == 'about:blank') {
              return NavigationDecision.navigate;
            }
            final next = webLink(request.url);
            if (next != null &&
                next.scheme == 'https' &&
                [
                  widget.uri.host,
                  'drive.google.com',
                  'docs.google.com',
                  'www.youtube.com',
                  'youtube.com',
                ].contains(next.host)) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onProgress: (n) {
            if (mounted) setState(() => progress = n);
          },
          onWebResourceError: (e) {
            if (mounted && e.isForMainFrame == true) {
              setState(() => failed = true);
            }
          },
        ),
      );
    load();
  }

  @override
  void dispose() {
    _zoomCtrl.dispose();
    if (video) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
    }
    super.dispose();
  }

  void load() {
    if (controller == null) return;
    setState(() {
      progress = 0;
      failed = false;
    });
    if (video) {
      final embedUrl = widget.uri.replace(
        queryParameters: {
          ...widget.uri.queryParameters,
          'autoplay': '1',
          'controls': '1',
          'fs': '1',
          'rel': '0',
          'modestbranding': '1',
          'playsinline': '1',
        },
      );
      controller!.loadHtmlString(
        '<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1.0,maximum-scale=1.0,user-scalable=no"><style>html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden}iframe{position:fixed;inset:0;width:100%;height:100%;border:0}</style></head><body><iframe allowfullscreen allow="autoplay; encrypted-media; fullscreen; picture-in-picture" src="$embedUrl"></iframe></body></html>',
        baseUrl: 'https://ultra10th.in/',
      );
    } else {
      controller!.loadRequest(widget.uri);
    }
  }

  void _setZoom(double next) {
    final clamped = next.clamp(1.0, 3.5);
    setState(() {
      _zoom = clamped;
      _zoomCtrl.value = Matrix4.identity()..scaleByDouble(clamped, clamped, 1.0, 1.0);
    });
  }

  Future<void> _handleDownload() async {
    if (_downloading) return;
    if (_offlinePath != null) {
      await LocalStore.deleteOfflineDoc(_docKey);
      if (!mounted) return;
      setState(() => _offlinePath = null);
      if (controller == null) _initWebView();
      feedbackMessage(context, 'Removed from offline storage.');
      return;
    }
    setState(() => _downloading = true);
    try {
      final path = await LocalStore.downloadForOffline(
        title: widget.title,
        originalUrl: widget.original,
        subject: widget.subject,
        category: widget.category,
        chapter: widget.chapter,
      );
      if (!mounted) return;
      setState(() => _offlinePath = path);
      feedbackMessage(context, 'Saved inside app for offline reading!');
    } catch (e) {
      if (mounted) {
        feedbackMessage(
          context,
          'Download failed: ${e.toString().replaceFirst('Exception: ', '')}',
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  void _eraseAt(Offset normalized) {
    final before = _strokes.length;
    _strokes.removeWhere((s) {
      final pts = (s['points'] as List? ?? []);
      return pts.any((p) {
        final dx = (p[0] as num).toDouble() - normalized.dx;
        final dy = (p[1] as num).toDouble() - normalized.dy;
        return (dx * dx + dy * dy) < (0.045 * 0.045);
      });
    });
    if (_strokes.length != before) {
      setState(() {});
      LocalStore.saveHighlights(_docKey, _strokes);
    }
  }

  Future<void> _clearAllHighlights() async {
    setState(() => _strokes = []);
    await LocalStore.saveHighlights(_docKey, _strokes);
  }

  Widget _buildPdfContent() {
    if (_offlinePath != null) {
      return PDFView(
        filePath: _offlinePath!,
        enableSwipe: true,
        swipeHorizontal: false,
        autoSpacing: true,
        pageFling: false,
        onError: (_) {
          if (mounted) {
            setState(() => _offlinePath = null);
            _initWebView();
          }
        },
      );
    }
    if (failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Preview unavailable. Check access and connection.'),
            TextButton(onPressed: load, child: const Text('Try again')),
          ],
        ),
      );
    }
    if (controller == null) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF111111)),
      );
    }
    return WebViewWidget(controller: controller!);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: video ? Colors.black : Colors.white,
      appBar: fullscreen
          ? null
          : AppBar(
              title: Text(
                widget.title,
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
              ),
              actions: [
                if (!video)
                  IconButton(
                    tooltip: _offlinePath != null
                        ? 'Remove offline copy'
                        : 'Save for offline',
                    onPressed: _downloading ? null : _handleDownload,
                    icon: _downloading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF111111),
                            ),
                          )
                        : Icon(
                            _offlinePath != null
                                ? Icons.offline_pin_rounded
                                : Icons.download_for_offline_outlined,
                            color: _offlinePath != null
                                ? const Color(0xFF15803D)
                                : const Color(0xFF111111),
                          ),
                  ),
                if (!video && _offlinePath == null)
                  IconButton(
                    tooltip: 'Reload',
                    onPressed: load,
                    icon: const Icon(Icons.refresh),
                  ),
                IconButton(
                  tooltip: 'Fullscreen',
                  onPressed: () => setState(() => fullscreen = true),
                  icon: const Icon(Icons.fullscreen),
                ),
              ],
            ),
      body: SafeArea(
        top: !video,
        bottom: !video,
        left: false,
        right: false,
        child: video
            ? Stack(
                children: [
                  if (!failed && controller != null)
                    Positioned.fill(child: WebViewWidget(controller: controller!))
                  else if (failed)
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Preview unavailable. Check access and connection.',
                            style: TextStyle(color: Colors.white),
                          ),
                          TextButton(
                            onPressed: load,
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    ),
                  if (progress < 100 && !failed)
                    LinearProgressIndicator(
                      value: progress == 0 ? null : progress / 100,
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Material(
                      color: Colors.black54,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Back',
                        color: Colors.white,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  if (progress < 100 && !failed && _offlinePath == null)
                    LinearProgressIndicator(
                      value: progress == 0 ? null : progress / 100,
                      color: const Color(0xFF111111),
                      backgroundColor: const Color(0xFFE5E5E5),
                    ),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: InteractiveViewer(
                            transformationController: _zoomCtrl,
                            minScale: 1.0,
                            maxScale: 3.5,
                            panEnabled: _tool == _DrawTool.none && _zoom > 1.0,
                            scaleEnabled: _tool == _DrawTool.none,
                            onInteractionEnd: (_) {
                              final s = _zoomCtrl.value.getMaxScaleOnAxis();
                              if (mounted) setState(() => _zoom = s);
                            },
                            child: LayoutBuilder(
                              builder: (ctx, constraints) {
                                final size = Size(
                                  constraints.maxWidth,
                                  constraints.maxHeight,
                                );
                                return Stack(
                                  children: [
                                    Positioned.fill(child: _buildPdfContent()),
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        ignoring: _tool == _DrawTool.none,
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onPanStart: (d) {
                                            final nx = (d.localPosition.dx / size.width).clamp(0.0, 1.0);
                                            final ny = (d.localPosition.dy / size.height).clamp(0.0, 1.0);
                                            if (_tool == _DrawTool.eraser) {
                                              _eraseAt(Offset(nx, ny));
                                            } else if (_tool == _DrawTool.highlight) {
                                              setState(() {
                                                _activeStroke = {
                                                  'color': _highlightColors[_colorIdx].toARGB32(),
                                                  'points': [
                                                    [nx, ny],
                                                  ],
                                                };
                                                _strokes.add(_activeStroke!);
                                              });
                                            }
                                          },
                                          onPanUpdate: (d) {
                                            final nx = (d.localPosition.dx / size.width).clamp(0.0, 1.0);
                                            final ny = (d.localPosition.dy / size.height).clamp(0.0, 1.0);
                                            if (_tool == _DrawTool.eraser) {
                                              _eraseAt(Offset(nx, ny));
                                            } else if (_tool == _DrawTool.highlight && _activeStroke != null) {
                                              setState(() {
                                                (_activeStroke!['points'] as List).add([nx, ny]);
                                              });
                                            }
                                          },
                                          onPanEnd: (_) {
                                            if (_activeStroke != null) {
                                              _activeStroke = null;
                                              LocalStore.saveHighlights(_docKey, _strokes);
                                            }
                                          },
                                          child: CustomPaint(
                                            painter: _HighlightPainter(_strokes),
                                            size: size,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                        if (fullscreen)
                          Positioned(
                            top: 10,
                            left: 10,
                            child: Material(
                              color: Colors.black54,
                              shape: const CircleBorder(),
                              child: IconButton(
                                tooltip: 'Exit fullscreen',
                                color: Colors.white,
                                onPressed: () => setState(() => fullscreen = false),
                                icon: const Icon(Icons.fullscreen_exit_rounded),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Clean bottom PDF Toolbar: Zoom In/Out + Highlighter + Eraser
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFFFFF),
                      border: Border(top: BorderSide(color: Color(0xFFE5E5E5))),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Zoom out',
                            visualDensity: VisualDensity.compact,
                            onPressed: _zoom > 1.01 ? () => _setZoom(_zoom - 0.5) : null,
                            icon: const Icon(Icons.zoom_out_rounded, size: 22),
                          ),
                          GestureDetector(
                            onTap: () => _setZoom(1.0),
                            child: Text(
                              '${(_zoom * 100).round()}%',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF111111),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Zoom in',
                            visualDensity: VisualDensity.compact,
                            onPressed: _zoom < 3.49 ? () => _setZoom(_zoom + 0.5) : null,
                            icon: const Icon(Icons.zoom_in_rounded, size: 22),
                          ),
                          Container(
                            width: 1,
                            height: 24,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            color: const Color(0xFFE5E5E5),
                          ),
                          IconButton(
                            tooltip: 'Highlighter',
                            visualDensity: VisualDensity.compact,
                            style: IconButton.styleFrom(
                              backgroundColor: _tool == _DrawTool.highlight
                                  ? const Color(0xFF111111)
                                  : Colors.transparent,
                              foregroundColor: _tool == _DrawTool.highlight
                                  ? Colors.white
                                  : const Color(0xFF111111),
                            ),
                            onPressed: () => setState(() {
                              _tool = _tool == _DrawTool.highlight
                                  ? _DrawTool.none
                                  : _DrawTool.highlight;
                            }),
                            icon: const Icon(Icons.border_color_rounded, size: 20),
                          ),
                          if (_tool == _DrawTool.highlight)
                            for (int i = 0; i < _highlightColors.length; i++)
                              GestureDetector(
                                onTap: () => setState(() => _colorIdx = i),
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  margin: const EdgeInsets.symmetric(horizontal: 3),
                                  decoration: BoxDecoration(
                                    color: _highlightColors[i].withAlpha(220),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: _colorIdx == i
                                          ? const Color(0xFF111111)
                                          : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                          IconButton(
                            tooltip: 'Eraser',
                            visualDensity: VisualDensity.compact,
                            style: IconButton.styleFrom(
                              backgroundColor: _tool == _DrawTool.eraser
                                  ? const Color(0xFF111111)
                                  : Colors.transparent,
                              foregroundColor: _tool == _DrawTool.eraser
                                  ? Colors.white
                                  : const Color(0xFF111111),
                            ),
                            onPressed: () => setState(() {
                              _tool = _tool == _DrawTool.eraser
                                  ? _DrawTool.none
                                  : _DrawTool.eraser;
                            }),
                            icon: const Icon(Icons.auto_fix_normal_rounded, size: 20),
                          ),
                          if (_strokes.isNotEmpty)
                            IconButton(
                              tooltip: 'Clear highlights',
                              visualDensity: VisualDensity.compact,
                              onPressed: _clearAllHighlights,
                              icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _HighlightPainter extends CustomPainter {
  final List<Map<String, dynamic>> strokes;
  const _HighlightPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final colorVal = (s['color'] as num?)?.toInt() ?? 0x66FFEB3B;
      final pts = (s['points'] as List? ?? []);
      if (pts.isEmpty) continue;
      final paint = Paint()
        ..color = Color(colorVal)
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final path = Path();
      final p0 = pts.first as List;
      path.moveTo(
        (p0[0] as num).toDouble() * size.width,
        (p0[1] as num).toDouble() * size.height,
      );
      for (int i = 1; i < pts.length; i++) {
        final p = pts[i] as List;
        path.lineTo(
          (p[0] as num).toDouble() * size.width,
          (p[1] as num).toDouble() * size.height,
        );
      }
      if (pts.length == 1) {
        canvas.drawCircle(
          Offset(
            (p0[0] as num).toDouble() * size.width,
            (p0[1] as num).toDouble() * size.height,
          ),
          9,
          paint..style = PaintingStyle.fill,
        );
      } else {
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HighlightPainter oldDelegate) => true;
}

class OfflineDownloadsScreen extends StatelessWidget {
  const OfflineDownloadsScreen({super.key});

  String _fmtSize(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F7),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF111111),
        title: const Text(
          'Offline Downloads',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: LocalStore.revision,
        builder: (context, _, _) {
          return FutureBuilder<List<Map<String, dynamic>>>(
            future: LocalStore.getOfflineDocs(),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: Color(0xFF111111)),
                );
              }
              final docs = snap.data!;
              if (docs.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'No offline PDFs saved yet.\nOpen any Notes, E-Book or Sample Paper and tap the Download icon to save it inside the app.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF666666), height: 1.5),
                    ),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: docs.length,
                itemBuilder: (context, i) {
                  final d = docs[i];
                  final url = d['originalUrl']?.toString() ?? '';
                  final uri = previewLink(url) ?? Uri.parse('https://ultra10th.in');
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE1E1E1)),
                    ),
                    child: ListTile(
                      leading: const Icon(
                        Icons.offline_pin_rounded,
                        color: Color(0xFF15803D),
                      ),
                      title: Text(
                        d['title']?.toString() ?? 'Offline PDF',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          d['subject']?.toString() ?? '',
                          _fmtSize((d['sizeBytes'] as num?)?.toInt() ?? 0),
                        ].where((s) => s.isNotEmpty).join(' · '),
                      ),
                      trailing: IconButton(
                        tooltip: 'Delete offline copy',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => LocalStore.deleteOfflineDoc(d['key'].toString()),
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => Reader(
                              title: d['title']?.toString() ?? 'Offline PDF',
                              uri: uri,
                              original: url,
                              subject: d['subject']?.toString() ?? '',
                              category: d['category']?.toString() ?? '',
                              chapter: d['chapter']?.toString() ?? '',
                              initialOfflinePath: d['filePath']?.toString(),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

void readNotice(BuildContext context, Data item) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            noticeTypes[item['category']] ?? 'Notice',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          Text(
            item['title'] ?? '',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 14),
          SelectableText(
            item['message'] ?? '',
            style: const TextStyle(height: 1.6),
          ),
          if (webLink(item['link'] ?? '') != null)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: FilledButton.icon(
                onPressed: () => openLink(context, item['link']),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Open notice link'),
              ),
            ),
        ],
      ),
    ),
  );
}
