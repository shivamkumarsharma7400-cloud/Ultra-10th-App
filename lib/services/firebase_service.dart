import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';

class FirebaseService {
  final _auth = FirebaseAuth.instance;
  final _students = FirebaseFirestore.instance.collection('students');
  static const _server = GetOptions(source: Source.server);

  Future<UserModel?> loadUserSession() async {
    // Discard the previous app's raw token and cached role on upgrade.
    await (await SharedPreferences.getInstance()).remove(
      'ultra_10th_student_session',
    );
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      return await _profile(user);
    } catch (_) {
      return null;
    }
  }

  Future<UserModel> _profile(
    User user, {
    bool? phoneSignup,
    String name = '',
  }) async {
    var doc = await _students.doc(user.uid).get(_server);
    final mobile = indianMobile(user.phoneNumber ?? '');
    if (mobile != null && !doc.exists) {
      // Website OTP profiles predate Firebase Phone Auth. Match only after
      // Firebase has verified the number. Never inherit another UID's role.
      final found = await _students
          .where(
            'mobile',
            whereIn: [mobile, '91$mobile', '+91$mobile', '+91 $mobile'],
          )
          .limit(2)
          .get(_server);
      if (found.docs.length > 1) {
        throw Exception(
          'Multiple profiles found. Please use email or contact support.',
        );
      }
      if (found.docs.isNotEmpty) doc = found.docs.first;
    }
    if (phoneSignup == true && doc.exists) {
      throw Exception('This number already has an account. Please sign in.');
    }
    if (!doc.exists) {
      if (mobile != null && phoneSignup != true) {
        throw Exception('No profile found. Please sign up first.');
      }
      final provider = mobile != null
          ? 'otp'
          : user.providerData.any((p) => p.providerId == 'google.com')
          ? 'google'
          : 'email';
      await _create(
        user,
        name.isEmpty ? user.displayName ?? 'Student' : name,
        mobile ?? '',
        provider,
      );
      doc = await _students.doc(user.uid).get(_server);
    } else if (phoneSignup == false) {
      await doc.reference.update({
        'mobileVerified': true,
        'lastLoginAt': FieldValue.serverTimestamp(),
      });
    }
    final data = doc.data()!;
    return UserModel(
      uid: doc.id,
      email: data['email'] ?? user.email ?? '',
      name: data['name'] ?? user.displayName ?? 'Student',
      mobile: data['mobile'] ?? '',
      role: doc.id == user.uid && data['role'] == 'admin' ? 'admin' : 'student',
    );
  }

  Future<void> _create(
    User user,
    String name,
    String mobile,
    String provider,
  ) async {
    final ref = _students.doc(user.uid);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      if ((await transaction.get(ref)).exists) return;
      transaction.set(ref, {
        'name': name,
        'email': user.email ?? '',
        'mobile': mobile,
        'role': 'student',
        'provider': provider,
        if (provider == 'otp') 'mobileVerified': true,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<UserModel> _authenticate(
    Future<UserCredential> request, {
    bool? phoneSignup,
    String name = '',
    String mobile = '',
    bool signup = false,
  }) async {
    final user = (await request).user!;
    try {
      if (signup) {
        await user.updateDisplayName(name);
        await _create(user, name, indianMobile(mobile) ?? mobile, 'email');
      }
      return await _profile(user, phoneSignup: phoneSignup, name: name);
    } catch (_) {
      await _auth.signOut();
      rethrow;
    }
  }

  Future<UserModel> signUp({
    required String name,
    required String mobile,
    required String email,
    required String password,
  }) => _authenticate(
    _auth.createUserWithEmailAndPassword(email: email, password: password),
    name: name,
    mobile: mobile,
    signup: true,
  );
  Future<UserModel> signIn({required String email, required String password}) =>
      _authenticate(
        _auth.signInWithEmailAndPassword(email: email, password: password),
      );

  Future<UserModel> signInWithGoogleAccount(
    String? idToken,
    String? accessToken,
  ) => _authenticate(
    _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken, accessToken: accessToken),
    ),
  );

  Future<UserModel> phone(
    PhoneAuthCredential credential,
    bool signup,
    String name,
  ) => _authenticate(
    _auth.signInWithCredential(credential),
    phoneSignup: signup,
    name: name,
  );

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email);

  Future<void> logout() async {
    await _auth.signOut();
    try {
      await GoogleSignIn().signOut();
    } catch (_) {
      /* Already disconnected. */
    }
  }
}
