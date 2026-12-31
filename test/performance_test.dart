import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_10th_app/screens/study_hub.dart';
import 'package:ultra_10th_app/services/otp_service.dart';

void main() {
  testWidgets('search applies only the last edit, clears and cancels', (tester) async {
    final delay = SearchDelay();
    final results = <String>[];
    delay.run('m', results.add);
    await tester.pump(const Duration(milliseconds: 150));
    delay.run('math', results.add);
    await tester.pump(const Duration(milliseconds: 200));
    expect(results, isEmpty);
    await tester.pump(const Duration(milliseconds: 80));
    expect(results, ['math']);
    delay.run('science', results.add);
    delay.run('', results.add);
    expect(results, ['math', '']);
    delay.run('other', results.add);
    delay.cancel();
    await tester.pump(const Duration(seconds: 1));
    expect(results, ['math', '']);
  });

  test('OTP gate blocks concurrent sends, pauses and recovers', () {
    final gate = OtpGate();
    final now = DateTime.utc(2026);
    for (var i = 0; i < 3; i++) {
      gate.begin(now);
      expect(() => gate.begin(now), throwsException);
      gate.failure(now);
      gate.finish();
    }
    expect(() => gate.begin(now.add(const Duration(seconds: 29))), throwsException);
    final later = now.add(const Duration(seconds: 30));
    gate.begin(later);
    gate.success();
    gate.finish();
    gate.begin(later);
    gate.failure(later);
    gate.finish();
    gate.begin(later);
    gate.finish();
  });
}
