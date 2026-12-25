import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/catalog.dart';

class WidgetSync {
  static const _channel = MethodChannel('com.ultra10th.app/widget');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> hasWidget() async {
    if (!_isAndroid) return true;
    try {
      final result = await _channel.invokeMethod<bool>('hasWidget');
      return result ?? false;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> requestPinWidget() async {
    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('requestPinWidget');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> syncWidget({
    String? examDate,
    String? noticeTitle,
    String? noticeBody,
  }) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('updateWidget', {
        if (examDate != null) 'examDate': examDate,
        if (noticeTitle != null) 'noticeTitle': noticeTitle,
        if (noticeBody != null) 'noticeBody': noticeBody,
      });
    } on MissingPluginException {
      // Safe no-op in widget tests or older builds.
    } catch (_) {
      // Ignore platform channel errors silently.
    }
  }

  static Future<void> syncFromFirestore() async {
    if (!_isAndroid) return;
    try {
      final db = FirebaseFirestore.instance;
      final examSnap =
          await db.collection('app_config').doc('board_exam').get();
      final examDate = examSnap.data()?['examDate'] as String?;

      final noticeSnap = await db.collection(notices).get();
      final active = noticeSnap.docs
          .where((d) => d.data()['isActive'] != false)
          .toList();
      active.sort((a, b) {
        final ta = a.data()['createdAt'];
        final tb = b.data()['createdAt'];
        final ma = ta is Timestamp ? ta.millisecondsSinceEpoch : 0;
        final mb = tb is Timestamp ? tb.millisecondsSinceEpoch : 0;
        return mb.compareTo(ma);
      });
      final latest = active.isNotEmpty ? active.first.data() : null;
      await syncWidget(
        examDate: examDate,
        noticeTitle: latest?['title'] as String?,
        noticeBody: latest?['message'] as String?,
      );
    } catch (_) {
      // Ignore transient network errors.
    }
  }
}
