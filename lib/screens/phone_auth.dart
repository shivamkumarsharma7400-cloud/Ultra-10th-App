import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/user_model.dart';
import '../services/otp_service.dart';
import 'study_hub.dart';

class PhoneAuth extends StatefulWidget {
  final bool signup;
  const PhoneAuth({super.key, required this.signup});
  @override
  State<PhoneAuth> createState() => _PhoneAuthState();
}

class _PhoneAuthState extends State<PhoneAuth> {
  String name = '', number = '', code = '';
  String? activeMobile, error;
  bool otpSent = false, busy = false, verifying = false;
  int wait = 0;
  Timer? timer;

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void failed(Object e) {
    if (!mounted) return;
    setState(() {
      busy = verifying = false;
      error = e.toString().replaceFirst('Exception: ', '');
    });
  }

  void _startCooldown() {
    setState(() => wait = 30);
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => wait--);
      if (wait <= 0) t.cancel();
    });
  }

  Future<void> send() async {
    final mobile = indianMobile(number);
    if (mobile == null || (widget.signup && name.trim().isEmpty)) {
      return failed(
        'Enter a valid Indian mobile number${widget.signup ? ' and name' : ''}.',
      );
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await OtpService.sendOtp(mobile);
      if (!mounted) return;
      setState(() {
        activeMobile = mobile;
        otpSent = true;
        busy = false;
        code = '';
      });
      _startCooldown();
    } catch (e) {
      failed(e);
    }
  }

  Future<void> verify() async {
    final mobile = activeMobile;
    if (mobile == null || verifying) return;
    if (!RegExp(r'^\d{6}$').hasMatch(code.trim())) {
      return failed('Enter your six-digit code.');
    }
    FocusScope.of(context).unfocus();
    setState(() {
      verifying = busy = true;
      error = null;
    });
    try {
      OtpService.verifyOtp(mobile, code);

      final uid = 'otp_student_$mobile';
      String displayName = widget.signup && name.trim().isNotEmpty
          ? name.trim()
          : 'Student';
      String email = '';
      String role = 'student';

      try {
        final docRef = FirebaseFirestore.instance.collection('students').doc(uid);
        final snap = await docRef.get();
        if (snap.exists && snap.data() != null) {
          final data = snap.data()!;
          displayName = (data['name'] as String?)?.trim().isNotEmpty == true
              ? (data['name'] as String).trim()
              : displayName;
          email = (data['email'] as String?) ?? '';
          role = (data['role'] as String?) ?? 'student';
        }
        await docRef.set({
          'name': displayName,
          'email': email,
          'mobile': mobile,
          'role': role,
          'provider': 'otp',
          'mobileVerified': true,
          'lastLoginAt': FieldValue.serverTimestamp(),
          if (!snap.exists) 'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {
        // Proceed with verified OTP session even if Firestore rules restrict unauth write.
      }

      final user = UserModel(
        uid: uid,
        name: displayName,
        email: email,
        mobile: mobile,
        role: role,
      );

      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => StudyHub(user: user)),
        (_) => false,
      );
    } catch (e) {
      failed(e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF7F7F7),
    appBar: AppBar(
      backgroundColor: Colors.white,
      foregroundColor: const Color(0xFF111111),
      title: Text(
        widget.signup ? 'Sign up with OTP' : 'Sign in with OTP',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE1E1E1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.signup) ...[
                TextField(
                  enabled: !otpSent && !busy,
                  onChanged: (v) => name = v,
                  decoration: InputDecoration(
                    labelText: 'Student name',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              TextField(
                keyboardType: TextInputType.phone,
                enabled: !otpSent && !busy,
                onChanged: (v) => number = v,
                decoration: InputDecoration(
                  labelText: 'Mobile number',
                  prefixText: '+91 ',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (!otpSent)
                const Text(
                  'A 6-digit OTP will be sent to your mobile number via SMS.',
                  style: TextStyle(color: Color(0xFF666666), fontSize: 13),
                )
              else ...[
                Text(
                  'OTP sent to +91 $activeMobile',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF111111),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  onChanged: (v) => code = v,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6,
                  ),
                  decoration: InputDecoration(
                    labelText: '6-digit OTP',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
                  style: const TextStyle(
                    color: Color(0xFFDC2626),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF111111),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: busy ? null : (otpSent ? verify : send),
                  child: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          otpSent ? 'Verify OTP' : 'Send OTP',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
              if (otpSent) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: busy
                          ? null
                          : () {
                              if (activeMobile != null) {
                                OtpService.clear(activeMobile!);
                              }
                              timer?.cancel();
                              setState(() {
                                otpSent = false;
                                activeMobile = null;
                                code = '';
                                error = null;
                                wait = 0;
                              });
                            },
                      child: const Text('Change number'),
                    ),
                    TextButton(
                      onPressed: busy || wait > 0 ? null : send,
                      child: Text(wait > 0 ? 'Resend in ${wait}s' : 'Resend OTP'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
