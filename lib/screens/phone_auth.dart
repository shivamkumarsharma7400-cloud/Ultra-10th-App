import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/user_model.dart';
import '../services/firebase_service.dart';
import 'study_hub.dart';

class PhoneAuth extends StatefulWidget {
  final bool signup;
  const PhoneAuth({super.key, required this.signup});
  @override
  State<PhoneAuth> createState() => _PhoneAuthState();
}

class _PhoneAuthState extends State<PhoneAuth> {
  String name = '', number = '', code = '';
  String? verificationId, error;
  int? resendToken;
  bool busy = false, verifying = false;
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
      error = e is FirebaseAuthException
          ? e.message ?? 'Could not verify your number.'
          : e.toString().replaceFirst('Exception: ', '');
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
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: '+91$mobile',
        forceResendingToken: resendToken,
        verificationCompleted: verify,
        verificationFailed: failed,
        codeSent: (id, token) {
          if (!mounted || verifying) return;
          setState(() {
            verificationId = id;
            resendToken = token;
            busy = false;
            wait = 30;
          });
          timer?.cancel();
          timer = Timer.periodic(const Duration(seconds: 1), (t) {
            setState(() => wait--);
            if (wait == 0) t.cancel();
          });
        },
        codeAutoRetrievalTimeout: (_) {},
      );
    } catch (e) {
      failed(e);
    }
  }

  Future<void> verify(PhoneAuthCredential credential) async {
    if (!mounted || verifying) return;
    setState(() {
      verifying = busy = true;
      error = null;
    });
    try {
      final user = await FirebaseService().phone(
        credential,
        widget.signup,
        name.trim(),
      );
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => StudyHub(user: user)),
          (_) => false,
        );
      }
    } catch (e) {
      failed(e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.signup ? 'Sign up by phone' : 'Sign in by phone'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (widget.signup)
          TextField(
            enabled: verificationId == null && !busy,
            onChanged: (v) => name = v,
            decoration: const InputDecoration(labelText: 'Student name'),
          ),
        TextField(
          keyboardType: TextInputType.phone,
          enabled: verificationId == null && !busy,
          onChanged: (v) => number = v,
          decoration: const InputDecoration(
            labelText: 'Mobile number',
            prefixText: '+91 ',
          ),
        ),
        const SizedBox(height: 20),
        if (verificationId == null)
          const Text(
            'Firebase will verify your phone number by SMS. Standard rates may apply.',
          )
        else
          TextField(
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            onChanged: (v) => code = v,
            decoration: const InputDecoration(labelText: '6-digit OTP'),
          ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy
              ? null
              : verificationId == null
              ? send
              : () {
                  if (!RegExp(r'^\d{6}$').hasMatch(code)) {
                    return failed('Enter your six-digit code.');
                  }
                  verify(
                    PhoneAuthProvider.credential(
                      verificationId: verificationId!,
                      smsCode: code,
                    ),
                  );
                },
          child: Text(
            busy
                ? 'Please wait…'
                : verificationId == null
                ? 'Send OTP'
                : 'Verify OTP',
          ),
        ),
        if (verificationId != null)
          TextButton(
            onPressed: busy || wait > 0 ? null : send,
            child: Text(wait > 0 ? 'Resend in ${wait}s' : 'Resend code'),
          ),
      ],
    ),
  );
}
