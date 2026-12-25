import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/catalog.dart';

void feedbackMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<void> openLink(BuildContext context, String value) async {
  final uri = value == 'mailto:ultra10th@gmail.com'
      ? Uri.parse(value)
      : webLink(value);
  try {
    if (uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {
    /* Show the same recovery message for unsupported handlers. */
  }
  if (context.mounted) {
    feedbackMessage(
      context,
      'Could not open this link. Check the address or contact ultra10th@gmail.com.',
    );
  }
}

void preview(BuildContext context, Data item) {
  final link = item['link'] ?? '';
  final uri = previewLink(link);
  if (uri == null) {
    openLink(context, link);
    return;
  }
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Reader(title: item['title'], uri: uri, original: link),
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
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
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

  void load() {
    setState(() {
      progress = 0;
      failed = false;
    });
    if (video) {
      controller.loadHtmlString(
        '<meta name="viewport" content="width=device-width"><style>body{margin:0;background:black}iframe{width:100%;height:100%;border:0}</style><iframe allowfullscreen allow="autoplay; encrypted-media" src="${widget.uri}"></iframe>',
        baseUrl: 'https://ultra10th.in/',
      );
    } else {
      controller.loadRequest(widget.uri);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: fullscreen
        ? null
        : AppBar(
            title: Text(widget.title, style: const TextStyle(fontSize: 16)),
            actions: [
              if (video)
                IconButton(
                  tooltip: 'Open in YouTube',
                  icon: const Icon(Icons.open_in_new),
                  onPressed: () => openLink(context, widget.original),
                ),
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
      child: Stack(
        children: [
          if (!failed)
            Positioned.fill(child: WebViewWidget(controller: controller))
          else
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Preview unavailable. Check access and connection.',
                  ),
                  TextButton(onPressed: load, child: const Text('Try again')),
                ],
              ),
            ),
          if (progress < 100 && !failed)
            LinearProgressIndicator(
              value: progress == 0 ? null : progress / 100,
            ),
          if (fullscreen)
            Positioned(
              top: 6,
              right: 6,
              child: IconButton.filled(
                onPressed: () => setState(() => fullscreen = false),
                icon: const Icon(Icons.fullscreen_exit),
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
