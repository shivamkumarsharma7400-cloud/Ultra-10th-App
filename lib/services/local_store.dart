import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalStore {
  LocalStore._();

  static const _kRecentActivity = 'ultra_recent_activity_v1';
  static const _kOfflineDocs = 'ultra_offline_docs_v1';
  static const _kMcqResultsPrefix = 'ultra_mcq_result_v1_';
  static const _kHighlightsPrefix = 'ultra_pdf_highlights_v1_';

  /// Bumped whenever MCQ results or recent activity change so UI refreshes live.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static void _notify() => revision.value++;

  // ================= 1. MCQ Results (Local Only) =================

  static Future<void> saveMcqResult({
    required String testId,
    required String title,
    required String subject,
    required int score,
    required int total,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final pct = total > 0 ? ((score / total) * 100).round() : 0;
    await prefs.setString(
      '$_kMcqResultsPrefix$testId',
      jsonEncode({
        'testId': testId,
        'title': title,
        'subject': subject,
        'score': score,
        'total': total,
        'percentage': pct,
        'attemptedAt': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    _notify();
  }

  static Future<Map<String, dynamic>?> getMcqResult(String testId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_kMcqResultsPrefix$testId');
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, Map<String, dynamic>>> getAllMcqResults() async {
    final prefs = await SharedPreferences.getInstance();
    final out = <String, Map<String, dynamic>>{};
    for (final key in prefs.getKeys()) {
      if (key.startsWith(_kMcqResultsPrefix)) {
        final raw = prefs.getString(key);
        if (raw == null) continue;
        try {
          final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
          final id = key.substring(_kMcqResultsPrefix.length);
          out[id] = map;
        } catch (_) {}
      }
    }
    return out;
  }

  // ================= 2. Recent Activity (Local Only) =================

  static Future<void> recordActivity(Map<String, dynamic> entry) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await getRecentActivity();
    final key = '${entry['kind']}:${entry['id']}';
    list.removeWhere((e) => '${e['kind']}:${e['id']}' == key);
    list.insert(0, {
      ...entry,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
    if (list.length > 10) {
      list.removeRange(10, list.length);
    }
    await prefs.setString(_kRecentActivity, jsonEncode(list));
    _notify();
  }

  static Future<List<Map<String, dynamic>>> getRecentActivity() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kRecentActivity);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> clearRecentActivity() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kRecentActivity);
    _notify();
  }

  // ================= 3. PDF Highlighter Strokes (Local Only) =================

  static Future<void> saveHighlights(
    String docKey,
    List<Map<String, dynamic>> strokes,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_kHighlightsPrefix$docKey', jsonEncode(strokes));
  }

  static Future<List<Map<String, dynamic>>> loadHighlights(
    String docKey,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_kHighlightsPrefix$docKey');
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  // ================= 4. App-Private Offline PDF Storage =================

  static String safeDocKey(String url) {
    final bytes = utf8.encode(url.trim());
    return base64Url.encode(bytes).replaceAll('=', '').replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  }

  static String? driveDownloadUrl(String originalUrl) {
    final uri = Uri.tryParse(originalUrl.trim());
    if (uri == null) return null;
    if (uri.host.contains('drive.google.com')) {
      final parts = uri.pathSegments;
      final dIdx = parts.indexOf('d');
      final id = dIdx >= 0 && parts.length > dIdx + 1
          ? parts[dIdx + 1]
          : uri.queryParameters['id'];
      if (id != null && id.isNotEmpty) {
        return 'https://drive.google.com/uc?export=download&id=$id';
      }
    }
    if (uri.scheme == 'https' || uri.scheme == 'http') {
      return originalUrl.trim();
    }
    return null;
  }

  static Future<Directory> _offlineDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/ultra_offline_pdfs');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<String?> getOfflineFilePath(String originalUrl) async {
    final docs = await getOfflineDocs();
    final key = safeDocKey(originalUrl);
    for (final d in docs) {
      if (d['key'] == key) {
        final path = d['filePath']?.toString();
        if (path != null && await File(path).exists()) {
          return path;
        }
      }
    }
    return null;
  }

  static Future<List<Map<String, dynamic>>> getOfflineDocs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kOfflineDocs);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<String> downloadForOffline({
    required String title,
    required String originalUrl,
    required String subject,
    required String category,
    String chapter = '',
  }) async {
    final dlUrl = driveDownloadUrl(originalUrl);
    if (dlUrl == null) {
      throw Exception('Invalid download link.');
    }
    final dir = await _offlineDir();
    final key = safeDocKey(originalUrl);
    final fileName = key.length > 64 ? key.substring(0, 64) : key;
    final file = File('${dir.path}/$fileName.pdf');

    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 20);
    try {
      var target = Uri.parse(dlUrl);
      HttpClientResponse? response;
      for (int hop = 0; hop < 5; hop++) {
        final req = await client.getUrl(target);
        req.followRedirects = false;
        final res = await req.close();
        if (res.isRedirect && res.headers.value(HttpHeaders.locationHeader) != null) {
          final loc = res.headers.value(HttpHeaders.locationHeader)!;
          target = target.resolve(loc);
          await res.drain<void>();
          continue;
        }
        response = res;
        break;
      }
      if (response == null || response.statusCode != 200) {
        throw Exception('Could not download file. Make sure sharing is public.');
      }
      final sink = file.openWrite();
      await response.pipe(sink);
    } finally {
      client.close(force: true);
    }

    final size = await file.length();
    if (size < 100) {
      if (await file.exists()) await file.delete();
      throw Exception('Downloaded file is empty or protected.');
    }

    final prefs = await SharedPreferences.getInstance();
    final docs = await getOfflineDocs();
    docs.removeWhere((d) => d['key'] == key);
    docs.insert(0, {
      'key': key,
      'title': title,
      'originalUrl': originalUrl,
      'subject': subject,
      'category': category,
      'chapter': chapter,
      'filePath': file.path,
      'sizeBytes': size,
      'downloadedAt': DateTime.now().millisecondsSinceEpoch,
    });
    await prefs.setString(_kOfflineDocs, jsonEncode(docs));
    _notify();
    return file.path;
  }

  static Future<void> deleteOfflineDoc(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final docs = await getOfflineDocs();
    final target = docs.where((d) => d['key'] == key).toList();
    for (final d in target) {
      final path = d['filePath']?.toString();
      if (path != null) {
        final f = File(path);
        if (await f.exists()) await f.delete();
      }
    }
    docs.removeWhere((d) => d['key'] == key);
    await prefs.setString(_kOfflineDocs, jsonEncode(docs));
    _notify();
  }
}
