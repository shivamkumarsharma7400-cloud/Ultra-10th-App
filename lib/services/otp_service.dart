import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

class OtpSession {
  final String otp;
  final DateTime sentAt;
  final DateTime expiresAt;
  int attempts;

  OtpSession({
    required this.otp,
    required this.sentAt,
    required this.expiresAt,
    this.attempts = 0,
  });
}

/// APITxT OTP Service for Ultra 10th App (mirrors website src/services/otpService.js).
class OtpService {
  static const _apiUrl = 'https://apitxt.com/api/sendOTP';
  static const _apiKey = 'ZixXxOOvaxC5uwWo4LsFvxoMFID-3ZPv7WsE6CcUg84';
  static const _expiry = Duration(minutes: 5);
  static const _resendCooldown = Duration(seconds: 30);
  static const _maxAttempts = 5;

  static final Map<String, OtpSession> _sessions = {};

  static String _generateOtp() {
    final rng = Random.secure();
    return (100000 + rng.nextInt(900000)).toString();
  }

  static void clear(String tenDigitMobile) {
    _sessions.remove(tenDigitMobile);
  }

  static final _gate = OtpGate();

  static Future<void> sendOtp(String tenDigitMobile) async {
    _gate.begin(DateTime.now());
    try {
      await _send(tenDigitMobile);
    } finally {
      _gate.finish();
    }
  }

  static Future<void> _send(String tenDigitMobile) async {
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(tenDigitMobile)) {
      throw Exception('Enter a valid Indian mobile number.');
    }

    final existing = _sessions[tenDigitMobile];
    if (existing != null) {
      final elapsed = DateTime.now().difference(existing.sentAt);
      if (elapsed < _resendCooldown) {
        final wait = (_resendCooldown - elapsed).inSeconds + 1;
        throw Exception('Please wait ${wait}s before requesting another OTP.');
      }
    }

    final otp = _generateOtp();
    final apiMobile = '91$tenDigitMobile';
    final body =
        'authkey=${Uri.encodeQueryComponent(_apiKey)}'
        '&mobile=${Uri.encodeQueryComponent(apiMobile)}'
        '&otp=${Uri.encodeQueryComponent(otp)}';

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.postUrl(Uri.parse(_apiUrl));
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/x-www-form-urlencoded',
      );
      request.write(body);
      const timeout = Duration(seconds: 15);
      final response = await request.close().timeout(timeout);
      if (response.statusCode >= 500 || response.statusCode == 429) {
        _gate.failure(DateTime.now());
        throw Exception('OTP service busy. Please try again later.');
      }
      final responseBody = await response.transform(utf8.decoder).join().timeout(timeout);
      _gate.success();

      Map<String, dynamic>? data;
      try {
        data = jsonDecode(responseBody) as Map<String, dynamic>?;
      } catch (_) {
        data = null;
      }

      final status = (data?['status'] ?? '').toString().toLowerCase();
      final failed =
          response.statusCode < 200 ||
          response.statusCode >= 300 ||
          status == 'error' ||
          status == 'auth_failed' ||
          status == 'failed' ||
          data?['error'] != null;

      if (failed) {
        final msg =
            data?['message']?.toString() ??
            data?['error']?.toString() ??
            'Failed to send OTP. Please try again.';
        throw Exception(msg);
      }

      final now = DateTime.now();
      _sessions[tenDigitMobile] = OtpSession(
        otp: otp,
        sentAt: now,
        expiresAt: now.add(_expiry),
      );
    } on TimeoutException {
      _gate.failure(DateTime.now());
      throw Exception('OTP request timed out. Please try again later.');
    } on SocketException {
      _gate.failure(DateTime.now());
      throw Exception('Turn on Internet and try again.');
    } finally {
      client.close(force: true);
    }
  }

  static void verifyOtp(String tenDigitMobile, String rawCode) {
    final code = rawCode.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) {
      throw Exception('Enter your six-digit code.');
    }

    final session = _sessions[tenDigitMobile];
    if (session == null) {
      throw Exception('OTP session expired. Please request a new OTP.');
    }

    if (DateTime.now().isAfter(session.expiresAt)) {
      _sessions.remove(tenDigitMobile);
      throw Exception('OTP expired. Please request a new OTP.');
    }

    if (session.attempts >= _maxAttempts) {
      _sessions.remove(tenDigitMobile);
      throw Exception('Too many incorrect attempts. Request a new OTP.');
    }

    if (code != session.otp) {
      session.attempts += 1;
      final remaining = _maxAttempts - session.attempts;
      if (remaining <= 0) {
        _sessions.remove(tenDigitMobile);
        throw Exception('Too many incorrect attempts. Request a new OTP.');
      }
      throw Exception(
        'Incorrect OTP. $remaining attempt${remaining == 1 ? '' : 's'} remaining.',
      );
    }

    _sessions.remove(tenDigitMobile);
  }
}


class OtpGate {
  bool _busy = false;
  int _failures = 0;
  DateTime? _retryAt;

  void begin(DateTime now) {
    if (_busy) throw Exception('An OTP request is already in progress.');
    if (_retryAt != null && now.isBefore(_retryAt!)) {
      throw Exception('OTP service unavailable. Try again in ${_retryAt!.difference(now).inSeconds + 1}s.');
    }
    _busy = true;
  }

  void finish() => _busy = false;

  void failure(DateTime now) {
    if (++_failures >= 3) {
      _retryAt = now.add(const Duration(seconds: 30));
    }
  }

  void success() {
    _failures = 0;
    _retryAt = null;
  }
}
