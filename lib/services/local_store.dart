import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalStore {
  LocalStore._();

  static const _kRecentActivity = 'ultra_recent_activity_v1';
  static const _kMcqResultsPrefix = 'ultra_mcq_result_v1_';
  static const _kProfilePhoto = 'ultra_profile_photo_path_v1';
  static const _kUserDisplayName = 'ultra_user_display_name_v1';

  /// Bumped whenever MCQ results, recent activity, or profile photo change.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static void _notify() => revision.value++;

  // ================= 1. Profile Photo & Name (Local Only) =================

  static Future<void> saveProfilePhoto(String sourcePath) async {
    final prefs = await SharedPreferences.getInstance();
    final docs = await getApplicationDocumentsDirectory();
    final ext = sourcePath.contains('.')
        ? sourcePath.substring(sourcePath.lastIndexOf('.'))
        : '.jpg';
    final dest = File('${docs.path}/ultra_profile_avatar$ext');
    await File(sourcePath).copy(dest.path);
    await prefs.setString(_kProfilePhoto, dest.path);
    _notify();
  }

  static Future<String?> getProfilePhotoPath() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(_kProfilePhoto);
    if (path != null && path.isNotEmpty && await File(path).exists()) {
      return path;
    }
    return null;
  }

  static Future<void> removeProfilePhoto() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(_kProfilePhoto);
    if (path != null) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
    await prefs.remove(_kProfilePhoto);
    _notify();
  }

  static Future<void> saveDisplayName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserDisplayName, trimmed);
  }

  static Future<String?> getDisplayName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kUserDisplayName);
  }

  // ================= 2. MCQ Results (Local Only) =================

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

  // ================= 3. Recent Activity (Local Only) =================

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
    if (!await prefs.remove(_kRecentActivity)) {
      throw StateError('Could not clear recent activity');
    }
    _notify();
  }
}
