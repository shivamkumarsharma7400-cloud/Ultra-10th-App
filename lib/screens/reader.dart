import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/catalog.dart';
import '../services/local_store.dart';

void feedbackMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Shows a clean B&W circular loader before pushing a new page.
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
    ),
  );
}

class Reader extends StatefulWidget {
  final String title, original;
  final Uri uri;
  const Reader({
    super.key,
    required this.title,
    required this.uri,
    required this.original,
  });
  @override
  State<Reader> createState() => _ReaderState();
}

class _ReaderState extends State<Reader> {
  late final WebViewController controller;
  bool fullscreen = false, failed = false;
  int progress = 0;
  bool get video => widget.uri.host == 'www.youtube-nocookie.com';

  @override
  void initState() {
    super.initState();
    if (video) {
      fullscreen = true;
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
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
    if (video) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
    }
    super.dispose();
  }

  void load() {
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
      controller.loadHtmlString(
        '<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1.0,maximum-scale=1.0,user-scalable=no"><style>html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden}iframe{position:fixed;inset:0;width:100%;height:100%;border:0}</style></head><body><iframe allowfullscreen allow="autoplay; encrypted-media; fullscreen; picture-in-picture" src="$embedUrl"></iframe></body></html>',
        baseUrl: 'https://ultra10th.in/',
      );
    } else {
      controller.loadRequest(widget.uri);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: video ? Colors.black : Colors.white,
    appBar: fullscreen
        ? null
        : AppBar(
            title: Text(widget.title, style: const TextStyle(fontSize: 16)),
            actions: [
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
      child: Stack(
        children: [
          if (!failed)
            Positioned.fill(child: WebViewWidget(controller: controller))
          else
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Preview unavailable. Check access and connection.',
                    style: TextStyle(color: video ? Colors.white : Colors.black),
                  ),
                  TextButton(onPressed: load, child: const Text('Try again')),
                ],
              ),
            ),
          if (progress < 100 && !failed)
            LinearProgressIndicator(
              value: progress == 0 ? null : progress / 100,
              color: video ? Colors.white : const Color(0xFF111111),
              backgroundColor: video ? Colors.white24 : const Color(0xFFE5E5E5),
            ),
          if (fullscreen)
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
      ),
    ),
  );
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
